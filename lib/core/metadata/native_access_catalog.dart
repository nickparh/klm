import 'dart:io';

import 'package:kontakt_library_manager/core/metadata/product_hints_parser.dart';
import 'package:kontakt_library_manager/core/models/kontakt_library.dart';

class NativeAccessCatalog {
  NativeAccessCatalog._({
    required List<ProductMetadata> libraryProducts,
    required Map<String, ProductMetadata> productsByKey,
    required Map<String, ProductMetadata> librariesByIdentity,
    required Map<String, ProductMetadata> librariesBySnpid,
    required Map<String, ProductMetadata> nonLibrariesBySnpid,
  }) : _libraryProducts = libraryProducts,
       _productsByKey = productsByKey,
       _librariesByIdentity = librariesByIdentity,
       _librariesBySnpid = librariesBySnpid,
       _nonLibrariesBySnpid = nonLibrariesBySnpid;

  final List<ProductMetadata> _libraryProducts;
  final Map<String, ProductMetadata> _productsByKey;
  final Map<String, ProductMetadata> _librariesByIdentity;
  final Map<String, ProductMetadata> _librariesBySnpid;
  final Map<String, ProductMetadata> _nonLibrariesBySnpid;

  static const catalogFileNames = {'nativeaccess.xml', 'native access.xml'};

  static final RegExp _leadingIndexNoise = RegExp(
    r'^(?:0\d{1,2}|\d{1,3}[.)_-]|\[\d{1,3}\]|\(\d{1,3}\))[\s._-]+',
  );

  static final RegExp _leadingAnyDigits = RegExp(r'^\d{1,3}[\s._-]+');

  static final RegExp _trailingReleaseNoise = RegExp(
    r'(?:[\s._-]+(?:'
    r'kontakt(?:\s+only|\s+library|\s+\d+(?:\.\d+)*)?|'
    r'\(kontakt[^)]*\)|'
    r'\[kontakt[^\]]*\]|'
    r'v?\d+(?:\.\d+){1,3}'
    r'))+$',
    caseSensitive: false,
  );

  static bool isCatalogFileName(String fileName) =>
      catalogFileNames.contains(fileName.toLowerCase());

