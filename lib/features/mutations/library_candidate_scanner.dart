import 'dart:io';

import 'package:kontakt_library_manager/core/metadata/native_access_catalog.dart';
import 'package:kontakt_library_manager/core/metadata/product_hints_parser.dart';
import 'package:kontakt_library_manager/core/metadata/snpid_aligner.dart';
import 'package:kontakt_library_manager/core/models/kontakt_library.dart';
import 'package:kontakt_library_manager/core/models/kontakt_mutation.dart';

class LibraryCandidateException implements Exception {
  const LibraryCandidateException(
    this.message, {
    this.conflictField,
    this.conflictValue,
    this.conflictingPaths = const [],
  });

  final String message;

  /// Set for cross-folder identity duplicates: which identity field collided
  /// ('RegKey' or 'SNPID'), its original value, and the conflicting folders.
  final String? conflictField;
  final String? conflictValue;
  final List<String> conflictingPaths;

  @override
  String toString() => message;
}

/// The folder is an instrument folder of the library rooted at [ownerPath];
/// that root NICNT is responsible for it.
class LibraryInsideAnotherLibrary extends LibraryCandidateException {
  LibraryInsideAnotherLibrary(this.ownerPath)
    : super('The folder belongs to the library at $ownerPath.');

  final String ownerPath;
}

class LibraryCandidateScanner {
  const LibraryCandidateScanner() : _parser = const ProductHintsParser();

  static const _maxDepth = 6;
  static const _maxDirectories = 6000;
  static const _contentDirectoryNames = {
    'instruments',
    'samples',
    'sounds',
    'data',
    'snapshots',
    'resource',
    'resources',
  };
  static const _instrumentContainerNames = {
    'instruments',
    'multis',
    'patches',
    'programs',
    'snapshots',
    'nki',
    'nkm',
    'performances',
    'performance',
  };
  static const _skipDirectoryNames = {
    'samples',
    'instruments',
    'multis',
    'sounds',
    'resource',
    'resources',
    'wav',
    'ncw',
    'waves',
    'documentation',
    'docs',
    'manual',
    'manuals',
    '.git',
    '.svn',
    '__macosx',
    r'$recycle.bin',
    'system volume information',
    'lost+found',
    'node_modules',
  };

  final ProductHintsParser _parser;

  Future<LibraryCandidateScanResult> scanDirectories(
    Iterable<String> paths, {
    NativeAccessCatalog? catalog,
    Iterable<KontaktLibrary> existingLibraries = const <KontaktLibrary>[],
  }) async {
    final selected = paths.where((path) => path.trim().isNotEmpty).toList();
    if (selected.isEmpty) return LibraryCandidateScanResult.empty;

    final candidates = <KontaktLibraryCandidate>[];
    final skipped = <LibraryCandidateSkip>[];
    final budget = _ScanBudget();

    for (final path in selected) {
      final before = candidates.length;
      await _collectFromPath(
        path,
        depth: 0,
        candidates: candidates,
        budget: budget,
      );
      if (candidates.length == before) {
        skipped.add(
          LibraryCandidateSkip(
            path: path,
            reason: budget.exhausted
                ? LibraryCandidateSkipReason.searchLimit
                : LibraryCandidateSkipReason.missingMetadata,
          ),
        );
      }
    }

    if (candidates.isEmpty) {
      throw const LibraryCandidateException(
        'None of the selected folders contain Kontakt library metadata.',
      );
    }

    final aligned = SnpidAligner.alignCandidates(
      candidates,
      catalog: catalog,
      existingLibraries: existingLibraries,
      parser: _parser,
    );

    return LibraryCandidateScanResult(
      candidates: _uniqueCandidates(aligned),
      skipped: skipped,
    );
  }

  Future<ProductMetadata?> readKontaktLibraryMetadata(String path) async {
    final directory = Directory(path);
    if (!await directory.exists()) return null;
    if (_isFilesystemRoot(directory.path)) return null;
    final outcome = await _readLibraryFolder(directory);
    if (outcome.kind != _FolderKind.library || outcome.candidates.isEmpty) {
      return null;
    }
    return outcome.candidates.first.metadata;
  }

