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
        final synthesized = await _detectUnindexedKontaktLibraryFolder(
          directory,
        );
        if (synthesized != null) {
          return SnpidAligner.alignCandidates(
            <KontaktLibraryCandidate>[synthesized],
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
    if (!budget.take()) return;

    final directory = Directory(path);
    if (!await directory.exists()) return;
    if (_isFilesystemRoot(directory.path)) return;

    final outcome = await _readLibraryFolder(directory);
    if (outcome.kind == _FolderKind.library) {
      candidates.addAll(outcome.candidates);
      return;
    }
    // A folder that already has .nicnt / *_info.nkx is a product root.
    // Do not search inside Reaktor or invalid metadata folders.
    if (outcome.kind == _FolderKind.notKontakt) return;

    final beforeChildren = candidates.length;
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
          await _collectFromPath(
            child.path,
            depth: depth + 1,
            candidates: candidates,
            budget: budget,
          );
        }
      } on FileSystemException {
        // Fall through to check whether directory itself holds .nki patches.
      }
    }

    if (candidates.length == beforeChildren) {
      final synthesized = await _detectUnindexedKontaktLibraryFolder(directory);
      if (synthesized != null) {
        candidates.add(synthesized);
      }
    }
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
    infoContainers.sort(
      (a, b) => _fileName(
        a.path,
      ).toLowerCase().compareTo(_fileName(b.path).toLowerCase()),
    );

    final files = nicnt.isNotEmpty ? nicnt : infoContainers;
    if (files.isEmpty) {
      return const _FolderRead(_FolderKind.missingMetadata);
    }

    final contentPath = await _resolveContentPath(directory);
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

  /// Detects Open-Kontakt ("KONTAKT ONLY") library folders that contain
  /// playable `.nki` / `.nkm` patches without a `.nicnt` or `*_info.nkx` file,
  /// preparing a synthesized `.nicnt` candidate.
  Future<KontaktLibraryCandidate?> _detectUnindexedKontaktLibraryFolder(
    Directory directory,
  ) async {
    final resolvedDirectory = await _resolveUnindexedContentDirectory(
      directory,
    );
    if (_isFilesystemRoot(resolvedDirectory.path)) return null;
    if (await _hasMetadataFiles(resolvedDirectory)) return null;
    if (!await _containsPlayableKontaktPatch(resolvedDirectory)) return null;

    final rawFolderName = _fileName(resolvedDirectory.path);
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

class _FolderRead {
  const _FolderRead(this.kind, {this.candidates = const []});

  final _FolderKind kind;
  final List<KontaktLibraryCandidate> candidates;
}
