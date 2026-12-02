import 'dart:io';

import 'package:kontakt_library_manager/core/metadata/product_hints_parser.dart';
import 'package:kontakt_library_manager/core/models/kontakt_library.dart';

class NativeAccessCatalog {
  NativeAccessCatalog._({
    required Map<String, ProductMetadata> productsByKey,
    required Map<String, ProductMetadata> librariesByIdentity,
    required Map<String, ProductMetadata> librariesBySnpid,
    required Map<String, ProductMetadata> nonLibrariesBySnpid,
  }) : _productsByKey = productsByKey,
       _librariesByIdentity = librariesByIdentity,
       _librariesBySnpid = librariesBySnpid,
       _nonLibrariesBySnpid = nonLibrariesBySnpid;

  final Map<String, ProductMetadata> _productsByKey;
  final Map<String, ProductMetadata> _librariesByIdentity;
  final Map<String, ProductMetadata> _librariesBySnpid;
  final Map<String, ProductMetadata> _nonLibrariesBySnpid;

  static const catalogFileNames = {'nativeaccess.xml', 'native access.xml'};

  static bool isCatalogFileName(String fileName) =>
      catalogFileNames.contains(fileName.toLowerCase());

  factory NativeAccessCatalog.fromProducts(Iterable<ProductMetadata> products) {
    final index = <String, ProductMetadata>{};
    final byIdentity = <String, ProductMetadata>{};
    final bySnpid = <String, ProductMetadata>{};
    final nonLibrariesBySnpid = <String, ProductMetadata>{};
    for (final product in products) {
      if (!product.isKontaktLibraryMetadata) {
        for (final code in _snpidTokens(product.snpid)) {
          nonLibrariesBySnpid.putIfAbsent(code, () => product);
        }
        continue;
      }
      for (final key in [product.name, product.regKey, product.snpid]) {
        final normalized = key.trim().toLowerCase();
        if (normalized.isNotEmpty) index[normalized] = product;
      }
      for (final key in [product.name, product.regKey]) {
        final normalized = key.trim().toLowerCase();
        if (normalized.isNotEmpty) byIdentity[normalized] = product;
      }
      for (final code in _snpidTokens(product.snpid)) {
        index.putIfAbsent(code, () => product);
        bySnpid.putIfAbsent(code, () => product);
      }
    }
    return NativeAccessCatalog._(
      productsByKey: index,
      librariesByIdentity: byIdentity,
      librariesBySnpid: bySnpid,
      nonLibrariesBySnpid: nonLibrariesBySnpid,
    );
  }

  factory NativeAccessCatalog.parse(
    String source, {
    ProductHintsParser parser = const ProductHintsParser(),
  }) {
    return NativeAccessCatalog.fromProducts(parser.parseCatalogText(source));
  }

  static Future<NativeAccessCatalog?> load(
    Directory directory, {
    ProductHintsParser parser = const ProductHintsParser(),
  }) async {
    if (!await directory.exists()) return null;
    await for (final entity in directory.list(followLinks: false)) {
      if (entity is! File) continue;
      if (!isCatalogFileName(_fileName(entity.path))) continue;
      try {
        return NativeAccessCatalog.parse(
          await entity.readAsString(),
          parser: parser,
        );
      } catch (_) {
        return NativeAccessCatalog.fromProducts(const []);
      }
    }
    return null;
  }

  bool get isEmpty => _productsByKey.isEmpty && _nonLibrariesBySnpid.isEmpty;

  ProductMetadata? find({required String name, String? regKey, String? snpid}) {
    for (final key in [name, regKey, snpid]) {
      if (key == null || key.trim().isEmpty) continue;
      final match = _productsByKey[key.trim().toLowerCase()];
      if (match != null) return match;
    }
    return null;
  }

  List<KontaktLibrary> applyTo(List<KontaktLibrary> libraries) {
    return [for (final library in libraries) _applyToLibrary(library)];
  }