  /// Path of the library root (with NICNT / `*_info.nkx`) that owns [path] as
  /// one of its instrument folders, or `null` when [path] is not inside one.
  Future<String?> owningLibraryRootOf(String path) async {
    final owner = await _findOwningLibraryRoot(Directory(path));
    return owner?.path;
  }

  /// True when the folder itself holds a `.nicnt`.
  Future<bool> hasRootNicnt(String path) async {
    try {
      await for (final entity in Directory(path).list(followLinks: false)) {
        if (entity is File && entity.path.toLowerCase().endsWith('.nicnt')) {
          return true;
        }
      }
    } on FileSystemException {
      return false;
    }
    return false;
  }

  /// ProductHints XML of the single readable `*_info.nkx` / `*_info.nkc` in
  /// the folder, or `null` when there is none (or more than one).
  Future<String?> readInfoProductHintsXml(String path) async {
    final infos = <File>[];
    try {
      await for (final entity in Directory(path).list(followLinks: false)) {
        if (entity is! File) continue;
        final name = _fileName(entity.path).toLowerCase();
        if (name.startsWith('._')) continue;
        if (name.endsWith('_info.nkx') || name.endsWith('_info.nkc')) {
          infos.add(entity);
        }
      }
    } on FileSystemException {
      return null;
    }
    // A legacy *_info.nkx / *_info.nkc pair: prefer the .nkx.
    final nkx = infos
        .where((f) => f.path.toLowerCase().endsWith('.nkx'))
        .toList(growable: false);
    if (nkx.length == 1) {
      infos
        ..clear()
        ..add(nkx.single);
    }
    if (infos.length != 1) return null;
    try {
      final document = _parser.parseContainerDocumentBytes(
        await infos.single.readAsBytes(),
        fallbackName: _stripMetadataExtension(_fileName(infos.single.path)),
      );
      if (!document.metadata.isKontaktContainerMetadata) return null;
      return document.xml;
    } on ProductHintsException {
      return null;
    } on FileSystemException {
      return null;
    }
  }

  Future<List<KontaktLibraryCandidate>> scanDirectory(
    String path, {
    NativeAccessCatalog? catalog,
    Iterable<KontaktLibrary> existingLibraries = const <KontaktLibrary>[],
  }) async {
    final directory = Directory(path);
    if (!await directory.exists()) {
      throw const LibraryCandidateException(
        'The selected folder does not exist.',
      );
    }
    if (_isFilesystemRoot(directory.path)) {
      throw const LibraryCandidateException(
        'Select a library folder rather than a drive root.',
      );
    }

    final outcome = await _readLibraryFolder(directory);
    switch (outcome.kind) {
      case _FolderKind.library:
        return SnpidAligner.alignCandidates(
          outcome.candidates,
          catalog: catalog,
          existingLibraries: existingLibraries,
          parser: _parser,
        );
      case _FolderKind.missingMetadata:
        // Instrument folder of an existing library: the root NICNT owns it.
        // Never create a nested NICNT here and never hand out the root's
        // identity for this folder (callers may rewrite it).
        final owner = await _findOwningLibraryRoot(directory);
        if (owner != null) {
          throw LibraryInsideAnotherLibrary(owner.path);
        }
        // Library without NICNT: one root candidate for the whole folder,
        // including instruments kept in subfolders.
        final found = <KontaktLibraryCandidate>[];
        await _collectFromPath(
          directory.path,
          depth: 0,
          candidates: found,
          budget: _ScanBudget(),
        );
        if (found.isNotEmpty) {
          return SnpidAligner.alignCandidates(
            found,
            catalog: catalog,
            existingLibraries: existingLibraries,
            parser: _parser,
          );
        }
        throw const LibraryCandidateException(
          'The selected folder does not contain a .nicnt or *_info.nkx file.',
        );
      case _FolderKind.notKontakt:
        throw const LibraryCandidateException(
          'The selected folder does not contain Kontakt library metadata.',
        );
      case _FolderKind.invalidMetadata:
        throw const LibraryCandidateException(
          'The selected folder does not contain valid Kontakt library metadata.',
        );
    }
  }