  factory NativeAccessCatalog.fromProducts(Iterable<ProductMetadata> products) {
    final libraryProducts = <ProductMetadata>[];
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
      libraryProducts.add(product);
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
      libraryProducts: List<ProductMetadata>.unmodifiable(libraryProducts),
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
        final bytes = await entity.readAsBytes();
        return NativeAccessCatalog.fromProducts(
          parser.parseCatalogBytes(bytes),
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

  ProductMetadata? findLibraryByIdentity({
    required String name,
    String? regKey,
  }) => _findLibraryByIdentity(name: name, regKey: regKey);

  /// Matches a folder name (for `.nicnt`-less Open-Kontakt folders) against
  /// `NativeAccess.xml` by exact name, stripped release tag (`KONTAKT ONLY`),
  /// or `<Company> - <Name>` / `<Company> <Name>`.
  ProductMetadata? findLibraryByFolderHint(String rawFolderName) {
    final trimmed = rawFolderName.trim();
    if (trimmed.isEmpty) return null;

    final candidates = <String>[trimmed];
    final stripped = stripFolderReleaseTags(trimmed);
    if (stripped.isNotEmpty && stripped != trimmed) {
      candidates.add(stripped);
    }
    final baseForDigits = stripped.isNotEmpty ? stripped : trimmed;
    final withoutDigits = baseForDigits
        .replaceFirst(_leadingAnyDigits, '')
        .trim();
    if (withoutDigits.isNotEmpty && withoutDigits != baseForDigits) {
      candidates.add(withoutDigits);
    }

    for (final candidate in candidates) {
      final byIdentity = _librariesByIdentity[candidate.toLowerCase()];
      if (byIdentity != null) return byIdentity;
    }

    for (final candidate in candidates) {
      final candidateLower = candidate.toLowerCase();
      for (final product in _libraryProducts) {
        final companyRaw = product.company?.trim();
        final productName = product.name.trim();
        if (companyRaw == null ||
            companyRaw.isEmpty ||
            productName.length < 3) {
          continue;
        }
        for (final prefix in _companyPrefixes(companyRaw)) {
          for (final pattern in <String>[
            '$prefix - ${productName.toLowerCase()}',
            '$prefix ${productName.toLowerCase()}',
          ]) {
            if (candidateLower == pattern) {
              return product;
            }
          }
        }
      }
    }
    // Only accept an unambiguous punctuation/space-insensitive match.
    final collapsed = candidates.map(_collapseIdentity).toSet();
    final matches = _libraryProducts
        .where(
          (p) =>
              collapsed.contains(_collapseIdentity(p.name)) ||
              collapsed.contains(_collapseIdentity(p.regKey)),
        )
        .toList();
    return matches.length == 1 ? matches.single : null;
  }

  static String _collapseIdentity(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  static String stripFolderReleaseTags(String raw) {
    var cleaned = raw.trim();
    final withoutIndex = cleaned.replaceFirst(_leadingIndexNoise, '').trim();
    if (withoutIndex.isNotEmpty && !RegExp(r'^\d+$').hasMatch(withoutIndex)) {
      cleaned = withoutIndex;
    }
    while (true) {
      final next = cleaned.replaceFirst(_trailingReleaseNoise, '').trim();
      if (next.isEmpty || next == cleaned) break;
      cleaned = next;
    }
    return cleaned;
  }

  static Iterable<String> _companyPrefixes(String company) sync* {
    final lower = company.trim().toLowerCase();
    if (lower.isEmpty) return;
    yield lower;
    final strippedLegal = lower
        .replaceFirst(
          RegExp(
            r'\s+(?:gmbh|inc\.?|ltd\.?|llc|bv|b\.v\.|audio|music|instruments)$',
          ),
          '',
        )
        .trim();
    if (strippedLegal.isNotEmpty && strippedLegal != lower) {
      yield strippedLegal;
    }
  }

  bool isSnpidReserved(String snpid) => ownerOfSnpid(snpid) != null;

  ProductMetadata? ownerOfSnpid(String snpid) {
    for (final code in _snpidTokens(snpid)) {
      final owner = _librariesBySnpid[code] ?? _nonLibrariesBySnpid[code];
      if (owner != null) return owner;
    }
    return null;
  }

  static String primarySnpidCode(String snpid) {
    final clean = snpid.trim();
    if (clean.length > 3 && clean.length % 3 == 0) {
      return clean.substring(0, 3);
    }
    return clean;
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
    // Name-only relaxed matches are advisory. Never replace an existing ID or
    // catalog authorization based solely on a punctuation-insensitive name.
    if (identityMatch == null && !library.hasServiceCenter) {
      final approximate = findLibraryByFolderHint(library.name);
      if (approximate != null) {
        return library.copyWith(
          sources: {...library.sources, RegistrationSource.nativeAccessCatalog},
        );
      }
    }

    if (identityMatch != null) {
      final canonicalCatalogSnpid = primarySnpidCode(identityMatch.snpid);
      if (hasActualSnpid && !_snpidMatches(actualSnpid, identityMatch.snpid)) {
        return library.copyWith(
          catalogSnpid: canonicalCatalogSnpid,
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
                  '(expected "$canonicalCatalogSnpid" — Kontakt hides this '
                  'library).',
              severity: IssueSeverity.warning,
            ),
          ],
        );
      }
      final missingAuth =
          library.hasServiceCenter &&
          (identityMatch.hu?.isNotEmpty ?? false) &&
          (identityMatch.jdx?.isNotEmpty ?? false) &&
          (library.hu != identityMatch.hu ||
              library.jdx != identityMatch.jdx ||
              (identityMatch.upid?.isNotEmpty == true &&
                  library.upid != identityMatch.upid) ||
              (identityMatch.authSystem?.isNotEmpty == true &&
                  library.authSystem != identityMatch.authSystem));
      if (missingAuth) {
        library = library.copyWith(
          issues: [
            ...library.issues,
            const LibraryIssue(
              code: 'catalog_auth_incomplete',
              message:
                  'Registration authorization metadata does not match NativeAccess.xml. Repair the library; Kontakt may still require valid authorization.',
              severity: IssueSeverity.warning,
            ),
          ],
        );
      }
      if (library.hasServiceCenter) return library;
      return library.copyWith(
        snpid: library.snpid ?? canonicalCatalogSnpid,
        minimumKontaktVersion:
            library.minimumKontaktVersion ??
            identityMatch.minimumKontaktVersion,
        sources: {...library.sources, RegistrationSource.nativeAccessCatalog},
      );
    }

    if (hasActualSnpid) {
      final normalizedSnpid = actualSnpid.toLowerCase();
      final collidingOwner =
          _librariesBySnpid[normalizedSnpid] ??
          _nonLibrariesBySnpid[normalizedSnpid];
      if (collidingOwner != null &&
          _sameExceptSpacing(collidingOwner, library)) {
        return library.copyWith(
          catalogConflictOwner: collidingOwner.name,
          issues: [
            ...library.issues,
            LibraryIssue(
              code: 'identity_spacing_mismatch',
              message:
                  'The registered name "${library.regKey ?? library.name}" '
                  'differs from Native Access ("${collidingOwner.regKey}") '
                  'only in spacing, so Kontakt reports "Library not found". '
                  'Remove this registration, restore the original NICNT from '
                  '<file>.nicnt.klm-backup if present, and add the library '
                  'again.',
              severity: IssueSeverity.warning,
            ),
          ],
        );
      }
      if (collidingOwner != null) {
        return library.copyWith(
          catalogConflictOwner: collidingOwner.name,
          issues: [
            ...library.issues,
            LibraryIssue(
              code: 'catalog_snpid_collision',
              message:
                  'SNPID "$actualSnpid" is already reserved in '
                  'NativeAccess.xml by "${collidingOwner.name}" — Kontakt '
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

  static String _spacingKey(String value) =>
      value.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

  /// Same product identity except for whitespace (e.g. a double space that an
  /// older KLM collapsed when registering the library).
  static bool _sameExceptSpacing(
    ProductMetadata owner,
    KontaktLibrary library,
  ) {
    final ownerKeys = {
      owner.name,
      owner.regKey,
    }.where((value) => value.trim().isNotEmpty).toSet();
    final libraryKeys = {
      library.name,
      ?library.regKey,
    }.where((value) => value.trim().isNotEmpty).toSet();
    for (final o in ownerKeys) {
      for (final l in libraryKeys) {
        if (o.trim().toLowerCase() != l.trim().toLowerCase() &&
            _spacingKey(o) == _spacingKey(l)) {
          return true;
        }
      }
    }
    return false;
  }

  static bool snpidMatchesCatalog(String actual, String catalogSnpid) =>
      _snpidMatches(actual, catalogSnpid);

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
  final checked = catalog.applyTo(libraries);
  return Future.wait(
    checked.map((library) async {
      final path = library.contentPath;
      if (path == null || path.isEmpty) return library;
      final expected = catalog.findLibraryByIdentity(
        name: library.name,
        regKey: library.regKey,
      );
      try {
        final files = await Directory(path)
            .list(followLinks: false)
            .where((e) => e is File && e.path.toLowerCase().endsWith('.nicnt'))
            .toList()
            .timeout(const Duration(seconds: 3));
        if (files.length != 1) return library;
        final file = files.single as File;
        if (await file.length() > 32 * 1024 * 1024) return library;
        final metadata = parser
            .parseContainerDocumentBytes(await file.readAsBytes())
            .metadata;
        final issues = <LibraryIssue>[];
        if (library.snpid != null &&
            metadata.snpid.toLowerCase() != library.snpid!.toLowerCase()) {
          issues.add(
            const LibraryIssue(
              code: 'container_snpid_mismatch',
              message:
                  'The library container and registration use different SNPIDs.',
              severity: IssueSeverity.error,
            ),
          );
        }
        if (expected != null &&
            expected.hu != null &&
            expected.jdx != null &&
            (metadata.hu != expected.hu ||
                metadata.jdx != expected.jdx ||
                (expected.upid != null && metadata.upid != expected.upid) ||
                (expected.authSystem != null &&
                    metadata.authSystem != expected.authSystem)) &&
            !library.issues.any((i) => i.code == 'catalog_auth_incomplete')) {
          issues.add(
            const LibraryIssue(
              code: 'catalog_auth_incomplete',
              message:
                  'The NICNT authorization metadata does not match NativeAccess.xml.',
              severity: IssueSeverity.warning,
            ),
          );
        }
        return issues.isEmpty
            ? library
            : library.copyWith(issues: [...library.issues, ...issues]);
      } catch (_) {
        return library;
      }
    }),
  );
}
