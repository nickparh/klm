import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:kontakt_library_manager/core/metadata/native_access_catalog.dart';
import 'package:kontakt_library_manager/core/metadata/nicnt_container.dart';
import 'package:kontakt_library_manager/core/metadata/product_hints_parser.dart';
import 'package:kontakt_library_manager/core/metadata/snpid_aligner.dart';
import 'package:kontakt_library_manager/core/models/kontakt_library.dart';
import 'package:kontakt_library_manager/core/models/kontakt_mutation.dart';
import 'package:kontakt_library_manager/core/validation/library_validator.dart';
import 'package:kontakt_library_manager/core/validation/classic_order_validator.dart';
import 'package:kontakt_library_manager/features/mutations/library_candidate_scanner.dart';
import 'package:kontakt_library_manager/platform/inventory_assembler.dart';
import 'package:kontakt_library_manager/platform/kontakt_platform.dart';
import 'package:kontakt_library_manager/platform/windows/windows_native_mutation_codec.dart';
import 'package:kontakt_library_manager/platform/windows/kontakt8_database.dart';
import 'package:kontakt_library_manager/platform/windows/windows_portable_settings.dart';

class WindowsKontaktPlatform
    implements KontaktPlatform, KontaktXmlCreator, KontaktNicntRebuilder {
  static const _registryChannel = MethodChannel(
    'com.juanayala.kontaktLibraryManager/windows_registry',
  );
  static const _shellChannel = MethodChannel(
    'com.juanayala.kontaktLibraryManager/windows_shell',
  );

  WindowsKontaktPlatform({
    ProductHintsParser parser = const ProductHintsParser(),
    LibraryValidator validator = const LibraryValidator(),
    LibraryCandidateScanner candidateScanner = const LibraryCandidateScanner(),
    WindowsPortableSupport? portableSupport,
    this.serviceCenterPath,
    this.installedProductsPath,
  }) : _parser = parser,
       _validator = validator,
       _candidateScanner = candidateScanner,
       portableSupport = portableSupport ?? WindowsPortableSupport();

  final ProductHintsParser _parser;
  final LibraryValidator _validator;
  final LibraryCandidateScanner _candidateScanner;
  final ClassicOrderValidator _classicOrderValidator =
      const ClassicOrderValidator();
  final WindowsPortableSupport portableSupport;
  final String? serviceCenterPath;
  final String? installedProductsPath;

  bool get _portableMode => portableSupport.enabled;

  @override
  PlatformCapabilities get capabilities => const PlatformCapabilities(
    platformName: 'Windows',
    canReadInventory: true,
    privilegedMutationsAvailable: true,
    registryLayoutVerified: true,
    canManageClassicOrder: true,
  );

  Directory get _serviceCenterDirectory {
    final programFiles =
        Platform.environment['PROGRAMFILES'] ?? r'C:\Program Files';
    return Directory(
      serviceCenterPath ??
          '$programFiles${Platform.pathSeparator}Common Files'
              '${Platform.pathSeparator}Native Instruments'
              '${Platform.pathSeparator}Service Center',
    );
  }

  @override
  Future<NativeAccessCatalog?> loadNativeAccessCatalog() {
    return NativeAccessCatalog.load(_serviceCenterDirectory, parser: _parser);
  }

  @override
  Future<InventorySnapshot> scanLibraries() async {
    if (_portableMode) return _scanPortableLibraries();

    return _scanStandardLibraries();
  }

  Future<InventorySnapshot> _scanStandardLibraries() async {
    final totalStopwatch = Stopwatch()..start();
    final assembler = InventoryAssembler();
    final diagnostics = <InventoryDiagnostic>[];
    final knownIdentities = <String>{};
    final excludedIdentities = <String>{};
    final registryResult = _readRegistryRecords();
    final databaseResult = _readKontakt8Database();
    final programFiles =
        Platform.environment['PROGRAMFILES'] ?? r'C:\Program Files';
    final publicDirectory =
        Platform.environment['PUBLIC'] ?? r'C:\Users\Public';

    final serviceCenter = Directory(
      serviceCenterPath ??
          '$programFiles${Platform.pathSeparator}Common Files${Platform.pathSeparator}Native Instruments${Platform.pathSeparator}Service Center',
    );
    final xmlStopwatch = Stopwatch()..start();
    await _readXmlDirectory(
      serviceCenter,
      assembler,
      diagnostics,
      knownIdentities,
      excludedIdentities,
    );
    xmlStopwatch.stop();
    final jsonStopwatch = Stopwatch()..start();
    final primaryInstalledProducts =
        installedProductsPath ??
        '$publicDirectory${Platform.pathSeparator}Documents${Platform.pathSeparator}Native Instruments${Platform.pathSeparator}installed_products';
    await _readJsonDirectory(
      Directory(primaryInstalledProducts),
      assembler,
      diagnostics,
      knownIdentities,
      excludedIdentities,
    );
    const fallbackInstalledProducts =
        r'C:\Users\Public\Documents\Native Instruments\installed_products';
    if (installedProductsPath == null &&
        primaryInstalledProducts.toLowerCase() !=
            fallbackInstalledProducts.toLowerCase()) {
      await _readJsonDirectory(
        Directory(fallbackInstalledProducts),
        assembler,
        diagnostics,
        knownIdentities,
        excludedIdentities,
      );
    }
    jsonStopwatch.stop();
    final loadedRegistry = await registryResult;
    diagnostics.addAll(loadedRegistry.diagnostics);
    await _addRegistryRecords(
      loadedRegistry.records,
      assembler,
      knownIdentities,
      excludedIdentities,
    );

    final database = await databaseResult;
    if (database.diagnostic != null) diagnostics.add(database.diagnostic!);
    final validationStopwatch = Stopwatch()..start();
    var prevalidated = await applyNativeAccessCatalogIfNeeded(
      assembler.build(),
      serviceCenter,
      parser: _parser,
    );
    if (database.rows != null) {
      final evaluated = Kontakt8Database.apply(prevalidated, database.rows!);
      final comparable = prevalidated
          .where(
            (library) =>
                library.contentPath?.trim().isNotEmpty == true &&
                (library.hasLegacyRegistration || library.hasInstalledProduct),
          )
          .length;
      final unmatched = evaluated
          .where(
            (library) => library.issues.any(
              (issue) => issue.code == 'kontakt8_db_no_match',
            ),
          )
          .length;
      // Zero coverage across every registration is an inconclusive database
      // comparison, not evidence that each library is missing from Kontakt.
      if (comparable > 0 && unmatched == comparable) {
        diagnostics.add(
          InventoryDiagnostic(
            code: 'kontakt8_db_unmatched_all',
            title: 'Kontakt 8 database could not be matched',
            message:
                'No registrations could be matched to the database. Their status in Kontakt was not established.',
            severity: IssueSeverity.warning,
            detail:
                'LOCALAPPDATA: ${Platform.environment['LOCALAPPDATA'] ?? '—'}. '
                'Registrations: $comparable. '
                '${_describeDatabaseRows(database.rows!)} '
                '${_describeDatabaseProvenance(database.provenance)}',
          ),
        );
      } else {
        prevalidated = evaluated;
      }
    }
    prevalidated = await _applyNicntTrailerChecks(prevalidated);
    final libraries =
        await _validator.validateAsync(
            prevalidated,
            pathProbe: _probeContentPath,
          )
          ..sort(
            (left, right) =>
                left.name.toLowerCase().compareTo(right.name.toLowerCase()),
          );
    validationStopwatch.stop();
    totalStopwatch.stop();
    if (!kReleaseMode) {
      debugPrint(
        '[KLM inventory] XML=${xmlStopwatch.elapsedMilliseconds}ms '
        'JSON=${jsonStopwatch.elapsedMilliseconds}ms '
        'Registry=${loadedRegistry.elapsed.inMilliseconds}ms '
        '(${loadedRegistry.source}) '
        'Validation=${validationStopwatch.elapsedMilliseconds}ms '
        'Total=${totalStopwatch.elapsedMilliseconds}ms '
        'Libraries=${libraries.length}',
      );
    }
    return InventorySnapshot(
      libraries: libraries,
      diagnostics: diagnostics,
      scannedAt: DateTime.now(),
    );
  }

  Future<InventorySnapshot> _scanPortableLibraries() async {
    final assembler = InventoryAssembler();
    final diagnostics = <InventoryDiagnostic>[];
    final rootPath = portableSupport.rootPath;
    if (rootPath == null || rootPath.trim().isEmpty) {
      diagnostics.add(
        const InventoryDiagnostic(
          code: 'portable_path_missing',
          title: 'Ruta de Kontakt Portable no configurada',
          message: 'Selecciona la carpeta de Kontakt Portable en Ajustes.',
          severity: IssueSeverity.error,
        ),
      );
    } else {
      try {
        final store = PortableSettingsStore(rootPath);
        final records = await store.readRecords();
        for (final record in records) {
          final rawPath = record.contentPath;
          assembler.add(
            name: record.name,
            regKey: record.section,
            snpid: record.snpid,
            contentPath: rawPath == null
                ? null
                : store.resolveContentPath(rawPath),
            visibility: record.visibility,
            userListIndex: record.userListIndex,
            source: RegistrationSource.portableSettings,
          );
        }
      } catch (error) {
        diagnostics.add(
          InventoryDiagnostic(
            code: 'portable_settings_failed',
            title: 'No se pudo leer Kontakt Portable',
            message: error.toString(),
            severity: IssueSeverity.error,
            detail: error.toString(),
          ),
        );
      }
    }

    final trailerChecked = await _applyNicntTrailerChecks(assembler.build());
    final libraries =
        await _validator.validateAsync(
            trailerChecked,
            pathProbe: _probeContentPath,
          )
          ..sort(
            (left, right) =>
                left.name.toLowerCase().compareTo(right.name.toLowerCase()),
          );
    return InventorySnapshot(
      libraries: libraries,
      diagnostics: diagnostics,
      scannedAt: DateTime.now(),
    );
  }

  Future<void> _readXmlDirectory(
    Directory directory,
    InventoryAssembler assembler,
    List<InventoryDiagnostic> diagnostics,
    Set<String> knownIdentities,
    Set<String> excludedIdentities,
  ) async {
    final entities = await _listDirectory(
      directory,
      diagnostics,
      missingCode: 'service_center_missing',
      missingTitle: 'Service Center no encontrado',
      missingMessage: 'No existe la carpeta compartida de Service Center.',
      permissionCode: 'windows_service_center_permission_denied',
      permissionTitle: 'Permiso denegado para Service Center',
      permissionMessage:
          'Windows no permitió leer la carpeta de Service Center.',
      unavailableCode: 'windows_service_center_unavailable',
      unavailableTitle: 'Service Center no disponible',
      unavailableMessage:
          'Windows no pudo enumerar la carpeta de Service Center.',
    );
    for (final entity in entities) {
      if (entity is! File || !entity.path.toLowerCase().endsWith('.xml')) {
        continue;
      }
      final fileName = _baseName(entity.path);
      if (NativeAccessCatalog.isCatalogFileName(fileName)) {
        continue;
      }
      final stem = fileName.substring(0, fileName.length - 4);
      try {
        final metadata = _parser.parseBytes(await entity.readAsBytes());
        if (!metadata.isKontaktLibraryMetadata) {
          if (metadata.isExplicitlyNonKontaktProduct) {
            _addIdentities(
              excludedIdentities,
              metadata.name,
              metadata.regKey,
              null,
            );
          }
          continue;
        }
        _addIdentities(
          knownIdentities,
          metadata.name,
          metadata.regKey,
          metadata.snpid,
        );
        assembler.add(
          name: metadata.name,
          regKey: metadata.regKey,
          serviceCenterStem: stem,
          originPath: entity.path,
          snpid: metadata.snpid,
          hu: metadata.hu,
          jdx: metadata.jdx,
          upid: metadata.upid,
          authSystem: metadata.authSystem,
          minimumKontaktVersion: metadata.minimumKontaktVersion,
          source: RegistrationSource.serviceCenter,
        );
      } on FileSystemException catch (error) {
        _addFileReadDiagnostic(
          diagnostics,
          error,
          area: 'service_center',
          path: entity.path,
        );
      } catch (_) {}
    }
  }

  Future<void> _readJsonDirectory(
    Directory directory,
    InventoryAssembler assembler,
    List<InventoryDiagnostic> diagnostics,
    Set<String> knownIdentities,
    Set<String> excludedIdentities,
  ) async {
    final entities = await _listDirectory(
      directory,
      diagnostics,
      missingCode: 'installed_products_missing',
      missingTitle: 'Catálogo moderno no encontrado',
      missingMessage: 'No existe installed_products para Kontakt 7/8.',
      permissionCode: 'windows_installed_products_permission_denied',
      permissionTitle: 'Permiso denegado para installed_products',
      permissionMessage:
          'Windows no permitió leer la carpeta installed_products.',
      unavailableCode: 'windows_installed_products_unavailable',
      unavailableTitle: 'Catálogo moderno no disponible',
      unavailableMessage:
          'Windows no pudo enumerar la carpeta installed_products.',
      reportIfMissing: false,
    );
    for (final entity in entities) {
      if (entity is! File || !entity.path.toLowerCase().endsWith('.json')) {
        continue;
      }
      try {
        final decoded = jsonDecode(await entity.readAsString());
        if (decoded is! Map<String, dynamic>) continue;
        final fileName = _baseName(entity.path);
        final name = fileName.substring(0, fileName.length - 5);
        var regKey = decoded['RegKey'] as String?;
        var snpid = decoded['SNPID'] as String?;
        if (KontaktLibrary.isKontaktEngineIdentity(name) ||
            KontaktLibrary.isKontaktEngineIdentity(regKey)) {
          continue;
        }
        final contentPath =
            (decoded['ContentDir'] ?? decoded['contentDir']) as String?;
        final identities = _identities(name, regKey, snpid);
        if (_intersects(excludedIdentities, identities)) {
          continue;
        }
        if (!_intersects(knownIdentities, identities)) {
          if (contentPath?.trim().isNotEmpty != true) continue;
          if (snpid?.trim().isNotEmpty != true) {
            final metadata = await _candidateScanner.readKontaktLibraryMetadata(
              contentPath!.trim(),
            );
            if (metadata == null) continue;
            snpid = metadata.snpid;
            if (regKey?.trim().isNotEmpty != true) {
              regKey = metadata.regKey;
            }
          }
        } else if (snpid?.trim().isNotEmpty != true &&
            contentPath?.trim().isNotEmpty == true) {
          final metadata = await _candidateScanner.readKontaktLibraryMetadata(
            contentPath!.trim(),
          );
          snpid = metadata?.snpid ?? snpid;
          if (regKey?.trim().isNotEmpty != true) {
            regKey = metadata?.regKey ?? regKey;
          }
        }
        knownIdentities.addAll(_identities(name, regKey, snpid));
        assembler.add(
          name: name,
          regKey: regKey,
          installedProductStem: name,
          originPath: entity.path,
          snpid: snpid,
          contentPath: contentPath,
          source: RegistrationSource.installedProducts,
        );
      } on FileSystemException catch (error) {
        _addFileReadDiagnostic(
          diagnostics,
          error,
          area: 'installed_products',
          path: entity.path,
        );
      } catch (error) {
        diagnostics.add(
          InventoryDiagnostic(
            code: 'invalid_json',
            title: 'JSON ilegible',
            message: '${entity.path}: $error',
            severity: IssueSeverity.warning,
            detail: '${entity.path}: $error',
          ),
        );
      }
    }
  }

  void _addFileReadDiagnostic(
    List<InventoryDiagnostic> diagnostics,
    FileSystemException error, {
    required String area,
    required String path,
  }) {
    final permissionDenied = error.osError?.errorCode == 5;
    diagnostics.add(
      InventoryDiagnostic(
        code: permissionDenied
            ? 'windows_${area}_file_permission_denied'
            : 'windows_${area}_file_unavailable',
        title: permissionDenied
            ? 'Permiso denegado para un archivo de $area'
            : 'Archivo de $area no disponible',
        message: permissionDenied
            ? 'Windows no permitió leer $path.'
            : 'Windows no pudo leer $path.',
        severity: IssueSeverity.warning,
        detail: error.toString(),
      ),
    );
  }

  Future<List<FileSystemEntity>> _listDirectory(
    Directory directory,
    List<InventoryDiagnostic> diagnostics, {
    required String missingCode,
    required String missingTitle,
    required String missingMessage,
    required String permissionCode,
    required String permissionTitle,
    required String permissionMessage,
    required String unavailableCode,
    required String unavailableTitle,
    required String unavailableMessage,
    bool reportIfMissing = true,
  }) async {
    try {
      return await directory.list(followLinks: false).toList();
    } on FileSystemException catch (error) {
      final code = error.osError?.errorCode;
      final isMissing = code == 2 || code == 3 || code == 15;
      if (isMissing && !reportIfMissing) {
        return const <FileSystemEntity>[];
      }
      final isPermissionDenied = code == 5;
      diagnostics.add(
        InventoryDiagnostic(
          code: isMissing
              ? missingCode
              : isPermissionDenied
              ? permissionCode
              : unavailableCode,
          title: isMissing
              ? missingTitle
              : isPermissionDenied
              ? permissionTitle
              : unavailableTitle,
          message: isMissing
              ? missingMessage
              : isPermissionDenied
              ? permissionMessage
              : unavailableMessage,
          severity: IssueSeverity.warning,
          detail: error.toString(),
        ),
      );
      return const <FileSystemEntity>[];
    } catch (error) {
      diagnostics.add(
        InventoryDiagnostic(
          code: unavailableCode,
          title: unavailableTitle,
          message: unavailableMessage,
          severity: IssueSeverity.warning,
          detail: error.toString(),
        ),
      );
      return const <FileSystemEntity>[];
    }
  }

  /// Reads every library's single NICNT and flags containers whose binary
  /// trailer does not match the canonical layout. Read-only: nothing is
  /// modified during the scan, and non-anomalous containers stay untouched.
  Future<List<KontaktLibrary>> _applyNicntTrailerChecks(
    List<KontaktLibrary> libraries,
  ) async {
    final checked = <KontaktLibrary>[];
    for (final library in libraries) {
      LibraryIssue? issue;
      try {
        issue = await _nicntTrailerIssue(library);
      } catch (_) {
        // An inspection failure must never break the whole scan; the check
        // is a warning layer, not the inventory itself.
        issue = null;
      }
      LibraryIssue? rootIssue;
      try {
        rootIssue = issue == null
            ? await _missingRootNicntIssue(library)
            : null;
      } catch (_) {
        rootIssue = null;
      }
      final extra = <LibraryIssue>[?issue, ?rootIssue];
      checked.add(
        extra.isEmpty
            ? library
            : library.copyWith(issues: [...library.issues, ...extra]),
      );
    }
    return checked;
  }

  Future<LibraryIssue?> _nicntTrailerIssue(KontaktLibrary library) async {
    final path = library.contentPath?.trim();
    if (path == null || path.isEmpty) return null;
    final file = await _singleNicntFile(path);
    if (file == null) return null;
    try {
      if (await file.length() > 32 * 1024 * 1024) return null;
      final bytes = await file.readAsBytes();
      final inspection = NicntContainer.inspectTrailer(bytes);
      if (!inspection.anomalous) return null;
      return LibraryIssue(
        code: 'nicnt_trailer_anomaly',
        message:
            'The NICNT binary trailer has a non-standard layout. This alone is not an error: many such libraries load normally. '
            'Rebuild the trailer only if Kontakt refuses to load this library; the rebuild creates an automatic backup.',
        // Informational only: users confirmed dozens of libraries with this
        // layout loading fine in Kontakt, so it must not mark cards or the
        // "needs attention" counter. The manual rebuild action stays.
        severity: IssueSeverity.information,
      );
    } on FileSystemException {
      return null;
    }
  }

  /// Informational: the registered library root has no NICNT of its own
  /// (metadata only in `*_info.nkx` or in the registration). Folders that are
  /// instrument folders of another library are never flagged.
  Future<LibraryIssue?> _missingRootNicntIssue(KontaktLibrary library) async {
    final path = library.contentPath?.trim();
    if (path == null || path.isEmpty) return null;
    if (library.issues.any((i) => i.code.startsWith('content_'))) return null;
    if (!await Directory(path).exists()) return null;
    const scanner = LibraryCandidateScanner();
    if (await scanner.hasRootNicnt(path)) return null;
    if (await scanner.owningLibraryRootOf(path) != null) return null;
    return const LibraryIssue(
      code: 'missing_root_nicnt',
      message:
          'The library folder has no NICNT of its own. KLM can create the single root NICNT from the registration without changing it.',
      severity: IssueSeverity.information,
    );
  }

  Future<File?> _singleNicntFile(String contentPath) async {
    try {
      final files = await Directory(contentPath)
          .list(followLinks: false)
          .where((e) => e is File && e.path.toLowerCase().endsWith('.nicnt'))
          .toList();
      if (files.length != 1) return null;
      return files.single as File;
    } on FileSystemException {
      return null;
    }
  }

  /// Rebuilds a malformed NICNT trailer in place: backs the file up first,
  /// zeroes everything between the metadata and the trailing payload, and
  /// verifies the result before replacing the original. Metadata, SNPID, and
  /// authorization fields are never modified, and consistent containers are
  /// rejected so working registrations cannot be damaged.
  @override
  Future<void> rebuildNicntTrailer(KontaktLibrary library) async {
    final path = library.contentPath?.trim();
    if (path == null || path.isEmpty) {
      throw const FormatException('The library content path is missing.');
    }
    final file = await _singleNicntFile(path);
    if (file == null) {
      throw const FormatException(
        'Exactly one readable NICNT is required to rebuild the trailer.',
      );
    }
    if (await file.length() > 32 * 1024 * 1024) {
      throw const FormatException('The NICNT is too large.');
    }
    final original = await file.readAsBytes();
    final inspection = NicntContainer.inspectTrailer(original);
    if (!inspection.isContainer || !inspection.anomalous) {
      throw const FormatException(
        'The NICNT trailer is already consistent; nothing was changed.',
      );
    }
    if (NicntContainer.trailerLooksLikeRealPayload(original)) {
      throw const FormatException(
        'The NICNT trailer holds real resource data; rebuilding could destroy it. Nothing was changed.',
      );
    }
    final xmlEnd = NicntContainer.productHintsEnd(original);
    if (xmlEnd < 0) {
      throw const FormatException(
        'The NICNT has no readable ProductHints extent; nothing was changed.',
      );
    }
    final sanitized = NicntContainer.sanitizeTrailer(original);
    if (sanitized.length != original.length ||
        !NicntContainer.validateContainerBytes(sanitized) ||
        NicntContainer.inspectTrailer(sanitized).anomalous) {
      throw const FormatException(
        'The sanitized NICNT failed verification; nothing was changed.',
      );
    }
    for (var i = 0; i < xmlEnd; i++) {
      if (sanitized[i] != original[i]) {
        throw const FormatException(
          'Sanitization would modify the metadata region; nothing was changed.',
        );
      }
    }
    await _ensureKontaktClosed();
    final backupPath = await _reserveBackupPath(file.path);
    try {
      await File(backupPath).writeAsBytes(original, flush: true);
    } on FileSystemException {
      rethrow;
    }
    try {
      await NicntContainer.replaceFileAtomically(file, sanitized);
    } on FileSystemException {
      // Best-effort rollback: the backup still holds the original bytes.
      try {
        await File(backupPath).copy(file.path);
      } on FileSystemException {
        // Keep the backup; the user can restore it manually.
      }
      rethrow;
    }
  }

  Future<String> _reserveBackupPath(String target) async {
    final base = '$target.klm-backup';
    if (!await File(base).exists()) return base;
    final stamp = DateTime.now().millisecondsSinceEpoch;
    var attempt = 1;
    while (true) {
      final candidate = '$base-$stamp-${attempt++}';
      if (!await File(candidate).exists()) return candidate;
    }
  }

  Future<
    ({
      List<Map<String, Object?>>? rows,
      InventoryDiagnostic? diagnostic,
      Map<String, Object?>? provenance,
    })
  >
  _readKontakt8Database() async {
    try {
      final raw = await _registryChannel.invokeMethod<Object?>(
        'readKontakt8Database',
      );
      if (raw == null) {
        // No payload means the method is not implemented on this platform;
        // that stays silent like MissingPluginException does.
        return (rows: null, diagnostic: null, provenance: null);
      }
      if (raw is! Map) {
        return (
          rows: null,
          diagnostic: InventoryDiagnostic(
            code: 'kontakt8_db_unavailable',
            title: 'Kontakt 8 database not checked',
            message: 'The Kontakt 8 database could not be checked.',
            severity: IssueSeverity.warning,
            detail: 'Unexpected database payload: ${raw.runtimeType}',
          ),
          provenance: null,
        );
      }
      if (raw['status'] == 'missing') {
        return (
          rows: null,
          diagnostic: const InventoryDiagnostic(
            code: 'kontakt8_db_missing',
            title: 'Kontakt 8 database not found',
            message:
                'The Kontakt 8 database was not found; its state could not be checked.',
            severity: IssueSeverity.warning,
          ),
          provenance: null,
        );
      }
      if (raw['status'] != 'ok' || raw['rows'] is! List) {
        return (
          rows: null,
          diagnostic: const InventoryDiagnostic(
            code: 'kontakt8_db_unavailable',
            title: 'Kontakt 8 database not checked',
            message: 'The Kontakt 8 database could not be checked.',
            severity: IssueSeverity.warning,
          ),
          provenance: null,
        );
      }
      return (
        rows: _decodeRegistryRecords(raw['rows'] as List<Object?>),
        diagnostic: null,
        provenance: _decodeDatabaseProvenance(raw),
      );
    } on MissingPluginException {
      return (rows: null, diagnostic: null, provenance: null);
    } catch (e) {
      return (
        rows: null,
        diagnostic: InventoryDiagnostic(
          code: 'kontakt8_db_unavailable',
          title: 'Kontakt 8 database not checked',
          message: 'The Kontakt 8 database could not be checked.',
          severity: IssueSeverity.warning,
          detail: e.toString(),
        ),
        provenance: null,
      );
    }
  }

  /// Every payload field besides `status` and `rows` describes the file this
  /// read-only snapshot came from (path, size, modification time, WAL/SHM
  /// sidecars). Empty output means the native side supplied no provenance.
  Map<String, Object?>? _decodeDatabaseProvenance(Map raw) {
    const reserved = {'status', 'rows'};
    final provenance = <String, Object?>{};
    for (final entry in raw.entries) {
      final key = entry.key;
      if (key is String && !reserved.contains(key)) {
        provenance[key] = entry.value;
      }
    }
    return provenance.isEmpty ? null : provenance;
  }

  String _describeDatabaseProvenance(Map<String, Object?>? provenance) {
    if (provenance == null) {
      return 'DB file provenance was not provided by the native bridge.';
    }
    final path = provenance['databasePath'];
    final size = provenance['databaseSize'];
    final modified = provenance['databaseModified'];
    final modifiedText = modified is int && modified > 0
        ? DateTime.fromMillisecondsSinceEpoch(
            modified * 1000,
          ).toUtc().toIso8601String()
        : 'unknown';
    final wal = provenance['walFilePresent'] == true ? 'present' : 'absent';
    final shm = provenance['shmFilePresent'] == true ? 'present' : 'absent';
    return 'DB file: ${path ?? 'unknown'} '
        '(${size is int ? '$size bytes' : 'size unknown'}, '
        'modified $modifiedText, wal: $wal, shm: $shm).';
  }

  String _describeDatabaseRows(List<Map<String, Object?>> rows) {
    final withoutPath = rows
        .where(
          (row) => row['path'] is! String || (row['path'] as String).isEmpty,
        )
        .length;
    final sample = rows
        .take(12)
        .map(
          (row) => '${row['path'] ?? '<no path>'} [${row['productId'] ?? '—'}]',
        )
        .join('; ');
    return 'Rows: ${rows.length} (without path: $withoutPath). '
        'Sample DB rows: $sample.';
  }

  Future<_RegistryReadResult> _readRegistryRecords() async {
    final stopwatch = Stopwatch()..start();
    try {
      final rawRecords =
          await _registryChannel.invokeListMethod<Object?>('readInventory') ??
          const <Object?>[];
      stopwatch.stop();
      return _RegistryReadResult(
        records: _decodeRegistryRecords(rawRecords),
        source: 'native',
        elapsed: stopwatch.elapsed,
      );
    } on MissingPluginException catch (error) {
      return _nativeRegistryReadFailure(
        error,
        stopwatch,
        code: 'windows_registry_bridge_unavailable',
        message:
            'El componente nativo de Windows no está disponible. Reinstala o actualiza Kontakt Library Manager.',
      );
    } on PlatformException catch (error) {
      final accessDenied = error.code == 'registry_access_denied';
      return _nativeRegistryReadFailure(
        error,
        stopwatch,
        code: accessDenied
            ? 'windows_registry_access_denied'
            : 'windows_registry_native_failed',
        message: accessDenied
            ? 'Windows no permitió leer el Registro de Native Instruments.'
            : 'No se pudo leer el Registro de Native Instruments con el componente nativo.',
      );
    }
  }

  _RegistryReadResult _nativeRegistryReadFailure(
    Object error,
    Stopwatch stopwatch, {
    required String code,
    required String message,
  }) {
    stopwatch.stop();
    return _RegistryReadResult(
      source: 'native',
      elapsed: stopwatch.elapsed,
      diagnostics: <InventoryDiagnostic>[
        InventoryDiagnostic(
          code: code,
          title: 'No se pudo leer el Registro',
          message: message,
          severity: IssueSeverity.warning,
          detail: error.toString(),
        ),
      ],
    );
  }

  List<Map<String, Object?>> _decodeRegistryRecords(List<Object?> rawRecords) {
    final records = <Map<String, Object?>>[];
    for (final rawRecord in rawRecords) {
      if (rawRecord is! Map) continue;
      final record = <String, Object?>{};
      for (final entry in rawRecord.entries) {
        final key = entry.key;
        if (key is String) record[key] = entry.value;
      }
      records.add(record);
    }
    return records;
  }

  Future<void> _addRegistryRecords(
    List<Map<String, Object?>> records,
    InventoryAssembler assembler,
    Set<String> knownIdentities,
    Set<String> excludedIdentities,
  ) async {
    final seenRegistryIdentities = <String>{};
    for (final record in records) {
      final subKey = record['subKey'] as String?;
      final hivePath = record['hivePath'] as String?;
      final regKey = (record['regKey'] as String?) ?? subKey;
      var snpid = record['snpid'] as String?;
      final contentPath = record['contentPath'] as String?;
      if (regKey == null) continue;
      final name = record['name'] as String? ?? regKey;
      if (KontaktLibrary.isKontaktEngineIdentity(name) ||
          KontaktLibrary.isKontaktEngineIdentity(regKey) ||
          KontaktLibrary.isKontaktEngineIdentity(subKey)) {
        continue;
      }
      final identities = _identities(name, regKey, snpid);
      if (subKey != null && subKey.trim().isNotEmpty) {
        identities.add(subKey.trim().toLowerCase());
      }
      final isKnownLibrary = _intersects(knownIdentities, identities);
      final isExcluded = _intersects(excludedIdentities, identities);
      if (isExcluded) continue;
      if (!isKnownLibrary) {
        // A registry key alone is a registration Kontakt shows in its
        // library list even when the content folder is gone ("Library not
        // found"). Keep such orphan registrations instead of hiding them:
        // they are visible with an issue and can be removed from KLM.
        final hasSnpid = snpid?.trim().isNotEmpty == true;
        final hasPath = contentPath?.trim().isNotEmpty == true;
        if (!hasSnpid && hasPath) {
          final metadata = await _candidateScanner.readKontaktLibraryMetadata(
            contentPath!.trim(),
          );
          if (metadata != null) snpid = metadata.snpid;
        }
        final recoveredSnpid = snpid?.trim().isNotEmpty == true;
        final hasLibraryMarkers =
            _intValue(record['visibility']) != null ||
            _intValue(record['userListIndex']) != null;
        final orphanRegistration =
            hasPath && !_looksLikeApplicationContentPath(contentPath!);
        if (!recoveredSnpid && !hasLibraryMarkers && !orphanRegistration) {
          continue;
        }
      }
      final resolvedIdentities = _identities(name, regKey, snpid);
      if (subKey != null && subKey.trim().isNotEmpty) {
        resolvedIdentities.add(subKey.trim().toLowerCase());
      }
      knownIdentities.addAll(resolvedIdentities);
      final isFirstRegistryRecord = !_intersects(
        seenRegistryIdentities,
        resolvedIdentities,
      );
      seenRegistryIdentities.addAll(resolvedIdentities);
      if (isFirstRegistryRecord) {
        assembler.add(
          name: name,
          regKey: regKey,
          registrySubKey: subKey,
          originPath: hivePath,
          snpid: snpid,
          contentPath: contentPath,
          visibility: _intValue(record['visibility']),
          userListIndex: _intValue(record['userListIndex']),
          preferContentPath: true,
          preferValues: true,
          source: RegistrationSource.windowsRegistry,
        );
      } else {
        assembler.add(
          name: name,
          regKey: regKey,
          registrySubKey: subKey,
          originPath: hivePath,
          snpid: snpid,
          contentPath: contentPath,
          visibility: _intValue(record['visibility']),
          userListIndex: _intValue(record['userListIndex']),
          preferContentPath: false,
          preferValues: false,
          source: RegistrationSource.windowsRegistry,
        );
      }
    }
  }

  Set<String> _identities(String name, String? regKey, String? snpid) {
    return {name, ?regKey, ?snpid}
        .map((value) => value.trim().toLowerCase())
        .where((value) => value.isNotEmpty)
        .toSet();
  }

  /// Content paths under the OS install directories belong to applications
  /// (Kontakt itself, Guitar Rig, Native Access), not to sample libraries,
  /// so a key pointing there without SNPID or list markers is not a library
  /// registration.
  bool _looksLikeApplicationContentPath(String path) {
    final normalized = path.trim().toLowerCase();
    final prefixes = <String>[
      Platform.environment['PROGRAMFILES'] ?? r'C:\Program Files',
      Platform.environment['PROGRAMFILES(X86)'] ?? r'C:\Program Files (x86)',
      Platform.environment['PROGRAMDATA'] ?? r'C:\ProgramData',
    ];
    for (final prefix in prefixes) {
      final clean = prefix.trim().toLowerCase();
      if (clean.isEmpty) continue;
      if (normalized == clean || normalized.startsWith('$clean\\')) {
        return true;
      }
    }
    return false;
  }

  void _addIdentities(
    Set<String> destination,
    String name,
    String? regKey,
    String? snpid,
  ) {
    destination.addAll(_identities(name, regKey, snpid));
  }

  bool _intersects(Set<String> left, Set<String> right) {
    return right.any(left.contains);
  }

  Future<ContentPathAccess> _probeContentPath(String path) async {
    try {
      await Directory(path).list(followLinks: false).take(1).drain<void>();
      return ContentPathAccess.available;
    } on FileSystemException catch (error) {
      return switch (error.osError?.errorCode) {
        5 => ContentPathAccess.permissionDenied,
        2 || 3 || 15 || 18 || 21 || 267 => ContentPathAccess.missing,
        _ => ContentPathAccess.unavailable,
      };
    } catch (_) {
      return ContentPathAccess.unavailable;
    }
  }

  int? _intValue(Object? value) {
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }

  @override
  Future<void> revealInFileManager(String path) async {
    try {
      await _shellChannel.invokeMethod<void>(
        'revealInExplorer',
        _windowsRevealPath(path),
      );
    } on MissingPluginException {
      throw PlatformException(
        code: 'native_shell_bridge_unavailable',
        message:
            'The native Windows shell component is unavailable. Reinstall or update Kontakt Library Manager.',
      );
    } on PlatformException {
      throw FileSystemException('El Explorador no pudo mostrar la ruta.', path);
    }
  }

  /// Drops a trailing separator. A drive root such as `C:\` stays intact.
  String _windowsRevealPath(String path) {
    var normalized = path.trim().replaceAll('/', r'\');
    while (normalized.length > 3 &&
        (normalized.endsWith(r'\') || normalized.endsWith(' '))) {
      normalized = normalized.substring(0, normalized.length - 1);
    }
    return normalized;
  }

  @override
  Future<void> saveClassicLibraryOrder(List<KontaktLibrary> libraries) async {
    _classicOrderValidator.validate(libraries);
    if (_portableMode) {
      final rootPath = portableSupport.rootPath;
      if (rootPath == null) {
        throw const PortableSettingsException(
          'La ruta de Kontakt Portable no está configurada.',
        );
      }
      await PortableSettingsStore(rootPath).saveClassicOrder(libraries);
      return;
    }

    if (libraries.length > 10000) {
      throw const FormatException('The classic Kontakt order is too large.');
    }

    final entries = <Map<String, Object>>[];
    var orderPosition = 0;
    for (final library in libraries) {
      final regKey = library.regKey ?? library.name;
      if (KontaktLibrary.isKontaktEngineIdentity(regKey) ||
          KontaktLibrary.isKontaktEngineIdentity(library.name)) {
        continue;
      }
      if (!_isSafeRegistryComponent(regKey) ||
          !_isSafeRegistryComponent(library.name)) {
        throw FormatException('Unsafe Kontakt registry key: $regKey');
      }
      orderPosition++;
      entries.add({
        'regKey': regKey,
        'name': library.name,
        'snpid': ?library.snpid,
        // Kontakt's classic browser stores positions as a one-based sequence.
        'userListIndex': orderPosition,
      });
    }

    try {
      await _registryChannel.invokeMethod<void>('writeClassicOrder', entries);
      return;
    } on MissingPluginException {
      throw PlatformException(
        code: 'native_registry_bridge_unavailable',
        message:
            'The native Windows registry component is unavailable. Reinstall or update Kontakt Library Manager.',
      );
    }
  }

  @override
  Future<LibraryCandidateScanResult> chooseLibraryCandidates({
    required bool allowMultiple,
  }) async {
    const options = FileDialogOptions(canCreateDirectories: false);
    final paths = allowMultiple
        ? await FileSelectorPlatform.instance.getDirectoryPathsWithOptions(
            options,
          )
        : <String?>[
            await FileSelectorPlatform.instance.getDirectoryPathWithOptions(
              options,
            ),
          ];
    final catalog = await loadNativeAccessCatalog();
    return _candidateScanner.scanDirectories(
      paths.whereType<String>(),
      catalog: catalog,
    );
  }

  @override
  Future<List<KontaktLibraryCandidate>> scanLibraryCandidatesAt(
    String directoryPath,
  ) async {
    final catalog = await loadNativeAccessCatalog();
    return _candidateScanner.scanDirectory(directoryPath, catalog: catalog);
  }

  @override
  Future<String?> chooseContentDirectory() async {
    final path = await FileSelectorPlatform.instance
        .getDirectoryPathWithOptions(
          const FileDialogOptions(canCreateDirectories: false),
        );
    if (path == null) return null;
    return Directory(path).resolveSymbolicLinks();
  }

  @override
  Future<PrivilegedHelperStatus> enablePrivilegedHelper() =>
      privilegedHelperStatus();

  @override
  Future<PrivilegedHelperStatus> privilegedHelperStatus() async =>
      _portableMode || await _elevatorFile.exists()
      ? PrivilegedHelperStatus.enabled
      : PrivilegedHelperStatus.unavailable;

  @override
  Future<KontaktMutationResult> relocateLibrary(
    KontaktLibrary library,
    String contentPath,
  ) async {
    if (_portableMode) {
      final rootPath = portableSupport.rootPath;
      if (rootPath == null) {
        throw const PortableSettingsException(
          'La ruta de Kontakt Portable no está configurada.',
        );
      }
      await PortableSettingsStore(rootPath).relocate(library, contentPath);
      return KontaktMutationResult(
        operation: KontaktMutationType.relocate,
        libraryName: library.name,
        changedPaths: [PortableSettingsStore(rootPath).settingsPath],
      );
    }
    await _ensureKontaktClosed();
    return _executeMutation(
      KontaktMutationRequest.relocate(library, contentPath).payload,
    );
  }

  @override
  Future<KontaktMutationResult> removeLibrary(KontaktLibrary library) async {
    if (_portableMode) {
      final rootPath = portableSupport.rootPath;
      if (rootPath == null) {
        throw const PortableSettingsException(
          'La ruta de Kontakt Portable no está configurada.',
        );
      }
      await PortableSettingsStore(rootPath).remove(library);
      return KontaktMutationResult(
        operation: KontaktMutationType.remove,
        libraryName: library.name,
        changedPaths: [PortableSettingsStore(rootPath).settingsPath],
      );
    }
    await _ensureKontaktClosed();
    final payloads = _removePayloadsForLibrary(library);
    final List<KontaktMutationResult> results;
    if (payloads.length == 1) {
      results = <KontaktMutationResult>[
        await _executeMutation(payloads.single),
      ];
    } else {
      results = await _executeMutations(payloads);
    }
    final extraPaths = await _cleanupCurrentUserAndJsonResiduals(
      <KontaktLibrary>[library],
    );
    return KontaktMutationResult(
      operation: KontaktMutationType.remove,
      libraryName: library.name,
      changedPaths: <String>{
        for (final result in results) ...result.changedPaths,
        ...extraPaths,
      }.toList(growable: false),
    );
  }

  @override
  Future<List<KontaktMutationResult>> removeLibraries(
    List<KontaktLibrary> libraries,
  ) async {
    if (libraries.isEmpty) return const [];
    if (_portableMode || libraries.length == 1) {
      final results = <KontaktMutationResult>[];
      for (final library in libraries) {
        results.add(await removeLibrary(library));
      }
      return results;
    }
    await _ensureKontaktClosed();
    final operations = <Map<String, Object>>[];
    final seenPairs = <String>{};
    for (final library in libraries) {
      for (final payload in _removePayloadsForLibrary(library)) {
        final name = (payload['name'] as String).toLowerCase();
        final regKey = (payload['regKey'] as String).toLowerCase();
        if (seenPairs.add('$name\u0000$regKey')) {
          operations.add(payload);
        }
      }
    }
    if (operations.isEmpty) return const [];
    final results = <KontaktMutationResult>[];
    if (operations.length == 1) {
      results.add(await _executeMutation(operations.single));
    } else {
      for (
        var start = 0;
        start < operations.length;
        start += WindowsNativeMutationCodec.maxOperations
      ) {
        final end =
            start + WindowsNativeMutationCodec.maxOperations < operations.length
            ? start + WindowsNativeMutationCodec.maxOperations
            : operations.length;
        final chunk = operations.sublist(start, end);
        if (chunk.length == 1) {
          results.add(await _executeMutation(chunk.single));
        } else {
          results.addAll(await _executeMutations(chunk));
        }
      }
    }
    await _cleanupCurrentUserAndJsonResiduals(libraries);
    return results;
  }

  Future<void> _ensureKontaktClosed() async {
    try {
      final running = await _registryChannel.invokeMethod<bool>(
        'isKontaktRunning',
      );
      if (running == true) {
        throw PlatformException(
          code: 'kontakt_running',
          message:
              'Close Kontakt and any DAW using Kontakt before modifying libraries.',
        );
      }
    } on MissingPluginException {
      // Headless unit tests may not bind the native registry MethodChannel.
    }
  }

  Future<List<String>> _cleanupCurrentUserAndJsonResiduals(
    List<KontaktLibrary> libraries,
  ) async {
    final removedPaths = <String>[];
    final identities = <String>{};
    final contentPaths = <String>{};
    for (final library in libraries) {
      void addIdentity(String? raw) {
        if (raw == null ||
            raw.trim().isEmpty ||
            KontaktLibrary.isKontaktEngineIdentity(raw)) {
          return;
        }
        identities.add(raw);
        identities.add(raw.trim());
      }

      addIdentity(library.name);
      addIdentity(library.regKey);
      for (final key in library.registryKeys) {
        addIdentity(key);
      }
      for (final stem in library.serviceCenterStems) {
        addIdentity(stem);
      }
      for (final stem in library.installedProductStems) {
        addIdentity(stem);
      }
      final path = library.contentPath?.trim();
      if (path != null && path.isNotEmpty) {
        contentPaths.add(path);
      }
      for (final origin in library.originPaths) {
        if (origin.toLowerCase().endsWith('.json')) {
          try {
            final file = File(origin);
            if (await file.exists()) {
              await file.delete();
              removedPaths.add(origin);
            }
          } catch (_) {}
        }
      }
    }
    if (identities.isNotEmpty || contentPaths.isNotEmpty) {
      try {
        final removed = await _registryChannel.invokeListMethod<Object?>(
          'removeCurrentUserKeys',
          <String, Object>{
            'identities': identities.toList(growable: false),
            'contentPaths': contentPaths.toList(growable: false),
          },
        );
        if (removed != null) {
          removedPaths.addAll(removed.whereType<String>());
        }
      } on MissingPluginException {
        // Headless unit tests may not bind the native registry MethodChannel.
      } catch (_) {}
    }
    return removedPaths;
  }

  /// Expands all discovered XML/JSON stems and Registry subkeys merged into
  /// [library] so deletion removes mismatched filenames and subkeys too.
  @visibleForTesting
  List<Map<String, Object>> removePayloadsForTesting(KontaktLibrary library) =>
      _removePayloadsForLibrary(library);

  List<Map<String, Object>> _removePayloadsForLibrary(KontaktLibrary library) {
    final fileStems = <String>[];
    final seenStems = <String>{};
    void addFileStem(String? raw) {
      final clean = raw?.trim();
      if (clean == null ||
          clean.isEmpty ||
          KontaktLibrary.isKontaktEngineIdentity(clean) ||
          !_isSafeFileComponent(clean)) {
        return;
      }
      if (seenStems.add(clean.toLowerCase())) {
        fileStems.add(clean);
      }
    }

    final regKeys = <String>[];
    final seenRegKeys = <String>{};
    void addRegKey(String? raw) {
      if (raw == null) return;
      if (_isSafeRegistryDeleteSubkey(raw) &&
          seenRegKeys.add(raw.toLowerCase())) {
        regKeys.add(raw);
      }
      final clean = raw.trim();
      if (_isSafeRegistryDeleteSubkey(clean) &&
          seenRegKeys.add(clean.toLowerCase())) {
        regKeys.add(clean);
      }
    }

    addFileStem(library.name);
    addFileStem(library.regKey);
    for (final stem in library.serviceCenterStems) {
      addFileStem(stem);
    }
    for (final stem in library.installedProductStems) {
      addFileStem(stem);
    }
    for (final key in library.registryKeys) {
      addFileStem(key);
    }

    addRegKey(library.regKey ?? library.name);
    addRegKey(library.name);
    for (final key in library.registryKeys) {
      addRegKey(key);
    }
    for (final stem in library.serviceCenterStems) {
      addRegKey(stem);
    }
    for (final stem in library.installedProductStems) {
      addRegKey(stem);
    }

    if (fileStems.isEmpty || regKeys.isEmpty) {
      return <Map<String, Object>>[
        KontaktMutationRequest.remove(library).payload,
      ];
    }

    final count = fileStems.length > regKeys.length
        ? fileStems.length
        : regKeys.length;
    return <Map<String, Object>>[
      for (var index = 0; index < count; index++)
        <String, Object>{
          'version': 1,
          'operation': KontaktMutationType.remove.name,
          'name':
              fileStems[index < fileStems.length
                  ? index
                  : fileStems.length - 1],
          'regKey':
              regKeys[index < regKeys.length ? index : regKeys.length - 1],
        },
    ];
  }

  @override
  Future<void> createMissingServiceXml(KontaktLibrary library) async {
    if (_portableMode || library.hasServiceCenter) {
      throw const FormatException(
        'An individual Service Center XML already exists or this mode is unsupported.',
      );
    }
    final path = library.contentPath?.trim();
    if (path == null || path.isEmpty) {
      throw const FormatException('The library content path is missing.');
    }
    final files = await Directory(path)
        .list(followLinks: false)
        .where((e) => e is File && e.path.toLowerCase().endsWith('.nicnt'))
        .toList();
    if (files.length != 1) {
      throw const FormatException(
        'Exactly one readable NICNT is required to create XML.',
      );
    }
    final file = files.single as File;
    if (await file.length() > 32 * 1024 * 1024) {
      throw const FormatException('The NICNT is too large.');
    }
    final document = _parser.parseDocumentBytes(await file.readAsBytes());
    final metadata = document.metadata;
    final regKey = library.regKey ?? library.name;
    if (!metadata.isKontaktContainerMetadata ||
        metadata.regKey.toLowerCase() != regKey.toLowerCase() ||
        library.snpid == null ||
        metadata.snpid.toLowerCase() != library.snpid!.toLowerCase()) {
      throw const FormatException(
        'The NICNT identity or SNPID does not match the current registration; no XML was created.',
      );
    }
    await _ensureKontaktClosed();
    await _executeMutation({
      'version': 1,
      'operation': 'createMissingXml',
      'name': metadata.name,
      'regKey': metadata.regKey,
      'snpid': metadata.snpid,
      'contentPath': path,
      'productHintsXml': document.xml,
    });
  }

  @override
  Future<KontaktMutationResult> upsertLibrary(
    KontaktLibraryCandidate candidate,
  ) async {
    final catalog = await loadNativeAccessCatalog();
    final aligned = SnpidAligner.alignCandidates(
      <KontaktLibraryCandidate>[candidate],
      catalog: catalog,
      parser: _parser,
    ).single;
    if (_portableMode) {
      final rootPath = portableSupport.rootPath;
      if (rootPath == null) {
        throw const PortableSettingsException(
          'La ruta de Kontakt Portable no está configurada.',
        );
      }
      await NicntContainer.materializeCandidateOnDisk(aligned);
      await PortableSettingsStore(rootPath).upsert(aligned);
      return KontaktMutationResult(
        operation: KontaktMutationType.upsert,
        libraryName: aligned.metadata.name,
        changedPaths: [PortableSettingsStore(rootPath).settingsPath],
      );
    }
    await _ensureKontaktClosed();
    await NicntContainer.materializeCandidateOnDisk(aligned);
    return _executeMutation(aligned.toUpsertRequest());
  }

  @override
  Future<List<KontaktMutationResult>> upsertLibraries(
    List<KontaktLibraryCandidate> candidates,
  ) async {
    if (candidates.isEmpty) return const [];
    final catalog = await loadNativeAccessCatalog();
    final aligned = SnpidAligner.alignCandidates(
      candidates,
      catalog: catalog,
      parser: _parser,
    );
    if (aligned.length == 1) {
      return [await upsertLibrary(aligned.single)];
    }
    // One library whose files cannot be written (read-only NICNT, locked
    // file, restricted folder) must not block every other library of the
    // batch. A failed candidate is skipped entirely — it is never registered
    // with identity values its NICNT does not carry — and reported after the
    // rest has been added.
    final failures = <String>[];
    final results = <KontaktMutationResult>[];
    if (_portableMode) {
      for (final candidate in aligned) {
        try {
          results.add(await upsertLibrary(candidate));
        } on Exception catch (error) {
          failures.add(_describeBatchFailure(candidate, error));
        }
      }
    } else {
      await _ensureKontaktClosed();
      final prepared = <KontaktLibraryCandidate>[];
      for (final candidate in aligned) {
        try {
          await NicntContainer.materializeCandidateOnDisk(candidate);
          prepared.add(candidate);
        } on Exception catch (error) {
          failures.add(_describeBatchFailure(candidate, error));
        }
      }
      if (prepared.isNotEmpty) {
        results.addAll(
          await _executeMutations(
            prepared.map((candidate) => candidate.toUpsertRequest()).toList(),
          ),
        );
      }
    }
    if (failures.isNotEmpty) {
      throw LibraryBatchPartialFailure(
        added: results.length,
        failures: List<String>.unmodifiable(failures),
      );
    }
    return results;
  }

  static String _describeBatchFailure(
    KontaktLibraryCandidate candidate,
    Object error,
  ) {
    final detail = switch (error) {
      FormatException(:final message) => message,
      FileSystemException(:final message, :final path, :final osError) =>
        '$message ($path${osError == null ? '' : ', ${osError.message.trim()}'})',
      _ => error.toString(),
    };
    return '${candidate.metadata.name}: $detail';
  }

  File get _elevatorFile => File(
    '${File(Platform.resolvedExecutable).parent.path}'
    '${Platform.pathSeparator}KontaktLibraryElevator.exe',
  );

  Future<KontaktMutationResult> _executeMutation(
    Map<String, Object> request,
  ) async {
    final response = await _executeNativeMutationRequest(
      temporaryDirectoryPrefix: 'klm-mutation-',
      request: request,
    );
    return KontaktMutationResult.fromMap(response);
  }

  Future<List<KontaktMutationResult>> _executeMutations(
    List<Map<String, Object>> operations,
  ) async {
    final response = await _executeNativeMutationRequest(
      temporaryDirectoryPrefix: 'klm-mutation-batch-',
      request: KontaktMutationRequest.batch(operations).payload,
    );
    return KontaktMutationResult.listFromMap(response);
  }

  Future<Map<String, dynamic>> _executeNativeMutationRequest({
    required String temporaryDirectoryPrefix,
    required Map<String, Object> request,
  }) async {
    final elevator = _elevatorFile;
    if (!await elevator.exists()) {
      throw PlatformException(
        code: 'native_elevator_unavailable',
        message:
            'The native Windows library helper is missing. Reinstall or update Kontakt Library Manager.',
      );
    }

    final temporaryDirectory = await Directory.systemTemp.createTemp(
      temporaryDirectoryPrefix,
    );
    final nativeRequestFile = File(
      '${temporaryDirectory.path}${Platform.pathSeparator}request.bin',
    );
    final responseFile = File(
      '${temporaryDirectory.path}${Platform.pathSeparator}response.json',
    );
    try {
      late final List<int> nativeRequestBytes;
      try {
        nativeRequestBytes = WindowsNativeMutationCodec.encode(request);
      } on FormatException catch (error) {
        throw PlatformException(
          code: 'mutation_request_invalid',
          message: error.message,
        );
      }
      await nativeRequestFile.writeAsBytes(nativeRequestBytes, flush: true);
      final nativeDigest = sha256.convert(nativeRequestBytes).toString();
      late final ProcessResult process;
      try {
        process = await Process.run(elevator.path, [
          '--native-mutation',
          nativeRequestFile.path,
          nativeDigest,
          responseFile.path,
        ]);
      } on ProcessException catch (error) {
        throw PlatformException(
          code: 'native_elevator_launch_failed',
          message: error.message,
          details: error.toString(),
        );
      }

      Map<String, dynamic>? response;
      if (await responseFile.exists()) {
        final value = jsonDecode(await responseFile.readAsString());
        if (value is Map<String, dynamic>) response = value;
      }
      final errorMessage = response?['errorMessage'] as String?;
      if (process.exitCode != 0 || errorMessage != null) {
        throw PlatformException(
          code: response?['errorCode'] as String? ?? 'authorization_cancelled',
          message:
              errorMessage ??
              'The Windows helper operation was cancelled or failed.',
        );
      }
      if (response == null) {
        throw PlatformException(
          code: 'empty_helper_response',
          message: 'The Windows helper returned no response.',
        );
      }
      return response;
    } finally {
      await temporaryDirectory.delete(recursive: true);
    }
  }

  String _baseName(String path) => path.replaceAll('\\', '/').split('/').last;

  bool _isSafeFileComponent(String value) =>
      _isSafeRegistryComponent(value) &&
      !RegExp(r'[<>:"|?*]').hasMatch(value) &&
      !value.runes.any((rune) => rune < 0x20 || rune == 0x7f);

  bool _isSafeRegistryDeleteSubkey(String value) {
    final trimmed = value.trim();
    return value.isNotEmpty &&
        value.length <= 255 &&
        trimmed.isNotEmpty &&
        trimmed != '.' &&
        trimmed != '..' &&
        !KontaktLibrary.isKontaktEngineIdentity(trimmed) &&
        !value.contains('/') &&
        !value.contains('\\') &&
        !value.contains('\u0000') &&
        !value.contains('\n') &&
        !value.contains('\r') &&
        !value.runes.any((rune) => rune < 0x20 || rune == 0x7f);
  }

  bool _isSafeRegistryComponent(String value) =>
      value.isNotEmpty &&
      value.length <= 255 &&
      value != '.' &&
      value != '..' &&
      !value.endsWith('.') &&
      !value.endsWith(' ') &&
      !value.contains('/') &&
      !value.contains('\\') &&
      !value.contains('\u0000') &&
      !value.contains('\n') &&
      !value.contains('\r') &&
      !value.runes.any((rune) => rune < 0x20 || rune == 0x7f);
}

class _RegistryReadResult {
  const _RegistryReadResult({
    this.records = const <Map<String, Object?>>[],
    this.diagnostics = const <InventoryDiagnostic>[],
    this.source = 'unknown',
    this.elapsed = Duration.zero,
  });

  final List<Map<String, Object?>> records;
  final List<InventoryDiagnostic> diagnostics;
  final String source;
  final Duration elapsed;
}