  Future<void> _collectFromPath(
    String path, {
    required int depth,
    required List<KontaktLibraryCandidate> candidates,
    required _ScanBudget budget,
  }) async {
    var directory = Directory(path);
    if (!await directory.exists()) return;
    if (_isFilesystemRoot(directory.path)) return;

    // A folder picked inside an existing library (e.g. one of its instrument
    // folders) belongs to that library: its root NICNT describes every
    // instrument, so the root is added instead of a new nested library.
    if (depth == 0) {
      final owner = await _findOwningLibraryRoot(directory);
      if (owner != null) directory = owner;
    }

    final result = await _collectLibraries(
      directory,
      depth: depth,
      candidates: candidates,
      budget: budget,
    );
    // Instrument folders that no deeper root claimed become libraries at the
    // highest folder that groups them (the user's own selection at most).
    for (final pending in result.pending) {
      final synthesized = await _synthesizeCandidate(pending.directory);
      if (synthesized != null) candidates.add(synthesized);
    }
  }

  /// Walks the tree and returns instrument folders that still need a library
  /// root. Rules, in order:
  /// * a folder with any `.nicnt` / `*_info.nkx` is a product root — its
  ///   subfolders are never searched, even when the metadata is unreadable,
  ///   so no NICNT is ever created inside an existing library;
  /// * a folder with patches is an instrument folder — even when it has its
  ///   own Samples or Instruments/Samples layout;
  /// * two or more sibling instrument folders, or instrument folders next to a
  ///   shared sample pool, form one library at their common parent, which
  ///   receives the single root NICNT;
  /// * a folder above several such libraries is a vendor/collection folder
  ///   and each library keeps its own root NICNT;
  /// * a lone instrument folder is a library of its own.
  Future<_CollectResult> _collectLibraries(
    Directory directory, {
    required int depth,
    required List<KontaktLibraryCandidate> candidates,
    required _ScanBudget budget,
  }) async {
    if (!budget.take()) return const _CollectResult.claimed();
    final candidatesBefore = candidates.length;

    final outcome = await _readLibraryFolder(directory);
    switch (outcome.kind) {
      case _FolderKind.library:
        candidates.addAll(outcome.candidates);
        return const _CollectResult.claimed();
      case _FolderKind.notKontakt:
      case _FolderKind.invalidMetadata:
        return const _CollectResult.claimed();
      case _FolderKind.missingMetadata:
        break;
    }

    var claimedBelow = false;
    final pending = <_PendingFolder>[];
    if (depth < _maxDepth) {
      try {
        final childDirs = <Directory>[];
        await for (final entity in directory.list(followLinks: false)) {
          if (entity is! Directory) continue;
          final name = _fileName(entity.path).toLowerCase();
          if (name.startsWith('.') || _skipDirectoryNames.contains(name)) {
            continue;
          }
          childDirs.add(entity);
        }
        childDirs.sort(
          (a, b) => _fileName(
            a.path,
          ).toLowerCase().compareTo(_fileName(b.path).toLowerCase()),
        );
        for (final child in childDirs) {
          if (!budget.hasCapacity) break;
          final childResult = await _collectLibraries(
            child,
            depth: depth + 1,
            candidates: candidates,
            budget: budget,
          );
          claimedBelow = claimedBelow || childResult.claimed;
          pending.addAll(childResult.pending);
        }
      } on FileSystemException {
        // Fall through to check whether directory itself holds patches.
      }
    }

    if (!claimedBelow) {
      final ownPatches = await _containsPlayableKontaktPatch(directory);
      final ownSamples = await _hasOwnSampleContent(directory);
      final hasContainer = await _hasInstrumentContainer(directory);
      final instruments = pending.where((item) => !item.isGroup).toList();
      final libraries = pending.where((item) => item.isGroup).toList();

      if (libraries.isEmpty) {
        // Root with its own sample pool next to instrument folders.
        if ((ownSamples ||
                hasContainer ||
                await _hasRootProductFile(directory)) &&
            instruments.isNotEmpty) {
          final synthesized = await _synthesizeCandidate(directory);
          if (synthesized != null) {
            candidates.add(synthesized);
            return const _CollectResult.claimed();
          }
        }
        // Two or more instrument folders (each may carry its own Samples or
        // Instruments/Samples layout) form one library at this folder.
        if (instruments.length > 1 || (instruments.isNotEmpty && ownPatches)) {
          return _CollectResult.pending([
            _PendingFolder(directory, isGroup: true),
          ]);
        }
        // Product-root markers (wallpaper, resource container, docs, data)
        // identify a complete library that is never merged into its parent.
        // A folder with its own Instruments + Samples layout is a complete
        // library too (e.g. bare libraries side by side in a vendor folder).
        if (instruments.isEmpty &&
            ownPatches &&
            (await _hasProductRootMarkers(directory) ||
                (hasContainer && ownSamples))) {
          return _CollectResult.pending([
            _PendingFolder(directory, isGroup: true, isProduct: true),
          ]);
        }
        // A folder with its own patches is an instrument folder until the
        // walk sees whether it stands alone or next to sibling instruments.
        if (instruments.isEmpty && ownPatches) {
          return _CollectResult.pending([
            _PendingFolder(directory, isGroup: false),
          ]);
        }
        return _CollectResult.pending(pending);
      }

      // Loose instrument folders next to grouped ones (e.g. Brass/Trumpet next
      // to Brass/Saxophone/{Alto,Tenor}) belong to one library at this level;
      // a vendor folder does not hold loose instrument folders.
      if (instruments.isNotEmpty &&
          libraries.every((item) => !item.isProduct)) {
        return _CollectResult.pending([
          _PendingFolder(directory, isGroup: true),
        ]);
      }

      // A folder that carries the product wallpaper or resource container at
      // its own root is the library: everything below is its instruments.
      if (await _hasRootProductFile(directory)) {
        final synthesized = await _synthesizeCandidate(directory);
        if (synthesized != null) {
          candidates.add(synthesized);
          return const _CollectResult.claimed();
        }
      }

      // Library groups below and no product root here: keep them pending so
      // an ancestor carrying the product wallpaper can still claim them; a
      // vendor/collection folder (or the selection itself) makes each one a
      // library of its own.
      return _CollectResult.pending(pending);
    }

    // The product wallpaper / resource container sits here, so this folder is
    // the library root even though a stray NICNT was left in one of its
    // instrument folders: the root gets the single NICNT and nothing below it
    // becomes a library of its own.
    if (await _hasRootProductFile(directory) &&
        await _containsPlayableKontaktPatchBelow(directory)) {
      final synthesized = await _synthesizeCandidate(directory);
      if (synthesized != null) {
        candidates.removeRange(candidatesBefore, candidates.length);
        candidates.add(synthesized);
        return const _CollectResult.claimed();
      }
    }

    // Siblings are real libraries, so this folder is a vendor/collection
    // folder: every pending item becomes its own library.
    for (final item in pending) {
      final synthesized = await _synthesizeCandidate(item.directory);
      if (synthesized != null) candidates.add(synthesized);
    }
    return const _CollectResult.claimed();
  }

