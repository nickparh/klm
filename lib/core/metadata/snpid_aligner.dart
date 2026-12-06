import 'dart:io';

import 'package:kontakt_library_manager/core/metadata/native_access_catalog.dart';
import 'package:kontakt_library_manager/core/metadata/product_hints_parser.dart';
import 'package:kontakt_library_manager/core/models/kontakt_library.dart';
import 'package:kontakt_library_manager/core/models/kontakt_mutation.dart';

/// Aligns Kontakt library `SNPID` values against `NativeAccess.xml` and active
/// inventory registrations so Kontakt 7/8 never hides conflicting libraries.
class SnpidAligner {
  const SnpidAligner._();

  static final RegExp _validSnpidPattern = RegExp(r'^[A-Za-z0-9]{3}$');
  static const String _firstChars = '123456789abcdef';
  static const String _alnumChars = '0123456789abcdef';

  static List<KontaktLibraryCandidate> alignCandidates(
    Iterable<KontaktLibraryCandidate> candidates, {
    NativeAccessCatalog? catalog,
    Iterable<KontaktLibrary> existingLibraries = const <KontaktLibrary>[],
    ProductHintsParser parser = const ProductHintsParser(),
    bool reassignVendorSnpid = false,
  }) {
    final list = candidates.toList(growable: false);
    if (list.isEmpty) return list;

    final batchUsedSnpids = <String>{};
    final result = <KontaktLibraryCandidate>[];

    for (final candidate in list) {
      var targetName = candidate.metadata.name;
      var targetRegKey = candidate.metadata.regKey;
      var targetMetadataPath = candidate.metadataPath;

      var catalogMatch = catalog?.findLibraryByIdentity(
        name: targetName,
        regKey: targetRegKey,
      );
      if (catalogMatch == null &&
          (candidate.synthesizedNicnt || candidate.metadata.snpid == '000')) {
        final folderHint = _leafName(candidate.contentPath);
        catalogMatch = catalog?.findLibraryByFolderHint(folderHint);
        if (catalogMatch != null) {
          final safeCatalogName = ProductHintsParser.sanitizeSafeComponent(
            catalogMatch.name,
          );
          final safeCatalogRegKey = ProductHintsParser.sanitizeSafeComponent(
            catalogMatch.regKey,
          );
          if (safeCatalogName.isNotEmpty && safeCatalogRegKey.isNotEmpty) {
            targetName = safeCatalogName;
            targetRegKey = safeCatalogRegKey;
            targetMetadataPath =
                '${candidate.contentPath}${Platform.pathSeparator}'
                '$safeCatalogName.nicnt';
          }
        }
      }

      final otherExistingSnpids = _snpidsOfOtherLibraries(
        existingLibraries,
        name: targetName,
        regKey: targetRegKey,
      );

      final currentSnpid = candidate.metadata.snpid.trim();
      late final String targetSnpid;
      if (catalogMatch != null) {
        final canonicalCatalogSnpid = NativeAccessCatalog.primarySnpidCode(
          catalogMatch.snpid,
        );
        final matchesAlready =
            currentSnpid.isNotEmpty &&
            currentSnpid != '000' &&
            NativeAccessCatalog.snpidMatchesCatalog(
              currentSnpid,
              catalogMatch.snpid,
            ) &&
            !otherExistingSnpids.contains(currentSnpid.toLowerCase()) &&
            !batchUsedSnpids.contains(currentSnpid.toLowerCase());
        targetSnpid = matchesAlready ? currentSnpid : canonicalCatalogSnpid;
      } else {
        final currentLower = currentSnpid.toLowerCase();
        final isUsableCustom =
            _validSnpidPattern.hasMatch(currentSnpid) &&
            currentSnpid != '000' &&
            (catalog == null || !catalog.isSnpidReserved(currentSnpid)) &&
            !otherExistingSnpids.contains(currentLower) &&
            !batchUsedSnpids.contains(currentLower);
        // A vendor SNPID (from an existing NICNT / *_info.nkx) is what the
        // library's instruments refer to: changing it makes Kontakt report
        // "Library not found". It is only reassigned on explicit request;
        // conflicts are reported by the inventory checks instead.
        final keepVendorSnpid =
            !reassignVendorSnpid &&
            !candidate.synthesizedNicnt &&
            _validSnpidPattern.hasMatch(currentSnpid) &&
            currentSnpid != '000';
        targetSnpid = isUsableCustom || keepVendorSnpid
            ? currentSnpid
            : allocateFreeSnpid(
                seed: targetRegKey,
                catalog: catalog,
                reservedLower: <String>{
                  ...otherExistingSnpids,
                  ...batchUsedSnpids,
                },
              );
      }

      batchUsedSnpids.add(targetSnpid.toLowerCase());

      final identityChanged =
          targetSnpid != candidate.metadata.snpid ||
          targetName != candidate.metadata.name ||
          targetRegKey != candidate.metadata.regKey;
      final enrichFromCatalog =
          catalogMatch != null &&
          ((catalogMatch.hu != null &&
                  catalogMatch.hu != candidate.metadata.hu) ||
              (catalogMatch.jdx != null &&
                  catalogMatch.jdx != candidate.metadata.jdx) ||
              (catalogMatch.upid != null &&
                  catalogMatch.upid != candidate.metadata.upid) ||
              (catalogMatch.authSystem != null &&
                  catalogMatch.authSystem != candidate.metadata.authSystem) ||
              (candidate.metadata.minimumKontaktVersion == null &&
                  catalogMatch.minimumKontaktVersion != null) ||
              (candidate.metadata.company == null &&
                  catalogMatch.company != null));

      if (!identityChanged && !enrichFromCatalog) {
        result.add(candidate);
        continue;
      }

      final updatedMetadata = candidate.metadata.copyWith(
        name: targetName,
        regKey: targetRegKey,
        snpid: targetSnpid,
        company: candidate.metadata.company ?? catalogMatch?.company,
        upid: catalogMatch?.upid ?? candidate.metadata.upid,
        hu: catalogMatch?.hu ?? candidate.metadata.hu,
        jdx: catalogMatch?.jdx ?? candidate.metadata.jdx,
        authSystem: catalogMatch?.authSystem ?? candidate.metadata.authSystem,
        minimumKontaktVersion:
            candidate.metadata.minimumKontaktVersion ??
            catalogMatch?.minimumKontaktVersion,
      );
      final updatedXml = parser.rewriteXmlIdentity(
        candidate.productHintsXml,
        name: targetName,
        regKey: targetRegKey,
        snpid: targetSnpid,
        company: updatedMetadata.company,
        upid: updatedMetadata.upid,
        hu: updatedMetadata.hu,
        jdx: updatedMetadata.jdx,
        authSystem: updatedMetadata.authSystem,
        minimumKontaktVersion: updatedMetadata.minimumKontaktVersion,
      );

      result.add(
        candidate.copyWith(
          metadataPath: targetMetadataPath,
          metadata: updatedMetadata,
          productHintsXml: updatedXml,
          patchExistingNicnt:
              candidate.patchExistingNicnt ||
              (!candidate.synthesizedNicnt &&
                  (identityChanged || enrichFromCatalog) &&
                  targetMetadataPath.toLowerCase().endsWith('.nicnt')),
        ),
      );
    }

    return List<KontaktLibraryCandidate>.unmodifiable(result);
  }