  KontaktLibrary _applyToLibrary(KontaktLibrary library) {
    final identityMatch = _findLibraryByIdentity(
      name: library.name,
      regKey: library.regKey,
    );
    final actualSnpid = library.snpid?.trim();
    final hasActualSnpid = actualSnpid != null && actualSnpid.isNotEmpty;

    if (identityMatch != null) {
      if (hasActualSnpid && !_snpidMatches(actualSnpid, identityMatch.snpid)) {
        return library.copyWith(
          catalogSnpid: identityMatch.snpid,
          minimumKontaktVersion:
              library.minimumKontaktVersion ??
              identityMatch.minimumKontaktVersion,
          sources: library.hasServiceCenter
              ? library.sources
              : {...library.sources, RegistrationSource.nativeAccessCatalog},
          issues: [
            ...library.issues,
            LibraryIssue(
              code: 'catalog_snpid_mismatch',
              message:
                  'SNPID "$actualSnpid" conflicts with NativeAccess.xml '
                  '(expected "${identityMatch.snpid}" — Kontakt hides this '
                  'library).',
              severity: IssueSeverity.warning,
            ),
          ],
        );
      }
      if (library.hasServiceCenter) return library;
      return library.copyWith(
        snpid: library.snpid ?? identityMatch.snpid,
        minimumKontaktVersion:
            library.minimumKontaktVersion ??
            identityMatch.minimumKontaktVersion,
        sources: {...library.sources, RegistrationSource.nativeAccessCatalog},
      );
    }

    if (hasActualSnpid) {
      final normalizedSnpid = actualSnpid.toLowerCase();
      final snpidMatch = _librariesBySnpid[normalizedSnpid];
      if (snpidMatch != null) {
        if (library.hasServiceCenter) return library;
        return library.copyWith(
          minimumKontaktVersion:
              library.minimumKontaktVersion ?? snpidMatch.minimumKontaktVersion,
          sources: {...library.sources, RegistrationSource.nativeAccessCatalog},
        );
      }
      final nonLibraryOwner = _nonLibrariesBySnpid[normalizedSnpid];
      if (nonLibraryOwner != null) {
        return library.copyWith(
          catalogConflictOwner: nonLibraryOwner.name,
          issues: [
            ...library.issues,
            LibraryIssue(
              code: 'catalog_snpid_collision',
              message:
                  'SNPID "$actualSnpid" is already reserved in '
                  'NativeAccess.xml by "${nonLibraryOwner.name}" — Kontakt '
                  'may hide this library.',
              severity: IssueSeverity.warning,
            ),
          ],
        );
      }
    }

    return library;
  }

  ProductMetadata? _findLibraryByIdentity({
    required String name,
    String? regKey,
  }) {
    for (final key in [name, regKey]) {
      if (key == null || key.trim().isEmpty) continue;
      final match = _librariesByIdentity[key.trim().toLowerCase()];
      if (match != null) return match;
    }
    return null;
  }

  static bool _snpidMatches(String actual, String catalogSnpid) {
    final normalizedActual = actual.trim().toLowerCase();
    if (normalizedActual.isEmpty) return true;
    return _snpidTokens(catalogSnpid).contains(normalizedActual);
  }

  static Set<String> _snpidTokens(String snpid) {
    final clean = snpid.trim().toLowerCase();
    if (clean.isEmpty) return const <String>{};
    final tokens = <String>{clean};
    if (clean.length > 3 && clean.length % 3 == 0) {
      for (var offset = 0; offset < clean.length; offset += 3) {
        tokens.add(clean.substring(offset, offset + 3));
      }
    }
    return tokens;
  }

  static String _fileName(String path) =>
      path.replaceAll('\\', '/').split('/').last;
}

Future<List<KontaktLibrary>> applyNativeAccessCatalogIfNeeded(
  List<KontaktLibrary> libraries,
  Directory serviceCenter, {
  ProductHintsParser parser = const ProductHintsParser(),
}) async {
  if (libraries.isEmpty) return libraries;
  final catalog = await NativeAccessCatalog.load(serviceCenter, parser: parser);
  if (catalog == null) return libraries;
  return catalog.applyTo(libraries);
}