  /// Returns the outermost ancestor (up to four levels) that holds library
  /// metadata, so instrument folders — including ones that carry a stray
  /// nested NICNT — resolve to the library root whose NICNT owns them.
  Future<Directory?> _findOwningLibraryRoot(Directory directory) async {
    Directory? owner;
    var current = directory;
    for (var level = 0; level < 4; level++) {
      final parent = current.parent;
      if (parent.path == current.path || _isFilesystemRoot(parent.path)) {
        break;
      }
      if (await _hasMetadataFiles(parent)) owner = parent;
      current = parent;
    }
    return owner;
  }

  Future<bool> _hasOwnSampleContent(Directory directory) async {
    try {
      await for (final entity in directory.list(followLinks: false)) {
        final name = _fileName(entity.path).toLowerCase();
        if (name.startsWith('._')) continue;
        if (entity is Directory) {
          if (const {
            'samples',
            'sounds',
            'data',
            'resource',
            'resources',
            'wav',
            'ncw',
            'waves',
          }.contains(name)) {
            return true;
          }
          continue;
        }
        if (name.endsWith('.ncw') ||
            name.endsWith('.wav') ||
            name.endsWith('.nkr') ||
            (name.endsWith('.nkc') && !name.endsWith('_info.nkc')) ||
            (name.endsWith('.nkx') && !name.endsWith('_info.nkx'))) {
          return true;
        }
      }
    } on FileSystemException {
      return false;
    }
    return false;
  }