  static String allocateFreeSnpid({
    required String seed,
    NativeAccessCatalog? catalog,
    Set<String> reservedLower = const <String>{},
  }) {
    final total =
        _firstChars.length * _alnumChars.length * _alnumChars.length; // 29,808
    final start = _fnv1a(seed.trim().toLowerCase()) % total;
    for (var step = 0; step < total; step++) {
      final index = (start + step) % total;
      final c0 =
          _firstChars[index ~/ (_alnumChars.length * _alnumChars.length)];
      final rem = index % (_alnumChars.length * _alnumChars.length);
      final c1 = _alnumChars[rem ~/ _alnumChars.length];
      final c2 = _alnumChars[rem % _alnumChars.length];
      final code = '$c0$c1$c2';
      if (reservedLower.contains(code)) continue;
      if (catalog != null && catalog.isSnpidReserved(code)) continue;
      return code;
    }
    throw StateError('Unable to allocate a conflict-free Kontakt SNPID.');
  }

  static Set<String> _snpidsOfOtherLibraries(
    Iterable<KontaktLibrary> libraries, {
    required String name,
    required String regKey,
  }) {
    final nameLower = name.trim().toLowerCase();
    final regLower = regKey.trim().toLowerCase();
    final used = <String>{};
    for (final library in libraries) {
      final libName = library.name.trim().toLowerCase();
      final libReg = (library.regKey ?? library.name).trim().toLowerCase();
      if (libName == nameLower ||
          libReg == regLower ||
          libName == regLower ||
          libReg == nameLower) {
        continue;
      }
      final snpid = library.snpid?.trim().toLowerCase();
      if (snpid != null && snpid.isNotEmpty) {
        used.add(snpid);
      }
    }
    return used;
  }

  static int _fnv1a(String input) {
    var hash = 0x811c9dc5;
    for (final unit in input.codeUnits) {
      hash ^= unit & 0xff;
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return hash;
  }

  static String _leafName(String path) {
    var clean = path.replaceAll('\\', '/');
    while (clean.length > 1 && clean.endsWith('/')) {
      clean = clean.substring(0, clean.length - 1);
    }
    return clean.split('/').last;
  }
}