  Future<bool> _hasRootProductFile(Directory directory) async {
    try {
      await for (final entity in directory.list(followLinks: false)) {
        if (entity is! File) continue;
        final name = _fileName(entity.path).toLowerCase();
        if (name == 'wallpaper.png' || name.endsWith('.nkr')) return true;
      }
    } on FileSystemException {
      return false;
    }
    return false;
  }

  Future<bool> _hasProductRootMarkers(Directory directory) async {
    try {
      await for (final entity in directory.list(followLinks: false)) {
        final name = _fileName(entity.path).toLowerCase();
        if (name.startsWith('._')) continue;
        if (entity is Directory) {
          if (const {
            'resources',
            'resource',
            'data',
            'documentation',
            'docs',
            'manual',
            'manuals',
            'snapshots',
          }.contains(name)) {
            return true;
          }
          continue;
        }
        if (name == 'wallpaper.png' || name.endsWith('.nkr')) return true;
      }
    } on FileSystemException {
      return false;
    }
    return false;
  }

  Future<bool> _hasInstrumentContainer(Directory directory) async {
    try {
      await for (final entity in directory.list(followLinks: false)) {
        if (entity is! Directory) continue;
        if (_instrumentContainerNames.contains(
          _fileName(entity.path).toLowerCase(),
        )) {
          return true;
        }
      }
    } on FileSystemException {
      return false;
    }
    return false;
  }

  Future<_FolderRead> _readLibraryFolder(Directory directory) async {
    final nicnt = <File>[];
    final infoContainers = <File>[];
    try {
      await for (final entity in directory.list(followLinks: false)) {
        if (entity is! File) continue;
        final name = _fileName(entity.path).toLowerCase();
        if (name.startsWith('._')) continue;
        if (name.endsWith('.nicnt')) {
          nicnt.add(entity);
        } else if (name.endsWith('_info.nkx') || name.endsWith('_info.nkc')) {
          infoContainers.add(entity);
        }
      }
    } on FileSystemException {
      return const _FolderRead(_FolderKind.missingMetadata);
    }

    nicnt.sort(
      (a, b) => _fileName(
        a.path,
      ).toLowerCase().compareTo(_fileName(b.path).toLowerCase()),
    );
    // *_info.nkx before its legacy *_info.nkc twin, then by name.
    infoContainers.sort((a, b) {
      final an = _fileName(a.path).toLowerCase();
      final bn = _fileName(b.path).toLowerCase();
      final ar = an.endsWith('.nkx') ? 0 : 1;
      final br = bn.endsWith('.nkx') ? 0 : 1;
      return ar != br ? ar - br : an.compareTo(bn);
    });

    if (nicnt.isEmpty && infoContainers.isEmpty) {
      return const _FolderRead(_FolderKind.missingMetadata);
    }

    final contentPath = await _resolveContentPath(directory);
    final primary = await _readMetadataFiles(
      nicnt.isNotEmpty ? nicnt : infoContainers,
      contentPath,
    );
    if (nicnt.isEmpty) {
      if (primary.kind == _FolderKind.library) {
        // A legacy *_info.nkx / *_info.nkc pair describes one product.
        final seen = <String>{};
        final unique = primary.candidates
            .where((c) => seen.add(c.metadata.regKey.trim().toLowerCase()))
            .toList(growable: false);
        // Metadata only in *_info.nkx: the library root still gets its single
        // NICNT, written from the same ProductHints (identity unchanged).
        return _FolderRead(
          _FolderKind.library,
          candidates: unique.length == 1
              ? [unique.single.copyWith(createRootNicnt: true)]
              : unique,
        );
      }
      // Kontakt 4-era *_info.nkx / *_info.nkc without readable ProductHints:
      // the folder is still the library root. It gets one root NICNT named
      // after the info file; nothing below it is ever searched.
      if (await _containsPlayableKontaktPatch(directory)) {
        final synthesized = await _buildSynthesizedCandidate(
          directory,
          nameSeed: _stripMetadataExtension(
            _fileName(infoContainers.first.path),
          ),
        );
        if (synthesized != null) {
          return _FolderRead(_FolderKind.library, candidates: [synthesized]);
        }
      }
      return primary;
    }
    if (primary.kind == _FolderKind.library || infoContainers.isEmpty) {
      return primary;
    }
    // Unreadable NICNT next to a *_info.nkx: the info container describes the
    // same product, so the library root is still recognised.
    final fallback = await _readMetadataFiles(infoContainers, contentPath);
    return fallback.kind == _FolderKind.library ? fallback : primary;
  }

  Future<_FolderRead> _readMetadataFiles(
    List<File> files,
    String contentPath,
  ) async {
    final candidates = <KontaktLibraryCandidate>[];
    var parseFailed = false;
    for (final file in files) {
      try {
        final stem = _stripMetadataExtension(_fileName(file.path));
        final document = _parser.parseContainerDocumentBytes(
          await file.readAsBytes(),
          fallbackName: stem,
        );
        if (!document.metadata.isKontaktContainerMetadata) continue;
        final isMissingPlaceholderSnpid = document.metadata.snpid == '000';
        candidates.add(
          KontaktLibraryCandidate(
            contentPath: contentPath,
            metadataPath: file.path,
            metadata: document.metadata,
            productHintsXml: document.xml,
            patchExistingNicnt:
                isMissingPlaceholderSnpid &&
                file.path.toLowerCase().endsWith('.nicnt'),
          ),
        );
      } on ProductHintsException {
        parseFailed = true;
      } on FileSystemException {
        parseFailed = true;
      }
    }
    if (candidates.isNotEmpty) {
      return _FolderRead(_FolderKind.library, candidates: candidates);
    }
    if (parseFailed) {
      return const _FolderRead(_FolderKind.invalidMetadata);
    }
    return const _FolderRead(_FolderKind.notKontakt);
  }

  /// Synthesizes the root NICNT candidate for [directory] after the tree walk
  /// established it as the library root. Never below an existing library.
  Future<KontaktLibraryCandidate?> _synthesizeCandidate(
    Directory directory,
  ) async {
    final resolvedDirectory = await _resolveUnindexedContentDirectory(
      directory,
    );
    if (_isFilesystemRoot(resolvedDirectory.path)) return null;
    if (await _hasMetadataFiles(resolvedDirectory)) return null;
    if (await _findOwningLibraryRoot(resolvedDirectory) != null) return null;
    return _buildSynthesizedCandidate(resolvedDirectory);
  }

  Future<KontaktLibraryCandidate?> _buildSynthesizedCandidate(
    Directory resolvedDirectory, {
    String? nameSeed,
  }) async {
    final seed = nameSeed?.trim() ?? '';
    final rawFolderName = seed.isNotEmpty
        ? seed
        : _fileName(resolvedDirectory.path);
    final strippedName = NativeAccessCatalog.stripFolderReleaseTags(
      rawFolderName,
    );
    final displaySeed = strippedName.isNotEmpty ? strippedName : rawFolderName;
    final safeName = ProductHintsParser.sanitizeSafeComponent(displaySeed);
    if (safeName.isEmpty || KontaktLibrary.isKontaktEngineIdentity(safeName)) {
      return null;
    }

    final contentPath = await resolvedDirectory.resolveSymbolicLinks();
    final placeholderSnpid = '000';
    final xml = ProductHintsParser.buildCanonicalXml(
      name: safeName,
      regKey: safeName,
      snpid: placeholderSnpid,
      company: safeName,
    );
    final metadata = ProductMetadata(
      name: safeName,
      regKey: safeName,
      snpid: placeholderSnpid,
      visibility: 3,
      authSystem: 'RAS2',
      productType: 'Content',
      company: safeName,
      poweredBy: 'Kontakt',
      icon: 'kontakt',
      applications: const <String>{'kontakt'},
    );
    return KontaktLibraryCandidate(
      contentPath: contentPath,
      metadataPath: '$contentPath${Platform.pathSeparator}$safeName.nicnt',
      metadata: metadata,
      productHintsXml: xml,
      synthesizedNicnt: true,
    );
  }

  Future<Directory> _resolveUnindexedContentDirectory(
    Directory directory,
  ) async {
    final folderLower = _fileName(directory.path).toLowerCase();
    if (!_instrumentContainerNames.contains(folderLower)) return directory;
    final parent = directory.parent;
    if (parent.path == directory.path || _isFilesystemRoot(parent.path)) {
      return directory;
    }
    if (await _hasLibraryContent(parent)) return parent;
    return directory;
  }

  Future<bool> _containsPlayableKontaktPatch(Directory directory) async {
    final subdirsToInspect = <Directory>[];
    try {
      await for (final entity in directory.list(followLinks: false)) {
        final name = _fileName(entity.path).toLowerCase();
        if (name.startsWith('._')) continue;
        if (entity is File) {
          if (name.endsWith('.nki') ||
              name.endsWith('.nkm') ||
              name.endsWith('.nksn') ||
              (name.endsWith('.nkx') && !name.endsWith('_info.nkx')) ||
              (name.endsWith('.nkc') && !name.endsWith('_info.nkc'))) {
            return true;
          }
        } else if (entity is Directory) {
          if (_looksLikeInstrumentSubfolder(name)) {
            subdirsToInspect.add(entity);
          }
        }
      }
    } on FileSystemException {
      return false;
    }

    var budget = 250;
    for (final subdir in subdirsToInspect) {
      if (await _findPatchInSubtree(
        subdir,
        depthLeft: 4,
        budget: () => budget-- > 0,
      )) {
        return true;
      }
      if (budget <= 0) break;
    }
    return false;
  }

  /// True when any folder below [directory] (bounded) holds a Kontakt patch.
  Future<bool> _containsPlayableKontaktPatchBelow(Directory directory) async {
    var budget = 400;
    return _findPatchInSubtree(
      directory,
      depthLeft: 5,
      budget: () => budget-- > 0,
    );
  }

  bool _looksLikeInstrumentSubfolder(String lowerName) {
    if (_instrumentContainerNames.contains(lowerName)) return true;
    for (final token in const [
      'instrument',
      'multi',
      'patch',
      'program',
      'snapshot',
      'preset',
    ]) {
      if (lowerName.contains(token)) return true;
    }
    return false;
  }

  Future<bool> _findPatchInSubtree(
    Directory directory, {
    required int depthLeft,
    required bool Function() budget,
  }) async {
    if (depthLeft < 0 || !budget()) return false;
    final children = <Directory>[];
    try {
      await for (final entity in directory.list(followLinks: false)) {
        final name = _fileName(entity.path).toLowerCase();
        if (name.startsWith('._') || name.startsWith('.')) continue;
        if (entity is File) {
          if (name.endsWith('.nki') ||
              name.endsWith('.nkm') ||
              name.endsWith('.nksn') ||
              (name.endsWith('.nkx') && !name.endsWith('_info.nkx')) ||
              (name.endsWith('.nkc') && !name.endsWith('_info.nkc'))) {
            return true;
          }
        } else if (entity is Directory && depthLeft > 0) {
          children.add(entity);
        }
      }
    } on FileSystemException {
      return false;
    }
    for (final child in children) {
      if (await _findPatchInSubtree(
        child,
        depthLeft: depthLeft - 1,
        budget: budget,
      )) {
        return true;
      }
    }
    return false;
  }

  String _stripMetadataExtension(String fileName) {
    final lower = fileName.toLowerCase();
    for (final suffix in const ['_info.nkx', '_info.nkc', '.nicnt']) {
      if (lower.endsWith(suffix) && fileName.length > suffix.length) {
        return fileName.substring(0, fileName.length - suffix.length);
      }
    }
    return fileName;
  }

  Future<String> _resolveContentPath(Directory metadataDirectory) async {
    if (await _hasLibraryContent(metadataDirectory)) {
      return metadataDirectory.resolveSymbolicLinks();
    }

    final parent = metadataDirectory.parent;
    if (parent.path == metadataDirectory.path ||
        _isFilesystemRoot(parent.path)) {
      return metadataDirectory.resolveSymbolicLinks();
    }
    if (await _hasLibraryContent(parent) && !await _hasMetadataFiles(parent)) {
      return parent.resolveSymbolicLinks();
    }
    return metadataDirectory.resolveSymbolicLinks();
  }

  Future<bool> _hasMetadataFiles(Directory directory) async {
    try {
      await for (final entity in directory.list(followLinks: false)) {
        if (entity is! File) continue;
        final name = _fileName(entity.path).toLowerCase();
        if (name.startsWith('._')) continue;
        if (name.endsWith('.nicnt') ||
            name.endsWith('_info.nkx') ||
            name.endsWith('_info.nkc')) {
          return true;
        }
      }
    } on FileSystemException {
      return false;
    }
    return false;
  }

  Future<bool> _hasLibraryContent(Directory directory) async {
    try {
      await for (final entity in directory.list(followLinks: false)) {
        final name = _fileName(entity.path).toLowerCase();
        if (name.startsWith('._')) continue;
        if (entity is Directory && _contentDirectoryNames.contains(name)) {
          return true;
        }
        if (entity is! File) continue;
        if (name.endsWith('.nki') ||
            name.endsWith('.nksn') ||
            name.endsWith('.nkm') ||
            name.endsWith('.ncw') ||
            name.endsWith('.wav')) {
          return true;
        }
        if (name.endsWith('.nkc') && !name.endsWith('_info.nkc')) {
          return true;
        }
        if (name.endsWith('.nkx') && !name.endsWith('_info.nkx')) {
          return true;
        }
      }
    } on FileSystemException {
      return false;
    }
    return false;
  }

  List<KontaktLibraryCandidate> _uniqueCandidates(
    List<KontaktLibraryCandidate> candidates,
  ) {
    final identityPaths = <String, String>{};
    final snpidPaths = <String, String>{};
    final unique = <KontaktLibraryCandidate>[];
    for (final candidate in candidates) {
      final identity = candidate.metadata.regKey.trim().toLowerCase();
      final snpid = candidate.metadata.snpid.trim().toLowerCase();
      final path = candidate.contentPath;
      final existingIdentityPath = identityPaths[identity];
      final existingSnpidPath = snpidPaths[snpid];
      if (existingIdentityPath != null || existingSnpidPath != null) {
        if (existingIdentityPath == path || existingSnpidPath == path) {
          continue;
        }
        final identityConflict = existingIdentityPath != null;
        throw LibraryCandidateException(
          'The selection contains duplicate RegKey or SNPID values.',
          conflictField: identityConflict ? 'RegKey' : 'SNPID',
          conflictValue: identityConflict
              ? candidate.metadata.regKey.trim()
              : candidate.metadata.snpid.trim(),
          conflictingPaths: <String>{
            ?existingIdentityPath,
            ?existingSnpidPath,
            path,
          }.toList(),
        );
      }
      identityPaths[identity] = path;
      snpidPaths[snpid] = path;
      unique.add(candidate);
    }
    return unique;
  }

  bool _isFilesystemRoot(String path) {
    final normalized = path.replaceAll('\\', '/');
    if (normalized == '/' || normalized.isEmpty) return true;
    return RegExp(r'^[a-zA-Z]:/?$').hasMatch(normalized);
  }

  String _fileName(String path) {
    var clean = path.replaceAll('\\', '/');
    while (clean.length > 1 && clean.endsWith('/')) {
      clean = clean.substring(0, clean.length - 1);
    }
    return clean.split('/').last;
  }
}

class _ScanBudget {
  int visited = 0;

  bool get exhausted => visited >= LibraryCandidateScanner._maxDirectories;
  bool get hasCapacity => !exhausted;

  bool take() {
    if (exhausted) return false;
    visited += 1;
    return true;
  }
}

enum _FolderKind { library, missingMetadata, notKontakt, invalidMetadata }

class _PendingFolder {
  const _PendingFolder(
    this.directory, {
    required this.isGroup,
    this.isProduct = false,
  });

  final Directory directory;

  /// True when [directory] carries product-root markers (docs, resources,
  /// wallpaper) and is therefore a complete library on its own.
  final bool isProduct;

  /// True when [directory] already groups instrument folders and therefore
  /// must not be merged further up.
  final bool isGroup;
}

class _CollectResult {
  const _CollectResult.claimed() : claimed = true, pending = const [];
  const _CollectResult.pending(this.pending) : claimed = false;

  final bool claimed;
  final List<_PendingFolder> pending;
}

class _FolderRead {
  const _FolderRead(this.kind, {this.candidates = const []});

  final _FolderKind kind;
  final List<KontaktLibraryCandidate> candidates;
}
