import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

class AppLocalizations {
  const AppLocalizations(this.locale);

  final Locale locale;

  static const supportedLocales = <Locale>[
    Locale('en'),
    Locale('es'),
    Locale('pt', 'BR'),
    Locale('zh'),
    Locale('ru'),
  ];

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  String get _language => locale.languageCode;

  String tr(String key) {
    return _values[_language]?[key] ?? _values['en']![key] ?? key;
  }

  String format(String key, Map<String, Object> values) {
    var result = tr(key);
    for (final entry in values.entries) {
      result = result.replaceAll('{${entry.key}}', '${entry.value}');
    }
    return result;
  }

  /// Known raw error texts produced by the scanner and platform layer,
  /// mapped to translation keys so dialogs never show untranslated text.
  static const _errorMessageKeys = <String, String>{
    'None of the selected folders contain Kontakt library metadata.':
        'err_no_metadata_in_selection',
    'The selected folder does not exist.': 'err_folder_missing',
    'Select a library folder rather than a drive root.': 'err_drive_root',
    'The selected folder does not contain a .nicnt or *_info.nkx file.':
        'err_no_nicnt',
    'The selected folder does not contain Kontakt library metadata.':
        'err_no_metadata',
    'The selected folder does not contain valid Kontakt library metadata.':
        'err_invalid_metadata',
    'The selection contains duplicate RegKey or SNPID values.':
        'err_duplicate_identity',
    'The native Windows shell component is unavailable. Reinstall or update Kontakt Library Manager.':
        'err_native_shell',
    'The native Windows registry component is unavailable. Reinstall or update Kontakt Library Manager.':
        'err_native_registry',
    'The native Windows library helper is missing. Reinstall or update Kontakt Library Manager.':
        'err_native_elevator',
    'The classic Kontakt order is too large.': 'err_order_too_large',
    'El respaldo de Settings.cfg está incompleto.': 'err_backup_incomplete',
    'No se pudo convertir la ruta a un formato relativo.': 'err_relative_path',
    'La librería debe estar en la misma unidad que Kontakt Portable.':
        'err_same_drive',
    'La ruta de Kontakt Portable no está configurada.':
        'err_portable_unconfigured',
    'The Kontakt library metadata is invalid.': 'err_kontakt_metadata_invalid',
    'The library metadata is invalid.': 'err_library_metadata_invalid',
    'The library name or registry key is invalid.':
        'err_name_or_regkey_invalid',
    'The Kontakt content directory is invalid or does not exist.':
        'err_content_dir_invalid',
    'The ProductHints XML encoding is invalid.':
        'err_producthints_encoding_invalid',
    'A reparse point was rejected in a library metadata path.':
        'err_reparse_rejected',
    'A library metadata file could not be updated.':
        'err_metadata_update_failed',
    'A library metadata backup could not be created.':
        'err_metadata_backup_failed',
    'A Native Instruments registry backup could not be created.':
        'err_ni_registry_backup_failed',
    'The Native Instruments registry could not be updated.':
        'err_ni_registry_update_failed',
    'The Windows library locations could not be resolved.':
        'err_windows_locations_unresolved',
    'The existing installed_products JSON could not be backed up.':
        'err_installed_products_backup_failed',
    'The existing installed_products JSON could not be read.':
        'err_installed_products_read_failed',
    'The existing installed_products JSON is invalid or unsupported.':
        'err_installed_products_invalid',
    'The installed_products JSON target is not a regular file.':
        'err_installed_products_not_file',
    'The mutation contains conflicting file targets.':
        'err_conflicting_file_targets',
    'The mutation contains conflicting registry targets.':
        'err_conflicting_registry_targets',
    'The Windows XML validator could not be initialized.':
        'err_xml_validator_init_failed',
    'The native mutation failed.': 'err_native_mutation_failed',
    'The native mutation request checksum does not match.':
        'err_checksum_mismatch',
    'The native mutation request is invalid.': 'err_native_request_invalid',
    'The native mutation request is missing or too large.':
        'err_native_request_missing',
    'The Windows helper operation was cancelled or failed.':
        'err_helper_cancelled',
    'The Windows helper returned no response.': 'err_helper_no_response',
    'Close Kontakt and any DAW using Kontakt before saving the classic library order.':
        'closeKontaktBeforeOrderSave',
    'Close Kontakt and any DAW using Kontakt before modifying libraries.':
        'closeKontaktBeforeMutating',
  };

  static const _errorMessagePrefixes = <String, String>{
    'No se encontró la librería en ': 'err_library_not_found_in',
    'No se encontró ': 'err_file_not_found',
    'FileSystemException: El Explorador no pudo mostrar la ruta.':
        'err_explorer_failed',
    'Unsafe Kontakt registry key: ': 'err_unsafe_registry_key',
    'The library name or registry key is invalid.':
        'err_name_or_regkey_invalid_at',
    'The library metadata is invalid.': 'err_library_metadata_invalid_at',
    'The Kontakt library metadata is invalid.':
        'err_kontakt_metadata_invalid_at',
    'The Kontakt content directory is invalid or does not exist.':
        'err_content_dir_invalid_at',
  };

  /// Translates known raw error messages; unknown text passes through.
  String localizeError(String message) {
    var text = message;
    const formatPrefix = 'FormatException: ';
    if (text.startsWith(formatPrefix)) {
      text = text.substring(formatPrefix.length);
    }
    final key = _errorMessageKeys[text];
    if (key != null) return tr(key);
    for (final entry in _errorMessagePrefixes.entries) {
      if (text.startsWith(entry.key)) {
        return format(entry.value, {
          'detail': text.substring(entry.key.length).trimLeft(),
        });
      }
    }
    const invalidSuffix = ' inválido.';
    if (text.endsWith(invalidSuffix)) {
      return format('err_invalid_field', {
        'field': text.substring(0, text.length - invalidSuffix.length),
      });
    }
    return text;
  }

  /// Dialog text for cross-folder identity duplicates: which value repeats
  /// and in which folders.
  String duplicateIdentityError({
    required String field,
    required String value,
    required List<String> paths,
  }) {
    return format('err_duplicate_identity_paths', {
      'field': field,
      'value': value,
      'paths': paths.join('\n'),
    });
  }

  String get appTitle => tr('appTitle');
  String get library => tr('library');
  String get diagnostics => tr('diagnostics');
  String get activity => tr('activity');
  String get settings => tr('settings');
  String get refresh => tr('refresh');
  String get addLibrary => tr('addLibrary');
  String get total => tr('total');
  String get healthy => tr('healthy');
  String get needsAttention => tr('needsAttention');
  String get offline => tr('offline');
  String get all => tr('all');
  String get withWarnings => tr('withWarnings');
  String get sort => tr('sort');
  String get name => tr('name');
  String get status => tr('status');
  String get path => tr('path');
  String get retry => tr('retry');
  String inventorySummary(int count) =>
      format('inventorySummary', {'count': count});

  String minimumVersion(String version) =>
      format('issueKontakt6Incompatible', {'version': version});

  String languageName(String tag) => tr('language_$tag');

  String issueMessage(
    String code,
    String fallback, {
    String? version,
    int? visibility,
    String? snpid,
    String? catalogSnpid,
    String? catalogConflictOwner,
  }) {
    if (code == 'kontakt6_incompatible' && version != null) {
      return minimumVersion(version);
    }
    if (code == 'hidden_in_kontakt' && visibility != null) {
      return format('issue_hidden_in_kontakt', {'visibility': visibility});
    }
    if (code == 'catalog_snpid_mismatch' &&
        snpid != null &&
        catalogSnpid != null) {
      return format('issue_catalog_snpid_mismatch', {
        'snpid': snpid,
        'expected': catalogSnpid,
      });
    }
    if (code == 'catalog_snpid_collision' &&
        snpid != null &&
        catalogConflictOwner != null) {
      return format('issue_catalog_snpid_collision', {
        'snpid': snpid,
        'owner': catalogConflictOwner,
      });
    }
    final key = 'issue_$code';
    final translated = tr(key);
    return translated == key ? fallback : translated;
  }

  String diagnosticTitle(String code, String fallback) {
    final key = 'diagnostic_${code}_title';
    final translated = tr(key);
    return translated == key ? fallback : translated;
  }

  String diagnosticMessage(String code, String fallback, {String? detail}) {
    final key = 'diagnostic_${code}_message';
    final translated = tr(key);
    if (translated == key) return fallback;
    return detail == null ? translated : '$translated $detail';
  }

  String operationTitle(String code) => tr('operation_${code}_title');

  String operationDetail(String code, String detail, {int? count}) {
    if (code == 'inventory_updated' && count != null) {
      return inventorySummary(count);
    }
    return detail;
  }

  static const _values = <String, Map<String, String>>{
    'en': {
      'issue_identity_spacing_mismatch':
          'The registered name differs from Native Access only in spacing (for example a double space), so Kontakt reports "Library not found". Remove this registration, restore the original NICNT from <file>.nicnt.klm-backup if it exists, and add the library again.',
      'createRootNicntTitle': 'Create root NICNT',
      'createRootNicntConfirmation':
          'KLM will write a single NICNT into the library\'s root folder from its current registration (name, RegKey, SNPID). The registration, existing files and the Kontakt database are not changed. Instrument subfolders never get a NICNT.',
      'issue_missing_root_nicnt':
          'The library folder has no NICNT of its own. KLM can create the single root NICNT from the registration without changing it.',
      'appTitle': 'Kontakt Library Manager',
      'library': 'Library',
      'diagnostics': 'Diagnostics',
      'activity': 'Activity',
      'settings': 'Settings',
      'inventoryTitle': 'Installed Libraries',
      'refresh': 'Reload',
      'addLibrary': 'Add library',
      'addAction': 'Add',
      'repairAction': 'Repair',
      'removeAction': 'Remove',
      'saveAction': 'Save',
      'addMultipleLibraries': 'Add multiple libraries',
      'confirm': 'Confirm',
      'cancel': 'Cancel',
      'confirmAddTitle': 'Confirm registration',
      'confirmRepairTitle': 'Confirm repair',
      'confirmRelocateTitle': 'Confirm relocation',
      'confirmRemoveTitle': 'Remove library records?',
      'confirmRemoveMultipleTitle': 'Remove {count} library records?',
      'confirmAddMessage':
          'The following {count} libraries will be registered for Kontakt:',
      'skippedFoldersSummary':
          '{count} folders without Kontakt library metadata were skipped.',
      'candidateAmbiguous':
          'The selected folder contains more than one matching library.',
      'confirmRepairMessage':
          'The XML, preference, and installed_products records will be rebuilt.',
      'confirmRelocateMessage':
          'The registered content path will be changed to:',
      'confirmRemoveMessage':
          'The Service Center, preference, and installed_products records will be permanently removed.',
      'contentWillRemain':
          'Instruments, samples, and the library folder will not be deleted.',
      'candidateMismatch':
          'The selected folder belongs to a different library.',
      'alreadyRegistered':
          'This library is already registered. Use Repair instead.',
      'operationComplete': 'Operation completed successfully.',
      'removeSelected': 'Remove selected ({count})',
      'repairSelected': 'Repair selected ({count})',
      'confirmBatchRepairTitle': 'Confirm batch repair',
      'batchRepairSummary':
          '{matched} matched, {unmatched} unmatched, {ambiguous} ambiguous.',
      'matchedRepairs': 'Ready to repair',
      'batchRepairDuplicateWarning':
          'Warning: {count} matched records share the same content path or '
          'SNPID. Repair will not remove this conflict.',
      'repairRemainingTitle':
          'Repair completed, but some libraries still need attention',
      'repairRemainingAdvice':
          'Duplicate paths or SNPIDs cannot be resolved by repair: remove '
          'one of the conflicting records.',
      'unmatchedLibraries': 'No matching folder',
      'ambiguousLibraries': 'Ambiguous matches',
      'selectVisible': 'Select visible',
      'clearSelection': 'Clear selection',
      'helperApprovalTitle': 'Administrator approval required',
      'helperApprovalMessage':
          'The one-time administrator component is unavailable. Reinstall the application and retry the operation.',
      'helperUnsupportedMessage':
          'One-time administrator operations are unavailable on this system.',
      'close': 'Close',
      'inventoryReadError': 'The inventory could not be read',
      'retry': 'Retry',
      'noMatches': 'No matches found',
      'noLibraries': 'No libraries detected',
      'batchPartialFailureMessage':
          'Added: {added}. Not added: {failed} — their files could not be written, so they were not registered. Close Kontakt and any DAW, clear the read-only attribute on the listed NICNT files, and add them again.',
      'noLibrariesPortableMessage':
          'Kontakt Portable mode is on, so KLM reads only the portable installation ({path}). Libraries registered in the regular Kontakt are not shown. Turn the mode off in Settings to see them.',
      'noMatchesMessage': 'Try another search or clear the filters.',
      'noLibrariesMessage':
          'Add a library in KLM or register it in Kontakt, then refresh the inventory.',
      'helperPendingTitle': 'Administrator component unavailable',
      'helperPendingMessage':
          'The inventory remains available in safe read-only mode. Record changes use a bundled one-time component and never require background access.',
      'understood': 'Got it',
      'total': 'Total',
      'healthy': 'No issues found',
      'needsAttention': 'Needs attention',
      'offline': 'Offline',
      'searchHint': 'Search by name, path, or SNPID…',
      'all': 'All',
      'withWarnings': 'With warnings',
      'sort': 'Sort',
      'customOrder': 'Custom order',
      'dragToReorder': 'Drag to move this library',
      'dragToReorderSelected': 'Drag to move selected libraries together',
      'saveChanges': 'Save changes',
      'classicOrderSaved': 'The classic Kontakt order was saved.',
      'classicOrderSaveFailed': 'The order could not be saved',
      'classicOrderNeedsRepair': 'The classic order needs repair',
      'recordsRemovedOrderWarning':
          'The selected records were removed, but the classic order could not be updated. {reason}',
      'closeKontaktBeforeOrderSave':
          'Close Kontakt and any DAW using Kontakt before saving the order.',
      'closeKontaktBeforeMutating':
          'Close Kontakt and any DAW using Kontakt before adding, relocating, or removing libraries.',
      'removeRemainingTitle': 'Some records remain on disk or in Registry',
      'removeRemainingAdvice':
          'KLM still detected the following registration sources after removal:',
      'diagnosticSourcesLabel': 'Sources',
      'name': 'Name',
      'status': 'Status',
      'path': 'Path',
      'unknownContentPath': 'Unknown content path',
      'actions': 'Actions',
      'showInFolder': 'Show in folder',
      'viewDiagnostics': 'View diagnostics',
      'repairRecords': 'Repair records',
      'relocateLibrary': 'Relocate library',
      'removeRecords': 'Remove records',
      'healthHealthy': 'No issue detected',
      'healthIncomplete': 'Incomplete',
      'healthErrors': 'Errors found',
      'diagnosticsEyebrow': 'SYSTEM HEALTH',
      'diagnosticsTitle': 'Diagnostics',
      'diagnosticsSubtitle':
          'Incomplete records, missing paths, and duplicates.',
      'allGood': 'Everything looks good',
      'allGoodMessage': 'No inventory problems were detected.',
      'activityEyebrow': 'LOCAL LOG',
      'activityTitle': 'Activity',
      'activitySubtitle': 'Operations and errors from this session.',
      'noActivity': 'No activity yet',
      'noActivityMessage': 'Operations will appear here.',
      'settingsTitle': 'Settings',
      'languageSection': 'Interface language',
      'languageDescription': 'Changes are applied immediately and saved.',
      'language_en': 'English',
      'language_es': 'Spanish',
      'language_pt_BR': 'Portuguese (Brazil)',
      'language_zh': 'Chinese (Simplified)',
      'language_ru': 'Russian',
      'themeSection': 'Appearance',
      'themeDescription': 'Choose the app theme or follow the system.',
      'theme_system': 'System',
      'theme_light': 'Light',
      'theme_dark': 'Dark',
      'portableSection': 'Kontakt Portable',
      'portableDescription':
          'Use only the libraries registered by the selected portable copy.',
      'portableEnable': 'Use Kontakt Portable libraries',
      'portableChoosePath': 'Select portable folder',
      'portableInvalidPath':
          'The selected folder does not contain UserData/Settings.cfg.',
      'updatesSection': 'Application updates',
      'updatesDescription': 'Updates are checked only while the app is open.',
      'updatesDescriptionWithVersion':
          'Version {version}. Updates are checked only while the app is open.',
      'checkForUpdates': 'Check now',
      'updateAvailable': 'Update available',
      'updateAvailableMessage':
          'Kontakt Library Manager {version} is now available (you have {currentVersion}).',
      'releaseNotes': "What's new",
      'downloadAndInstall': 'Install update',
      'upToDate': "You're up to date!",
      'upToDateMessage':
          'Kontakt Library Manager {version} is currently the newest version available.',
      'updatesUnavailable': 'The update service is unavailable.',
      'feedbackSection': 'Feedback',
      'feedbackDescription':
          'Share a problem, suggestion, or question with the developer.',
      'sendFeedback': 'Send feedback',
      'feedbackDialogTitle': 'Send feedback',
      'feedbackType': 'Type',
      'feedbackTypeBug': 'Problem',
      'feedbackTypeSuggestion': 'Suggestion',
      'feedbackTypeQuestion': 'Question',
      'feedbackMessage': 'Message',
      'feedbackMessageHint': 'Tell us what happened or what you would improve.',
      'feedbackEmailOptional': 'Email (optional)',
      'feedbackIncludeTechnicalInfo': 'Include technical information',
      'feedbackTechnicalInfoDescription':
          'App version, platform, and language only.',
      'feedbackMissingMessage': 'Write a message before sending.',
      'submitFeedback': 'Send',
      'feedbackSent': 'Feedback sent successfully.',
      'feedbackFailed': 'The feedback could not be sent.',
      'inventorySummary': '{count} libraries detected.',
      'operation_inventory_updated_title': 'Inventory refreshed',
      'operation_inventory_error_title': 'Inventory error',
      'operation_folder_opened_title': 'Folder opened',
      'operation_folder_error_title': 'The folder could not be opened',
      'operation_library_added_title': 'Library added',
      'operation_library_repaired_title': 'Library repaired',
      'operation_library_relocated_title': 'Library relocated',
      'operation_library_removed_title': 'Library records removed',
      'operation_mutation_error_title': 'Operation failed',
      'operation_helper_enabled_title': 'Administrator component available',
      'operation_classic_order_saved_title': 'Classic order saved',
      'operation_classic_order_error_title': 'Classic order could not be saved',
      'createMissingXmlTitle': 'Create missing library XML',
      'createMissingXmlConfirmation':
          'KLM will create a missing Service Center XML from the single matching NICNT. Existing files, the database, catalog, SNPID and registry will not be modified. Close Kontakt and any DAW first. Continue?',
      'issue_kontakt8_db_state_4':
          'Kontakt 8 reports state 4 for this library. Its content may not be found. The database was not changed.',
      'issue_kontakt8_db_path_mismatch':
          'Kontakt 8 database and registration contain different paths. Check the paths before making changes.',
      'issue_kontakt8_db_no_match':
          'No matching entry was found in the Kontakt 8 database. Playback has not been verified.',
      'issue_nicnt_trailer_anomaly':
          'Non-standard NICNT binary trailer. This alone is not an error: many such libraries load normally. Rebuild the trailer only if Kontakt refuses to load this library (a backup is created automatically).',
      'rebuildNicntTitle': 'Rebuild NICNT trailer',
      'rebuildNicntConfirmation':
          'Use this only if Kontakt refuses to load the library. KLM will back the NICNT up as <file>.nicnt.klm-backup, then zero the non-standard binary trailer between the metadata and the trailing payload. Metadata, SNPID, and authorization fields are not modified. Close Kontakt and any DAW first. Continue?',
      'diagnostic_kontakt8_db_unmatched_all_title':
          'Database comparison inconclusive',
      'diagnostic_kontakt8_db_unmatched_all_message':
          'No registrations could be matched to the Kontakt 8 database. This does not mean that libraries are absent or broken.',
      'diagnostic_kontakt8_db_missing_title': 'Kontakt 8 database not found',
      'diagnostic_kontakt8_db_missing_message':
          'The Kontakt 8 database was not found; its state could not be checked.',
      'diagnostic_kontakt8_db_unavailable_title':
          'Kontakt 8 database not checked',
      'diagnostic_kontakt8_db_unavailable_message':
          'The Kontakt 8 database could not be read.',
      'issue_missing_service_xml':
          'The individual Service Center XML was not found. The library may still work.',
      'issue_missing_product_hints':
          'No individual library XML was found and no catalog match was established. The library may still work.',
      'issue_missing_legacy_registration':
          'The classic Kontakt registration is missing.',
      'issue_missing_installed_product': 'The Kontakt 7/8 manifest is missing.',
      'issue_hidden_in_kontakt':
          'Kontakt is hiding this library (Visibility={visibility}). Repair its records to show it.',
      'issue_missing_content_path': 'The content path could not be determined.',
      'issue_content_offline':
          'The path does not exist or the drive is disconnected.',
      'issue_content_permission_denied':
          'The system did not allow KLM to verify the content path.',
      'issue_content_unavailable':
          'The content path could not be verified temporarily.',
      'issue_duplicate_snpid': 'Another library uses the same SNPID.',
      'issue_catalog_auth_incomplete':
          'Authorization metadata differs from the catalog. This does not prove the library is broken.',
      'issue_container_snpid_mismatch':
          'The NICNT and registration have different SNPIDs.',
      'issue_catalog_snpid_mismatch':
          'SNPID "{snpid}" conflicts with NativeAccess.xml (expected '
          '"{expected}" — Kontakt hides this library).',
      'issue_catalog_snpid_collision':
          'SNPID "{snpid}" is already reserved in NativeAccess.xml by '
          '"{owner}" — Kontakt may hide this library.',
      'alignSnpid': 'Fix SNPID (NativeAccess.xml)',
      'alignAllSnpids': 'Fix SNPID conflicts ({count})',
      'confirmAlignSnpidTitle': 'Fix SNPID conflicts',
      'confirmAlignSnpidMessage':
          'KLM will align SNPID values with NativeAccess.xml in the library .nicnt, Service Center XML, and system registry.',
      'issue_duplicate_path': 'The path is assigned to more than one library.',
      'issueKontakt6Incompatible':
          'The metadata requires Kontakt {version} or later.',
      'diagnostic_service_center_missing_title': 'Service Center not found',
      'diagnostic_service_center_missing_message':
          'The shared Service Center folder does not exist.',
      'diagnostic_installed_products_missing_title': 'Modern catalog not found',
      'diagnostic_installed_products_missing_message':
          'installed_products for Kontakt 7/8 does not exist.',
      'diagnostic_invalid_json_title': 'Unreadable JSON',
      'diagnostic_invalid_json_message': 'A manifest could not be read.',
      'diagnostic_windows_service_center_permission_denied_title':
          'Service Center access denied',
      'diagnostic_windows_service_center_permission_denied_message':
          'Windows did not allow KLM to read the Service Center folder.',
      'diagnostic_windows_service_center_unavailable_title':
          'Service Center unavailable',
      'diagnostic_windows_service_center_unavailable_message':
          'Windows could not enumerate the Service Center folder.',
      'diagnostic_windows_service_center_file_permission_denied_title':
          'Service Center file access denied',
      'diagnostic_windows_service_center_file_permission_denied_message':
          'Windows did not allow KLM to read a Service Center file.',
      'diagnostic_windows_service_center_file_unavailable_title':
          'Service Center file unavailable',
      'diagnostic_windows_service_center_file_unavailable_message':
          'Windows could not read a Service Center file.',
      'diagnostic_windows_installed_products_permission_denied_title':
          'installed_products access denied',
      'diagnostic_windows_installed_products_permission_denied_message':
          'Windows did not allow KLM to read the installed_products folder.',
      'diagnostic_windows_installed_products_unavailable_title':
          'installed_products unavailable',
      'diagnostic_windows_installed_products_unavailable_message':
          'Windows could not enumerate the installed_products folder.',
      'diagnostic_windows_installed_products_file_permission_denied_title':
          'installed_products file access denied',
      'diagnostic_windows_installed_products_file_permission_denied_message':
          'Windows did not allow KLM to read an installed_products file.',
      'diagnostic_windows_installed_products_file_unavailable_title':
          'installed_products file unavailable',
      'diagnostic_windows_installed_products_file_unavailable_message':
          'Windows could not read an installed_products file.',
      'diagnostic_windows_registry_access_denied_title':
          'Windows Registry access denied',
      'diagnostic_windows_registry_access_denied_message':
          'Windows did not allow KLM to read the Native Instruments Registry.',
      'diagnostic_windows_registry_pending_title':
          'Windows Registry validation pending',
      'diagnostic_windows_registry_pending_message':
          'The inventory reads XML and JSON. Registry views will be enabled after validation on a Windows machine with Kontakt.',
      'diagnostic_unsupported_platform_title': 'Unsupported platform',
      'diagnostic_unsupported_platform_message':
          'Inventory is only available on macOS and Windows.',
      'err_no_metadata_in_selection':
          'None of the selected folders contain Kontakt library metadata.',
      'err_folder_missing': 'The selected folder does not exist.',
      'err_drive_root': 'Select a library folder rather than a drive root.',
      'err_no_nicnt':
          'The selected folder does not contain a .nicnt or *_info.nkx file.',
      'err_no_metadata':
          'The selected folder does not contain Kontakt library metadata.',
      'err_invalid_metadata':
          'The selected folder does not contain valid Kontakt library metadata.',
      'err_duplicate_identity':
          'The selection contains duplicate RegKey or SNPID values.',
      'err_duplicate_identity_paths':
          'Duplicate {field} value "{value}" was found in different folders:\n{paths}',
      'err_kontakt_metadata_invalid':
          'The Kontakt library metadata is invalid.',
      'err_library_metadata_invalid': 'The library metadata is invalid.',
      'err_name_or_regkey_invalid':
          'The library name or registry key is invalid.',
      'err_content_dir_invalid':
          'The Kontakt content directory is invalid or does not exist.',
      'err_producthints_encoding_invalid':
          'The ProductHints XML encoding is invalid.',
      'err_reparse_rejected':
          'A reparse point was rejected in a library metadata path.',
      'err_metadata_update_failed':
          'A library metadata file could not be updated.',
      'err_metadata_backup_failed':
          'A library metadata backup could not be created.',
      'err_ni_registry_backup_failed':
          'A Native Instruments registry backup could not be created.',
      'err_ni_registry_update_failed':
          'The Native Instruments registry could not be updated.',
      'err_windows_locations_unresolved':
          'The Windows library locations could not be resolved.',
      'err_installed_products_backup_failed':
          'The existing installed_products JSON could not be backed up.',
      'err_installed_products_read_failed':
          'The existing installed_products JSON could not be read.',
      'err_installed_products_invalid':
          'The existing installed_products JSON is invalid or unsupported.',
      'err_installed_products_not_file':
          'The installed_products JSON target is not a regular file.',
      'err_conflicting_file_targets':
          'The mutation contains conflicting file targets.',
      'err_conflicting_registry_targets':
          'The mutation contains conflicting registry targets.',
      'err_xml_validator_init_failed':
          'The Windows XML validator could not be initialized.',
      'err_native_mutation_failed': 'The native mutation failed.',
      'err_checksum_mismatch':
          'The native mutation request checksum does not match.',
      'err_native_request_invalid': 'The native mutation request is invalid.',
      'err_native_request_missing':
          'The native mutation request is missing or too large.',
      'err_helper_cancelled':
          'The Windows helper operation was cancelled or failed.',
      'err_helper_no_response': 'The Windows helper returned no response.',
      'err_unsafe_registry_key': 'Unsafe Kontakt registry key: {detail}',
      'err_name_or_regkey_invalid_at':
          'The library name or registry key is invalid. {detail}',
      'err_library_metadata_invalid_at':
          'The library metadata is invalid. {detail}',
      'err_kontakt_metadata_invalid_at':
          'The Kontakt library metadata is invalid. {detail}',
      'err_content_dir_invalid_at':
          'The Kontakt content directory is invalid or does not exist. '
          '{detail}',
      'err_native_shell':
          'The native Windows shell component is unavailable. Reinstall or update Kontakt Library Manager.',
      'err_native_registry':
          'The native Windows registry component is unavailable. Reinstall or update Kontakt Library Manager.',
      'err_native_elevator':
          'The native Windows library helper is missing. Reinstall or update Kontakt Library Manager.',
      'err_order_too_large': 'The classic Kontakt order is too large.',
      'err_backup_incomplete': 'The Settings.cfg backup is incomplete.',
      'err_relative_path':
          'The path could not be converted to a relative format.',
      'err_same_drive':
          'The library must be on the same drive as Kontakt Portable.',
      'err_portable_unconfigured':
          'The Kontakt Portable path is not configured.',
      'err_library_not_found_in': 'Library not found in {detail}',
      'err_file_not_found': 'Not found: {detail}',
      'err_explorer_failed': 'File Explorer could not open the path.{detail}',
      'err_invalid_field': 'Invalid value: {field}',
    },
    'es': {
      'issue_identity_spacing_mismatch':
          'El nombre registrado solo difiere de Native Access en los espacios (por ejemplo, un espacio doble), por eso Kontakt indica "Library not found". Elimina este registro, restaura el NICNT original desde <archivo>.nicnt.klm-backup si existe y vuelve a añadir la biblioteca.',
      'createRootNicntTitle': 'Crear NICNT raíz',
      'createRootNicntConfirmation':
          'KLM escribirá un único NICNT en la carpeta raíz de la biblioteca a partir de su registro actual (nombre, RegKey, SNPID). El registro, los archivos existentes y la base de datos de Kontakt no se modifican. Las subcarpetas de instrumentos nunca reciben un NICNT.',
      'issue_missing_root_nicnt':
          'La carpeta de la biblioteca no tiene su propio NICNT. KLM puede crear el NICNT raíz a partir del registro sin modificarlo.',
      'appTitle': 'Kontakt Library Manager',
      'library': 'Biblioteca',
      'diagnostics': 'Diagnóstico',
      'activity': 'Actividad',
      'settings': 'Ajustes',
      'inventoryTitle': 'Bibliotecas instaladas',
      'refresh': 'Recargar',
      'addLibrary': 'Agregar librería',
      'addAction': 'Agregar',
      'repairAction': 'Reparar',
      'removeAction': 'Eliminar',
      'saveAction': 'Guardar',
      'addMultipleLibraries': 'Agregar múltiples librerías',
      'confirm': 'Confirmar',
      'cancel': 'Cancelar',
      'confirmAddTitle': 'Confirmar registro',
      'confirmRepairTitle': 'Confirmar reparación',
      'confirmRelocateTitle': 'Confirmar reubicación',
      'confirmRemoveTitle': '¿Eliminar los registros de la librería?',
      'confirmRemoveMultipleTitle':
          '¿Eliminar {count} registros de la librería?',
      'confirmAddMessage':
          'Las siguientes librerías se registrarán para Kontakt:',
      'skippedFoldersSummary':
          'Se omitieron {count} carpetas sin metadata de librería Kontakt.',
      'candidateAmbiguous':
          'La carpeta seleccionada contiene más de una librería coincidente.',
      'confirmRepairMessage':
          'Se reconstruirán los registros XML, de preferencias e installed_products.',
      'confirmRelocateMessage':
          'La ruta de contenido registrada se cambiará a:',
      'confirmRemoveMessage':
          'Los registros de Service Center, preferencias e installed_products se eliminarán permanentemente.',
      'contentWillRemain':
          'Los instrumentos, samples y la carpeta de la librería no se eliminarán.',
      'candidateMismatch': 'La carpeta seleccionada pertenece a otra librería.',
      'alreadyRegistered':
          'Esta librería ya está registrada. Utiliza Reparar en su lugar.',
      'operationComplete': 'Operación completada correctamente.',
      'removeSelected': 'Eliminar seleccionadas ({count})',
      'repairSelected': 'Reparar seleccionadas ({count})',
      'confirmBatchRepairTitle': 'Confirmar reparación por lotes',
      'batchRepairSummary':
          '{matched} coincidentes, {unmatched} sin coincidencia, {ambiguous} ambiguas.',
      'matchedRepairs': 'Listas para reparar',
      'unmatchedLibraries': 'Sin carpeta coincidente',
      'ambiguousLibraries': 'Coincidencias ambiguas',
      'selectVisible': 'Seleccionar visibles',
      'clearSelection': 'Limpiar selección',
      'helperApprovalTitle': 'Se requiere aprobación administrativa',
      'helperApprovalMessage':
          'El componente de autorización administrativa puntual no está disponible. Reinstala la aplicación y vuelve a intentar la operación.',
      'helperUnsupportedMessage':
          'Las operaciones administrativas puntuales no están disponibles en este sistema.',
      'close': 'Cerrar',
      'inventoryReadError': 'No se pudo leer el inventario',
      'retry': 'Reintentar',
      'noMatches': 'No hay coincidencias',
      'noLibraries': 'No se detectaron librerías',
      'batchPartialFailureMessage':
          'Añadidas: {added}. No añadidas: {failed}: no se pudieron escribir sus archivos, por lo que no se registraron. Cierre Kontakt y el DAW, quite el atributo de solo lectura de los NICNT indicados y vuelva a añadirlas.',
      'noLibrariesPortableMessage':
          'El modo Kontakt Portable está activado: KLM solo lee la instalación portátil ({path}). Las librerías registradas en el Kontakt normal no se muestran. Desactive el modo en Ajustes para verlas.',
      'noMatchesMessage': 'Prueba con otra búsqueda o elimina los filtros.',
      'noLibrariesMessage':
          'Añade una librería en KLM o regístrala en Kontakt y actualiza el inventario.',
      'helperPendingTitle': 'Componente administrativo no disponible',
      'helperPendingMessage':
          'El inventario sigue disponible en modo seguro de lectura. Los cambios de registros utilizan un componente puntual incluido y nunca requieren acceso en segundo plano.',
      'understood': 'Entendido',
      'total': 'Total',
      'healthy': 'Sin incidencias',
      'needsAttention': 'Requieren atención',
      'offline': 'Fuera de línea',
      'searchHint': 'Buscar por nombre, ruta o SNPID…',
      'all': 'Todas',
      'withWarnings': 'Con alertas',
      'sort': 'Ordenar',
      'customOrder': 'Orden personalizado',
      'dragToReorder': 'Arrastra para mover esta librería',
      'dragToReorderSelected':
          'Arrastra para mover juntas las librerías seleccionadas',
      'saveChanges': 'Guardar cambios',
      'classicOrderSaved': 'Se guardó el orden clásico de Kontakt.',
      'classicOrderSaveFailed': 'No se pudo guardar el orden',
      'classicOrderNeedsRepair': 'El orden clásico necesita reparación',
      'recordsRemovedOrderWarning':
          'Los registros seleccionados fueron eliminados, pero no se pudo actualizar el orden clásico. {reason}',
      'closeKontaktBeforeOrderSave':
          'Cierra Kontakt y cualquier DAW que esté usando Kontakt antes de guardar el orden.',
      'closeKontaktBeforeMutating':
          'Cierra Kontakt y cualquier DAW que esté usando Kontakt antes de añadir, reubicar o eliminar librerías.',
      'removeRemainingTitle':
          'Algunos registros permanecen en disco o en el Registro',
      'removeRemainingAdvice':
          'KLM aún detectó las siguientes fuentes de registro tras la eliminación:',
      'diagnosticSourcesLabel': 'Fuentes',
      'name': 'Nombre',
      'status': 'Estado',
      'path': 'Ruta',
      'unknownContentPath': 'Ruta de contenido desconocida',
      'actions': 'Acciones',
      'showInFolder': 'Mostrar en carpeta',
      'viewDiagnostics': 'Ver diagnóstico',
      'repairRecords': 'Reparar registros',
      'relocateLibrary': 'Reubicar librería',
      'removeRecords': 'Eliminar registros',
      'healthHealthy': 'Sin incidencias detectadas',
      'healthIncomplete': 'Incompleta',
      'healthErrors': 'Con errores',
      'diagnosticsEyebrow': 'SALUD DEL SISTEMA',
      'diagnosticsTitle': 'Diagnóstico',
      'diagnosticsSubtitle':
          'Registros incompletos, rutas perdidas y duplicados.',
      'allGood': 'Todo se ve bien',
      'allGoodMessage': 'No se detectaron problemas en el inventario.',
      'activityEyebrow': 'REGISTRO LOCAL',
      'activityTitle': 'Actividad',
      'activitySubtitle': 'Operaciones y errores de esta sesión.',
      'noActivity': 'Sin actividad',
      'noActivityMessage': 'Las operaciones aparecerán aquí.',
      'settingsTitle': 'Ajustes',
      'languageSection': 'Idioma de la interfaz',
      'languageDescription': 'Los cambios se aplican al instante y se guardan.',
      'language_en': 'Inglés',
      'language_es': 'Español',
      'language_pt_BR': 'Portugués (Brasil)',
      'language_zh': 'Chino (simplificado)',
      'language_ru': 'Ruso',
      'themeSection': 'Apariencia',
      'themeDescription':
          'Elige el tema de la aplicación o usa el del sistema.',
      'theme_system': 'Sistema',
      'theme_light': 'Claro',
      'theme_dark': 'Oscuro',
      'portableSection': 'Kontakt Portable',
      'portableDescription':
          'Muestra únicamente las librerías registradas por la copia portable seleccionada.',
      'portableEnable': 'Usar las librerías de Kontakt Portable',
      'portableChoosePath': 'Seleccionar carpeta portable',
      'portableInvalidPath':
          'La carpeta seleccionada no contiene UserData/Settings.cfg.',
      'updatesSection': 'Actualizaciones de la aplicación',
      'updatesDescription':
          'Las actualizaciones solo se comprueban mientras la aplicación está abierta.',
      'updatesDescriptionWithVersion':
          'Versión {version}. Las actualizaciones solo se comprueban mientras la aplicación está abierta.',
      'checkForUpdates': 'Comprobar ahora',
      'updateAvailable': 'Actualización disponible',
      'updateAvailableMessage':
          'Kontakt Library Manager {version} ya está disponible (tienes la versión {currentVersion}).',
      'releaseNotes': 'Cambios de esta versión',
      'downloadAndInstall': 'Instalar actualización',
      'upToDate': '¡Estás al día!',
      'upToDateMessage':
          'Kontakt Library Manager {version} es actualmente la versión más reciente disponible.',
      'updatesUnavailable':
          'El servicio de actualizaciones no está disponible.',
      'feedbackSection': 'Comentarios',
      'feedbackDescription':
          'Comparte un problema, sugerencia o pregunta con el desarrollador.',
      'sendFeedback': 'Enviar comentarios',
      'feedbackDialogTitle': 'Enviar comentarios',
      'feedbackType': 'Tipo',
      'feedbackTypeBug': 'Problema',
      'feedbackTypeSuggestion': 'Sugerencia',
      'feedbackTypeQuestion': 'Pregunta',
      'feedbackMessage': 'Mensaje',
      'feedbackMessageHint': 'Cuéntanos qué ocurrió o qué mejorarías.',
      'feedbackEmailOptional': 'Correo electrónico (opcional)',
      'feedbackIncludeTechnicalInfo': 'Incluir información técnica',
      'feedbackTechnicalInfoDescription':
          'Solo la versión de la app, plataforma e idioma.',
      'feedbackMissingMessage': 'Escribe un mensaje antes de enviar.',
      'submitFeedback': 'Enviar',
      'feedbackSent': 'Los comentarios se enviaron correctamente.',
      'feedbackFailed': 'No se pudieron enviar los comentarios.',
      'inventorySummary': '{count} librerías detectadas.',
      'operation_inventory_updated_title': 'Inventario actualizado',
      'operation_inventory_error_title': 'Error de inventario',
      'operation_folder_opened_title': 'Carpeta abierta',
      'operation_folder_error_title': 'No se pudo abrir la carpeta',
      'operation_library_added_title': 'Librería agregada',
      'operation_library_repaired_title': 'Librería reparada',
      'operation_library_relocated_title': 'Librería reubicada',
      'operation_library_removed_title': 'Registros de librería eliminados',
      'operation_mutation_error_title': 'La operación falló',
      'operation_helper_enabled_title': 'Componente administrativo disponible',
      'operation_classic_order_saved_title': 'Orden clásico guardado',
      'operation_classic_order_error_title':
          'No se pudo guardar el orden clásico',
      'createMissingXmlTitle': 'Crear XML de biblioteca faltante',
      'createMissingXmlConfirmation':
          'KLM creará el XML faltante a partir del único NICNT coincidente. No modificará archivos existentes, base de datos, catálogo, SNPID ni registro. Cierre Kontakt y su DAW. ¿Continuar?',
      'issue_kontakt8_db_state_4':
          'Kontakt 8 indica el estado 4; puede que no encuentre el contenido. La base de datos no se modificó.',
      'issue_kontakt8_db_path_mismatch':
          'Las rutas de la base de Kontakt 8 y el registro son distintas. Compruébelas antes de cambiar nada.',
      'issue_kontakt8_db_no_match':
          'No se encontró una entrada coincidente en la base de Kontakt 8. La reproducción no se ha verificado.',
      'issue_nicnt_trailer_anomaly':
          'Final binario del NICNT no estándar. Por sí solo no es un error: muchas bibliotecas así cargan con normalidad. Reconstrúyalo solo si Kontakt no carga esta biblioteca (se crea una copia de seguridad automática).',
      'rebuildNicntTitle': 'Reconstruir el final del NICNT',
      'rebuildNicntConfirmation':
          'Úselo solo si Kontakt no carga la biblioteca. KLM guardará una copia del NICNT como <archivo>.nicnt.klm-backup y pondrá a cero el final binario no estándar entre los metadatos y el último recurso. Los metadatos, el SNPID y la autorización no se modifican. Cierre Kontakt y el DAW antes de continuar. ¿Continuar?',
      'diagnostic_kontakt8_db_unmatched_all_title':
          'Comparación de base de datos no concluyente',
      'diagnostic_kontakt8_db_unmatched_all_message':
          'No se pudieron relacionar los registros con la base de Kontakt 8. Esto no significa que las bibliotecas falten o estén dañadas.',
      'diagnostic_kontakt8_db_missing_title':
          'No se encontró la base de Kontakt 8',
      'diagnostic_kontakt8_db_missing_message':
          'No se pudo comprobar el estado porque falta la base de Kontakt 8.',
      'diagnostic_kontakt8_db_unavailable_title':
          'Base de Kontakt 8 no comprobada',
      'diagnostic_kontakt8_db_unavailable_message':
          'No se pudo leer la base de Kontakt 8.',
      'issue_missing_service_xml':
          'No se encontró el XML individual de Service Center. La biblioteca aún puede funcionar.',
      'issue_missing_product_hints':
          'No se encontró el XML individual ni se identificó una coincidencia en el catálogo. La biblioteca puede funcionar.',
      'issue_missing_legacy_registration':
          'Falta el registro clásico de Kontakt.',
      'issue_missing_installed_product': 'Falta el manifiesto de Kontakt 7/8.',
      'issue_hidden_in_kontakt':
          'Kontakt está ocultando esta librería (Visibility={visibility}). Repara sus registros para mostrarla.',
      'issue_missing_content_path':
          'No se pudo determinar la ruta del contenido.',
      'issue_content_offline':
          'La ruta no existe o el disco está desconectado.',
      'issue_content_permission_denied':
          'El sistema no permitió que KLM verificara la ruta del contenido.',
      'issue_content_unavailable':
          'La ruta del contenido no pudo verificarse temporalmente.',
      'issue_duplicate_snpid': 'Otra librería utiliza el mismo SNPID.',
      'issue_catalog_auth_incomplete':
          'Los datos de autorización difieren del catálogo. Esto no demuestra que la biblioteca falle.',
      'issue_container_snpid_mismatch':
          'El SNPID de NICNT no coincide con el registro.',
      'issue_catalog_snpid_mismatch':
          'El SNPID "{snpid}" entra en conflicto con NativeAccess.xml (se '
          'esperaba "{expected}" — Kontakt oculta esta librería).',
      'issue_catalog_snpid_collision':
          'El SNPID "{snpid}" ya está reservado en NativeAccess.xml por '
          '"{owner}" — Kontakt puede ocultar esta librería.',
      'alignSnpid': 'Corregir SNPID (NativeAccess.xml)',
      'alignAllSnpids': 'Corregir conflictos de SNPID ({count})',
      'confirmAlignSnpidTitle': 'Corregir conflictos de SNPID',
      'confirmAlignSnpidMessage':
          'KLM alineará el SNPID con NativeAccess.xml en el archivo .nicnt, Service Center y el registro del sistema.',
      'issue_duplicate_path': 'La ruta está asignada a más de una librería.',
      'issueKontakt6Incompatible':
          'La metadata requiere Kontakt {version} o posterior.',
      'diagnostic_service_center_missing_title': 'Service Center no encontrado',
      'diagnostic_service_center_missing_message':
          'No existe la carpeta compartida de Service Center.',
      'diagnostic_installed_products_missing_title':
          'Catálogo moderno no encontrado',
      'diagnostic_installed_products_missing_message':
          'No existe installed_products para Kontakt 7/8.',
      'diagnostic_invalid_json_title': 'JSON ilegible',
      'diagnostic_invalid_json_message':
          'No se pudo leer uno de los manifiestos.',
      'diagnostic_windows_service_center_permission_denied_title':
          'Acceso denegado a Service Center',
      'diagnostic_windows_service_center_permission_denied_message':
          'Windows no permitió que KLM leyera la carpeta de Service Center.',
      'diagnostic_windows_service_center_unavailable_title':
          'Service Center no disponible',
      'diagnostic_windows_service_center_unavailable_message':
          'Windows no pudo enumerar la carpeta de Service Center.',
      'diagnostic_windows_service_center_file_permission_denied_title':
          'Acceso denegado a un archivo de Service Center',
      'diagnostic_windows_service_center_file_permission_denied_message':
          'Windows no permitió que KLM leyera un archivo de Service Center.',
      'diagnostic_windows_service_center_file_unavailable_title':
          'Archivo de Service Center no disponible',
      'diagnostic_windows_service_center_file_unavailable_message':
          'Windows no pudo leer un archivo de Service Center.',
      'diagnostic_windows_installed_products_permission_denied_title':
          'Acceso denegado a installed_products',
      'diagnostic_windows_installed_products_permission_denied_message':
          'Windows no permitió que KLM leyera la carpeta installed_products.',
      'diagnostic_windows_installed_products_unavailable_title':
          'installed_products no disponible',
      'diagnostic_windows_installed_products_unavailable_message':
          'Windows no pudo enumerar la carpeta installed_products.',
      'diagnostic_windows_installed_products_file_permission_denied_title':
          'Acceso denegado a un archivo de installed_products',
      'diagnostic_windows_installed_products_file_permission_denied_message':
          'Windows no permitió que KLM leyera un archivo de installed_products.',
      'diagnostic_windows_installed_products_file_unavailable_title':
          'Archivo de installed_products no disponible',
      'diagnostic_windows_installed_products_file_unavailable_message':
          'Windows no pudo leer un archivo de installed_products.',
      'diagnostic_windows_registry_access_denied_title':
          'Acceso denegado al Registro de Windows',
      'diagnostic_windows_registry_access_denied_message':
          'Windows no permitió que KLM leyera el Registro de Native Instruments.',
      'diagnostic_windows_registry_pending_title':
          'Validación del Registro de Windows pendiente',
      'diagnostic_windows_registry_pending_message':
          'El inventario lee XML y JSON. Las vistas del Registro se habilitarán después de validarlas en Windows con Kontakt.',
      'diagnostic_unsupported_platform_title': 'Plataforma no compatible',
      'diagnostic_unsupported_platform_message':
          'El inventario solo está disponible en macOS y Windows.',
    },
    'pt': {
      'issue_identity_spacing_mismatch':
          'O nome registrado difere do Native Access apenas nos espaços (por exemplo, um espaço duplo), por isso o Kontakt mostra "Library not found". Remova este registro, restaure o NICNT original de <arquivo>.nicnt.klm-backup se existir e adicione a biblioteca novamente.',
      'createRootNicntTitle': 'Criar NICNT raiz',
      'createRootNicntConfirmation':
          'O KLM gravará um único NICNT na pasta raiz da biblioteca a partir do registro atual (nome, RegKey, SNPID). O registro, os arquivos existentes e o banco de dados do Kontakt não são alterados. Subpastas de instrumentos nunca recebem um NICNT.',
      'issue_missing_root_nicnt':
          'A pasta da biblioteca não tem NICNT próprio. O KLM pode criar o NICNT raiz a partir do registro sem alterá-lo.',
      'appTitle': 'Kontakt Library Manager',
      'library': 'Biblioteca',
      'diagnostics': 'Diagnóstico',
      'activity': 'Atividade',
      'settings': 'Configurações',
      'inventoryTitle': 'Bibliotecas instaladas',
      'refresh': 'Recarregar',
      'addLibrary': 'Adicionar biblioteca',
      'addAction': 'Adicionar',
      'repairAction': 'Reparar',
      'removeAction': 'Remover',
      'saveAction': 'Salvar',
      'addMultipleLibraries': 'Adicionar várias bibliotecas',
      'confirm': 'Confirmar',
      'cancel': 'Cancelar',
      'confirmAddTitle': 'Confirmar registro',
      'confirmRepairTitle': 'Confirmar reparo',
      'confirmRelocateTitle': 'Confirmar realocação',
      'confirmRemoveTitle': 'Remover os registros da biblioteca?',
      'confirmRemoveMultipleTitle': 'Remover {count} registros da biblioteca?',
      'confirmAddMessage':
          'As seguintes bibliotecas serão registradas para o Kontakt:',
      'skippedFoldersSummary':
          '{count} pastas sem metadata de biblioteca Kontakt foram ignoradas.',
      'candidateAmbiguous':
          'A pasta selecionada contém mais de uma biblioteca correspondente.',
      'confirmRepairMessage':
          'Os registros XML, de preferências e installed_products serão reconstruídos.',
      'confirmRelocateMessage':
          'O caminho de conteúdo registrado será alterado para:',
      'confirmRemoveMessage':
          'Os registros do Service Center, preferências e installed_products serão removidos permanentemente.',
      'contentWillRemain':
          'Os instrumentos, samples e a pasta da biblioteca não serão excluídos.',
      'candidateMismatch': 'A pasta selecionada pertence a outra biblioteca.',
      'alreadyRegistered': 'Esta biblioteca já está registrada. Use Reparar.',
      'operationComplete': 'Operação concluída com sucesso.',
      'removeSelected': 'Remover selecionadas ({count})',
      'repairSelected': 'Reparar selecionadas ({count})',
      'confirmBatchRepairTitle': 'Confirmar reparo em lote',
      'batchRepairSummary':
          '{matched} correspondentes, {unmatched} sem correspondência, {ambiguous} ambíguas.',
      'matchedRepairs': 'Prontas para reparar',
      'unmatchedLibraries': 'Sem pasta correspondente',
      'ambiguousLibraries': 'Correspondências ambíguas',
      'selectVisible': 'Selecionar visíveis',
      'clearSelection': 'Limpar seleção',
      'helperApprovalTitle': 'Aprovação de administrador necessária',
      'helperApprovalMessage':
          'O componente de autorização administrativa pontual não está disponível. Reinstale o aplicativo e tente novamente.',
      'helperUnsupportedMessage':
          'As operações administrativas pontuais não estão disponíveis neste sistema.',
      'close': 'Fechar',
      'inventoryReadError': 'Não foi possível ler o inventário',
      'retry': 'Tentar novamente',
      'noMatches': 'Nenhum resultado encontrado',
      'noLibraries': 'Nenhuma biblioteca detectada',
      'batchPartialFailureMessage':
          'Adicionadas: {added}. Não adicionadas: {failed}: não foi possível gravar seus arquivos, então não foram registradas. Feche o Kontakt e o DAW, remova o atributo somente leitura dos NICNT indicados e adicione-as novamente.',
      'noLibrariesPortableMessage':
          'O modo Kontakt Portable está ativado: o KLM lê apenas a instalação portátil ({path}). As bibliotecas registradas no Kontakt normal não são mostradas. Desative o modo em Configurações para vê-las.',
      'noMatchesMessage': 'Tente outra busca ou remova os filtros.',
      'noLibrariesMessage':
          'Adicione uma biblioteca no KLM ou registre-a no Kontakt e atualize o inventário.',
      'helperPendingTitle': 'Componente administrativo indisponível',
      'helperPendingMessage':
          'O inventário permanece disponível no modo seguro de somente leitura. As alterações de registros usam um componente pontual incluído e nunca exigem acesso em segundo plano.',
      'understood': 'Entendi',
      'total': 'Total',
      'healthy': 'Sem problemas detectados',
      'needsAttention': 'Precisam de atenção',
      'offline': 'Offline',
      'searchHint': 'Buscar por nome, caminho ou SNPID…',
      'all': 'Todas',
      'withWarnings': 'Com alertas',
      'sort': 'Ordenar',
      'customOrder': 'Ordem personalizada',
      'dragToReorder': 'Arraste para mover esta biblioteca',
      'dragToReorderSelected':
          'Arraste para mover juntas as bibliotecas selecionadas',
      'saveChanges': 'Salvar alterações',
      'classicOrderSaved': 'A ordem clássica do Kontakt foi salva.',
      'classicOrderSaveFailed': 'Não foi possível salvar a ordem',
      'classicOrderNeedsRepair': 'A ordem clássica precisa de reparo',
      'recordsRemovedOrderWarning':
          'Os registros selecionados foram removidos, mas não foi possível atualizar a ordem clássica. {reason}',
      'closeKontaktBeforeOrderSave':
          'Feche o Kontakt e qualquer DAW que esteja usando o Kontakt antes de salvar a ordem.',
      'closeKontaktBeforeMutating':
          'Feche o Kontakt e qualquer DAW que esteja usando o Kontakt antes de adicionar, realocar ou remover bibliotecas.',
      'removeRemainingTitle':
          'Alguns registros permanecem no disco ou no Registro',
      'removeRemainingAdvice':
          'O KLM ainda detectou as seguintes fontes de registro após a remoção:',
      'diagnosticSourcesLabel': 'Fontes',
      'name': 'Nome',
      'status': 'Status',
      'path': 'Caminho',
      'unknownContentPath': 'Caminho do conteúdo desconhecido',
      'actions': 'Ações',
      'showInFolder': 'Mostrar na pasta',
      'viewDiagnostics': 'Ver diagnóstico',
      'repairRecords': 'Reparar registros',
      'relocateLibrary': 'Realocar biblioteca',
      'removeRecords': 'Remover registros',
      'healthHealthy': 'Sem problema detectado',
      'healthIncomplete': 'Incompleta',
      'healthErrors': 'Com erros',
      'diagnosticsEyebrow': 'SAÚDE DO SISTEMA',
      'diagnosticsTitle': 'Diagnóstico',
      'diagnosticsSubtitle':
          'Registros incompletos, caminhos perdidos e duplicados.',
      'allGood': 'Tudo parece correto',
      'allGoodMessage': 'Nenhum problema foi detectado no inventário.',
      'activityEyebrow': 'REGISTRO LOCAL',
      'activityTitle': 'Atividade',
      'activitySubtitle': 'Operações e erros desta sessão.',
      'noActivity': 'Nenhuma atividade',
      'noActivityMessage': 'As operações aparecerão aqui.',
      'settingsTitle': 'Configurações',
      'languageSection': 'Idioma da interface',
      'languageDescription': 'As alterações são imediatas e ficam salvas.',
      'language_en': 'Inglês',
      'language_es': 'Espanhol',
      'language_pt_BR': 'Português (Brasil)',
      'language_zh': 'Chinês (simplificado)',
      'language_ru': 'Russo',
      'themeSection': 'Aparência',
      'themeDescription': 'Escolha o tema do aplicativo ou use o do sistema.',
      'theme_system': 'Sistema',
      'theme_light': 'Claro',
      'theme_dark': 'Escuro',
      'portableSection': 'Kontakt Portable',
      'portableDescription':
          'Mostra somente as bibliotecas registradas pela cópia portátil selecionada.',
      'portableEnable': 'Usar bibliotecas do Kontakt Portable',
      'portableChoosePath': 'Selecionar pasta portátil',
      'portableInvalidPath':
          'A pasta selecionada não contém UserData/Settings.cfg.',
      'updatesSection': 'Atualizações do aplicativo',
      'updatesDescription':
          'As atualizações são verificadas somente enquanto o aplicativo está aberto.',
      'updatesDescriptionWithVersion':
          'Versão {version}. As atualizações são verificadas somente enquanto o aplicativo está aberto.',
      'checkForUpdates': 'Verificar agora',
      'updateAvailable': 'Atualização disponível',
      'updateAvailableMessage':
          'Kontakt Library Manager {version} está disponível (você tem a versão {currentVersion}).',
      'releaseNotes': 'Novidades desta versão',
      'downloadAndInstall': 'Instalar atualização',
      'upToDate': 'Você está atualizado!',
      'upToDateMessage':
          'Kontakt Library Manager {version} é atualmente a versão mais recente disponível.',
      'updatesUnavailable': 'O serviço de atualizações não está disponível.',
      'feedbackSection': 'Feedback',
      'feedbackDescription':
          'Compartilhe um problema, sugestão ou pergunta com o desenvolvedor.',
      'sendFeedback': 'Enviar feedback',
      'feedbackDialogTitle': 'Enviar feedback',
      'feedbackType': 'Tipo',
      'feedbackTypeBug': 'Problema',
      'feedbackTypeSuggestion': 'Sugestão',
      'feedbackTypeQuestion': 'Pergunta',
      'feedbackMessage': 'Mensagem',
      'feedbackMessageHint': 'Conte o que aconteceu ou o que você melhoraria.',
      'feedbackEmailOptional': 'E-mail (opcional)',
      'feedbackIncludeTechnicalInfo': 'Incluir informações técnicas',
      'feedbackTechnicalInfoDescription':
          'Somente a versão do app, plataforma e idioma.',
      'feedbackMissingMessage': 'Escreva uma mensagem antes de enviar.',
      'submitFeedback': 'Enviar',
      'feedbackSent': 'Feedback enviado com sucesso.',
      'feedbackFailed': 'Não foi possível enviar o feedback.',
      'inventorySummary': '{count} bibliotecas detectadas.',
      'operation_inventory_updated_title': 'Inventário atualizado',
      'operation_inventory_error_title': 'Erro no inventário',
      'operation_folder_opened_title': 'Pasta aberta',
      'operation_folder_error_title': 'Não foi possível abrir a pasta',
      'operation_library_added_title': 'Biblioteca adicionada',
      'operation_library_repaired_title': 'Biblioteca reparada',
      'operation_library_relocated_title': 'Biblioteca realocada',
      'operation_library_removed_title': 'Registros da biblioteca removidos',
      'operation_mutation_error_title': 'Falha na operação',
      'operation_helper_enabled_title': 'Componente administrativo disponível',
      'operation_classic_order_saved_title': 'Ordem clássica salva',
      'operation_classic_order_error_title':
          'Não foi possível salvar a ordem clássica',
      'createMissingXmlTitle': 'Criar XML ausente da biblioteca',
      'createMissingXmlConfirmation':
          'O KLM criará o XML ausente a partir do único NICNT correspondente. Arquivos existentes, banco, catálogo, SNPID e registro não serão alterados. Feche o Kontakt e a DAW. Continuar?',
      'issue_kontakt8_db_state_4':
          'O Kontakt 8 indica estado 4; o conteúdo pode não ser encontrado. O banco de dados não foi alterado.',
      'issue_kontakt8_db_path_mismatch':
          'Os caminhos no banco do Kontakt 8 e no registro são diferentes. Confira antes de alterar.',
      'issue_kontakt8_db_no_match':
          'Nenhuma entrada correspondente foi encontrada no banco do Kontakt 8. A reprodução não foi verificada.',
      'issue_nicnt_trailer_anomaly':
          'Final binário do NICNT fora do padrão. Isso sozinho não é um erro: muitas bibliotecas assim carregam normalmente. Reconstrua-o apenas se o Kontakt não carregar esta biblioteca (um backup é criado automaticamente).',
      'rebuildNicntTitle': 'Reconstruir final do NICNT',
      'rebuildNicntConfirmation':
          'Use apenas se o Kontakt não carregar a biblioteca. O KLM salvará uma cópia do NICNT como <arquivo>.nicnt.klm-backup e zerará o final binário fora do padrão entre os metadados e o último recurso. Metadados, SNPID e autorização não são alterados. Feche o Kontakt e o DAW antes de continuar. Continuar?',
      'diagnostic_kontakt8_db_unmatched_all_title':
          'Comparação do banco inconclusiva',
      'diagnostic_kontakt8_db_unmatched_all_message':
          'Não foi possível associar os registros ao banco do Kontakt 8. Isso não significa que as bibliotecas estejam ausentes ou quebradas.',
      'diagnostic_kontakt8_db_missing_title':
          'Banco do Kontakt 8 não encontrado',
      'diagnostic_kontakt8_db_missing_message':
          'O estado não pôde ser verificado porque o banco do Kontakt 8 não foi encontrado.',
      'diagnostic_kontakt8_db_unavailable_title':
          'Banco do Kontakt 8 não verificado',
      'diagnostic_kontakt8_db_unavailable_message':
          'Não foi possível ler o banco do Kontakt 8.',
      'issue_missing_service_xml':
          'O XML individual do Service Center não foi encontrado. A biblioteca ainda pode funcionar.',
      'issue_missing_product_hints':
          'O XML individual não foi encontrado e não foi identificada correspondência no catálogo. A biblioteca ainda pode funcionar.',
      'issue_missing_legacy_registration':
          'O registro clássico do Kontakt está ausente.',
      'issue_missing_installed_product':
          'O manifesto do Kontakt 7/8 está ausente.',
      'issue_hidden_in_kontakt':
          'O Kontakt está ocultando esta biblioteca (Visibility={visibility}). Repare os registros para mostrá-la.',
      'issue_missing_content_path':
          'Não foi possível determinar o caminho do conteúdo.',
      'issue_content_offline':
          'O caminho não existe ou a unidade está desconectada.',
      'issue_content_permission_denied':
          'O sistema não permitiu que o KLM verificasse o caminho do conteúdo.',
      'issue_content_unavailable':
          'Não foi possível verificar temporariamente o caminho do conteúdo.',
      'issue_duplicate_snpid': 'Outra biblioteca usa o mesmo SNPID.',
      'issue_catalog_auth_incomplete':
          'Os dados de autorização diferem do catálogo. Isso não prova que a biblioteca esteja com defeito.',
      'issue_container_snpid_mismatch':
          'O SNPID do NICNT não corresponde ao registro.',
      'issue_catalog_snpid_mismatch':
          'O SNPID "{snpid}" entra em conflito com o NativeAccess.xml '
          '(esperado "{expected}" — o Kontakt oculta esta biblioteca).',
      'issue_catalog_snpid_collision':
          'O SNPID "{snpid}" já está reservado no NativeAccess.xml por '
          '"{owner}" — o Kontakt pode ocultar esta biblioteca.',
      'alignSnpid': 'Corrigir SNPID (NativeAccess.xml)',
      'alignAllSnpids': 'Corrigir conflitos de SNPID ({count})',
      'confirmAlignSnpidTitle': 'Corrigir conflitos de SNPID',
      'confirmAlignSnpidMessage':
          'O KLM alinhará o SNPID com o NativeAccess.xml no arquivo .nicnt, no Service Center e no registro do sistema.',
      'issue_duplicate_path':
          'O caminho está atribuído a mais de uma biblioteca.',
      'issueKontakt6Incompatible':
          'Os metadados exigem o Kontakt {version} ou posterior.',
      'diagnostic_service_center_missing_title':
          'Service Center não encontrado',
      'diagnostic_service_center_missing_message':
          'A pasta compartilhada do Service Center não existe.',
      'diagnostic_installed_products_missing_title':
          'Catálogo moderno não encontrado',
      'diagnostic_installed_products_missing_message':
          'installed_products do Kontakt 7/8 não existe.',
      'diagnostic_invalid_json_title': 'JSON ilegível',
      'diagnostic_invalid_json_message':
          'Não foi possível ler um dos manifestos.',
      'diagnostic_windows_registry_pending_title':
          'Validação do Registro do Windows pendente',
      'diagnostic_windows_registry_pending_message':
          'O inventário lê XML e JSON. As exibições do Registro serão ativadas após a validação no Windows com o Kontakt.',
      'diagnostic_unsupported_platform_title': 'Plataforma incompatível',
      'diagnostic_unsupported_platform_message':
          'O inventário está disponível apenas no macOS e Windows.',
    },
    'zh': {
      'issue_identity_spacing_mismatch':
          '注册名称与 Native Access 仅在空格上不同（例如双空格），因此 Kontakt 显示 "Library not found"。请删除此注册，如存在 <文件>.nicnt.klm-backup 则用它恢复原始 NICNT，然后重新添加该库。',
      'createRootNicntTitle': '创建根 NICNT',
      'createRootNicntConfirmation':
          'KLM 将根据当前注册信息（名称、RegKey、SNPID）在库根目录中写入唯一的 NICNT。注册信息、现有文件和 Kontakt 数据库都不会被修改。乐器子文件夹永远不会生成 NICNT。',
      'issue_missing_root_nicnt':
          '库文件夹中没有自己的 NICNT。KLM 可以根据注册信息创建唯一的根 NICNT，且不修改注册。',
      'appTitle': 'Kontakt Library Manager',
      'library': '音色库',
      'diagnostics': '诊断',
      'activity': '活动',
      'settings': '设置',
      'inventoryTitle': '已安装的音色库',
      'refresh': '刷新',
      'addLibrary': '添加音色库',
      'addAction': '添加',
      'repairAction': '修复',
      'removeAction': '删除',
      'saveAction': '保存',
      'addMultipleLibraries': '添加多个音色库',
      'confirm': '确认',
      'cancel': '取消',
      'confirmAddTitle': '确认注册',
      'confirmRepairTitle': '确认修复',
      'confirmRelocateTitle': '确认移动',
      'confirmRemoveTitle': '删除音色库记录？',
      'confirmRemoveMultipleTitle': '删除 {count} 条音色库记录？',
      'confirmAddMessage': '以下音色库将注册到 Kontakt：',
      'skippedFoldersSummary': '已跳过 {count} 个没有 Kontakt 音色库元数据的文件夹。',
      'candidateAmbiguous': '所选文件夹包含多个匹配的音色库。',
      'confirmRepairMessage': '将重建 XML、偏好设置和 installed_products 记录。',
      'confirmRelocateMessage': '注册的内容路径将更改为：',
      'confirmRemoveMessage':
          'Service Center、偏好设置和 installed_products 记录将被永久删除。',
      'contentWillRemain': '乐器、采样和音色库文件夹不会被删除。',
      'candidateMismatch': '所选文件夹属于其他音色库。',
      'alreadyRegistered': '该音色库已注册。请改用修复。',
      'operationComplete': '操作已成功完成。',
      'removeSelected': '删除所选项（{count}）',
      'repairSelected': '修复所选项（{count}）',
      'confirmBatchRepairTitle': '确认批量修复',
      'batchRepairSummary':
          '已匹配 {matched} 项，未匹配 {unmatched} 项，存在歧义 {ambiguous} 项。',
      'matchedRepairs': '可修复',
      'unmatchedLibraries': '没有匹配的文件夹',
      'ambiguousLibraries': '匹配存在歧义',
      'selectVisible': '选择当前列表',
      'clearSelection': '清除选择',
      'helperApprovalTitle': '需要管理员授权',
      'helperApprovalMessage': '一次性管理员组件不可用。请重新安装应用程序并重试该操作。',
      'helperUnsupportedMessage': '此系统不支持一次性管理员操作。',
      'close': '关闭',
      'inventoryReadError': '无法读取音色库清单',
      'retry': '重试',
      'noMatches': '未找到匹配项',
      'noLibraries': '未检测到音色库',
      'batchPartialFailureMessage':
          '已添加：{added}。未添加：{failed}——无法写入其文件，因此未注册。请关闭 Kontakt 和宿主，取消所列 NICNT 文件的只读属性，然后重新添加。',
      'noLibrariesPortableMessage':
          '已启用 Kontakt Portable 模式：KLM 只读取便携版安装（{path}），常规 Kontakt 中注册的音色库不会显示。请在设置中关闭该模式以查看它们。',
      'noMatchesMessage': '请尝试其他搜索或清除筛选条件。',
      'noLibrariesMessage': '在 KLM 中添加音色库，或在 Kontakt 中注册后刷新清单。',
      'helperPendingTitle': '管理员组件不可用',
      'helperPendingMessage': '清单仍可在安全的只读模式下使用。记录更改使用随附的一次性组件，绝不要求后台访问。',
      'understood': '知道了',
      'total': '总计',
      'healthy': '未发现问题',
      'needsAttention': '需要注意',
      'offline': '离线',
      'searchHint': '按名称、路径或 SNPID 搜索…',
      'all': '全部',
      'withWarnings': '有警告',
      'sort': '排序',
      'customOrder': '自定义顺序',
      'dragToReorder': '拖动以移动此音色库',
      'dragToReorderSelected': '拖动以一起移动选中的音色库',
      'saveChanges': '保存更改',
      'classicOrderSaved': '经典 Kontakt 顺序已保存。',
      'classicOrderSaveFailed': '无法保存顺序',
      'classicOrderNeedsRepair': '经典排序需要修复',
      'recordsRemovedOrderWarning': '所选记录已删除，但无法更新经典排序。{reason}',
      'closeKontaktBeforeOrderSave': '保存顺序前请关闭 Kontakt 及任何正在使用 Kontakt 的 DAW。',
      'closeKontaktBeforeMutating':
          '添加、移动或删除音色库前请关闭 Kontakt 及任何正在使用 Kontakt 的 DAW。',
      'removeRemainingTitle': '磁盘或注册表中仍有残留记录',
      'removeRemainingAdvice': '删除后 KLM 仍检测到以下注册来源：',
      'diagnosticSourcesLabel': '来源',
      'name': '名称',
      'status': '状态',
      'path': '路径',
      'unknownContentPath': '未知内容路径',
      'actions': '操作',
      'showInFolder': '在文件夹中显示',
      'viewDiagnostics': '查看诊断',
      'repairRecords': '修复记录',
      'relocateLibrary': '移动音色库',
      'removeRecords': '删除记录',
      'healthHealthy': '未发现问题',
      'healthIncomplete': '不完整',
      'healthErrors': '存在错误',
      'diagnosticsEyebrow': '系统健康',
      'diagnosticsTitle': '诊断',
      'diagnosticsSubtitle': '不完整的记录、丢失的路径和重复项。',
      'allGood': '一切正常',
      'allGoodMessage': '未检测到清单问题。',
      'activityEyebrow': '本地日志',
      'activityTitle': '活动',
      'activitySubtitle': '本次会话的操作和错误。',
      'noActivity': '暂无活动',
      'noActivityMessage': '操作将显示在此处。',
      'settingsTitle': '设置',
      'languageSection': '界面语言',
      'languageDescription': '更改立即生效并自动保存。',
      'language_en': '英语',
      'language_es': '西班牙语',
      'language_pt_BR': '葡萄牙语（巴西）',
      'language_zh': '简体中文',
      'language_ru': '俄语',
      'themeSection': '外观',
      'themeDescription': '选择应用主题或跟随系统。',
      'theme_system': '系统',
      'theme_light': '浅色',
      'theme_dark': '深色',
      'portableSection': 'Kontakt 便携版',
      'portableDescription': '仅使用所选便携副本中注册的音色库。',
      'portableEnable': '使用 Kontakt 便携版音色库',
      'portableChoosePath': '选择便携版文件夹',
      'portableInvalidPath': '所选文件夹中未找到 UserData/Settings.cfg 文件。',
      'updatesSection': '应用更新',
      'updatesDescription': '仅在应用打开时检查更新。',
      'updatesDescriptionWithVersion': '版本 {version}。仅在应用打开时检查更新。',
      'checkForUpdates': '立即检查',
      'updateAvailable': '有可用更新',
      'updateAvailableMessage':
          'Kontakt Library Manager {version} 已可用（您当前的版本为 {currentVersion}）。',
      'releaseNotes': '更新内容',
      'downloadAndInstall': '安装更新',
      'upToDate': '您已是最新版本！',
      'upToDateMessage': 'Kontakt Library Manager {version} 是目前可用的最新版本。',
      'updatesUnavailable': '更新服务不可用。',
      'feedbackSection': '反馈',
      'feedbackDescription': '向开发者分享问题、建议或疑问。',
      'sendFeedback': '发送反馈',
      'feedbackDialogTitle': '发送反馈',
      'feedbackType': '类型',
      'feedbackTypeBug': '问题',
      'feedbackTypeSuggestion': '建议',
      'feedbackTypeQuestion': '疑问',
      'feedbackMessage': '消息',
      'feedbackMessageHint': '告诉我们发生了什么或您希望改进的地方。',
      'feedbackEmailOptional': '电子邮件（可选）',
      'feedbackIncludeTechnicalInfo': '包含技术信息',
      'feedbackTechnicalInfoDescription': '仅包含应用版本、平台和语言。',
      'feedbackMissingMessage': '发送前请先输入消息。',
      'submitFeedback': '发送',
      'feedbackSent': '反馈发送成功。',
      'feedbackFailed': '无法发送反馈。',
      'inventorySummary': '检测到 {count} 个音色库。',
      'operation_inventory_updated_title': '清单已刷新',
      'operation_inventory_error_title': '清单错误',
      'operation_folder_opened_title': '已打开文件夹',
      'operation_folder_error_title': '无法打开文件夹',
      'operation_library_added_title': '已添加音色库',
      'operation_library_repaired_title': '已修复音色库',
      'operation_library_relocated_title': '已移动音色库',
      'operation_library_removed_title': '已删除音色库记录',
      'operation_mutation_error_title': '操作失败',
      'operation_helper_enabled_title': '管理员组件可用',
      'operation_classic_order_saved_title': '已保存经典顺序',
      'operation_classic_order_error_title': '无法保存经典顺序',
      'createMissingXmlTitle': '创建缺失的库 XML',
      'createMissingXmlConfirmation':
          'KLM 将从唯一匹配的 NICNT 创建缺失的 Service Center XML。现有文件、数据库、目录、SNPID 和注册表不会更改。请先关闭 Kontakt 和宿主。继续吗？',
      'issue_kontakt8_db_state_4': 'Kontakt 8 显示状态 4，可能无法找到内容。数据库未更改。',
      'issue_kontakt8_db_path_mismatch': 'Kontakt 8 数据库与注册信息中的路径不同。更改前请检查。',
      'issue_kontakt8_db_no_match': 'Kontakt 8 数据库中未找到匹配项，尚未验证能否加载。',
      'issue_nicnt_trailer_anomaly':
          'NICNT 二进制尾部结构不标准。这本身不是错误：许多此类音色库可正常加载。仅当 Kontakt 无法加载该音色库时才需重建尾部（会自动备份）。',
      'rebuildNicntTitle': '重建 NICNT 尾部',
      'rebuildNicntConfirmation':
          '仅当 Kontakt 无法加载该音色库时使用。KLM 将把 NICNT 备份为 <文件>.nicnt.klm-backup，然后把元数据与末尾资源之间不标准的二进制尾部清零。元数据、SNPID 和授权信息不会更改。请先关闭 Kontakt 和宿主。继续吗？',
      'diagnostic_kontakt8_db_unmatched_all_title': '数据库比对无结果',
      'diagnostic_kontakt8_db_unmatched_all_message':
          '无法将注册信息与 Kontakt 8 数据库匹配。这并不表示音色库缺失或损坏。',
      'diagnostic_kontakt8_db_missing_title': '未找到 Kontakt 8 数据库',
      'diagnostic_kontakt8_db_missing_message': '未找到 Kontakt 8 数据库，无法检查状态。',
      'diagnostic_kontakt8_db_unavailable_title': '未检查 Kontakt 8 数据库',
      'diagnostic_kontakt8_db_unavailable_message': '无法读取 Kontakt 8 数据库。',
      'issue_missing_service_xml': '未找到单独的 Service Center XML。库仍可能正常工作。',
      'issue_missing_product_hints': '未找到单独的库 XML，也未在目录中确认匹配项。库仍可能正常工作。',
      'issue_missing_legacy_registration': '缺少 Kontakt 经典浏览器所需的注册。',
      'issue_missing_installed_product': '缺少 Kontakt 7/8 清单。',
      'issue_hidden_in_kontakt':
          'Kontakt 正在隐藏此音色库（可见性={visibility}）。请修复其记录以显示它。',
      'issue_missing_content_path': '无法确定内容路径。',
      'issue_content_offline': '路径不存在或磁盘已断开连接。',
      'issue_content_permission_denied': '系统不允许 KLM 验证内容路径。',
      'issue_content_unavailable': '暂时无法验证内容路径。',
      'issue_duplicate_snpid': '另一个音色库使用相同的 SNPID。',
      'issue_catalog_auth_incomplete': '授权数据与目录不同，这并不证明库无法工作。',
      'issue_container_snpid_mismatch': 'NICNT 与注册信息中的 SNPID 不一致。',
      'issue_catalog_snpid_mismatch':
          'SNPID“{snpid}”与 NativeAccess.xml 冲突（应为“{expected}”——Kontakt 会隐藏此音色库）。',
      'issue_catalog_snpid_collision':
          'SNPID“{snpid}”已在 NativeAccess.xml 中被“{owner}”占用——Kontakt 可能会隐藏此音色库。',
      'alignSnpid': '修复 SNPID (NativeAccess.xml)',
      'alignAllSnpids': '修复 SNPID 冲突 ({count})',
      'confirmAlignSnpidTitle': '修复 SNPID 冲突',
      'confirmAlignSnpidMessage':
          'KLM 将根据 NativeAccess.xml 同步修复 .nicnt、Service Center XML 与系统注册表中的 SNPID。',
      'issue_duplicate_path': '该路径分配给了多个音色库。',
      'issueKontakt6Incompatible': '元数据要求 Kontakt {version} 或更高版本。',
      'diagnostic_service_center_missing_title': '未找到 Service Center',
      'diagnostic_service_center_missing_message': '共享的 Service Center 文件夹不存在。',
      'diagnostic_installed_products_missing_title': '未找到现代目录',
      'diagnostic_installed_products_missing_message':
          'Kontakt 7/8 的 installed_products 不存在。',
      'diagnostic_invalid_json_title': '无法读取 JSON',
      'diagnostic_invalid_json_message': '无法读取某个清单。',
      'diagnostic_windows_registry_pending_title': '待验证 Windows 注册表',
      'diagnostic_windows_registry_pending_message':
          '清单读取 XML 和 JSON。在装有 Kontakt 的 Windows 机器上验证后，注册表视图将被启用。',
      'diagnostic_unsupported_platform_title': '不支持的平台',
      'diagnostic_unsupported_platform_message': '清单仅在 macOS 和 Windows 上可用。',
    },
    'ru': {
      'issue_identity_spacing_mismatch':
          'Зарегистрированное имя отличается от Native Access только пробелами (например, двойной пробел), поэтому Kontakt пишет «Library not found». Удалите эту регистрацию, восстановите исходный NICNT из <файл>.nicnt.klm-backup, если он есть, и добавьте библиотеку заново.',
      'createRootNicntTitle': 'Создать корневой NICNT',
      'createRootNicntConfirmation':
          'KLM запишет один NICNT в корневую папку библиотеки по её текущей регистрации (имя, RegKey, SNPID). Регистрация, существующие файлы и база Kontakt не изменяются. Во вложенных папках инструментов NICNT не создаётся.',
      'issue_missing_root_nicnt':
          'В корне папки библиотеки нет собственного NICNT. KLM может создать один корневой NICNT по регистрации, не меняя её.',
      'appTitle': 'Kontakt Library Manager',
      'library': 'Библиотека',
      'diagnostics': 'Диагностика',
      'activity': 'Активность',
      'settings': 'Настройки',
      'inventoryTitle': 'Установленные библиотеки',
      'refresh': 'Обновить',
      'addLibrary': 'Добавить библиотеку',
      'addAction': 'Добавить',
      'repairAction': 'Исправить',
      'removeAction': 'Удалить',
      'saveAction': 'Сохранить',
      'addMultipleLibraries': 'Добавить несколько библиотек',
      'confirm': 'Подтвердить',
      'cancel': 'Отмена',
      'confirmAddTitle': 'Подтверждение регистрации',
      'confirmRepairTitle': 'Подтверждение исправления',
      'confirmRelocateTitle': 'Подтверждение перемещения',
      'confirmRemoveTitle': 'Удалить записи библиотеки?',
      'confirmRemoveMultipleTitle': 'Удалить {count} записей библиотеки?',
      'confirmAddMessage':
          'Следующие библиотеки ({count}) будут зарегистрированы в Kontakt:',
      'skippedFoldersSummary':
          'Пропущено {count} папок без метаданных библиотеки Kontakt.',
      'candidateAmbiguous':
          'В выбранной папке содержится более одной подходящей библиотеки.',
      'confirmRepairMessage':
          'Записи XML, настроек и installed_products будут перестроены.',
      'confirmRelocateMessage':
          'Зарегистрированный путь к контенту будет изменён на:',
      'confirmRemoveMessage':
          'Записи Service Center, настроек и installed_products будут удалены безвозвратно.',
      'contentWillRemain':
          'Инструменты, сэмплы и папка библиотеки удалены не будут.',
      'candidateMismatch': 'Выбранная папка принадлежит другой библиотеке.',
      'alreadyRegistered':
          'Эта библиотека уже зарегистрирована. Используйте «Исправить».',
      'operationComplete': 'Операция успешно завершена.',
      'removeSelected': 'Удалить выбранные ({count})',
      'repairSelected': 'Исправить выбранные ({count})',
      'confirmBatchRepairTitle': 'Подтверждение массового исправления',
      'batchRepairSummary':
          'Совпало: {matched}, без совпадения: {unmatched}, неоднозначных: {ambiguous}.',
      'matchedRepairs': 'Готовы к исправлению',
      'batchRepairDuplicateWarning':
          'Внимание: {count} сопоставленных записей делят один путь или '
          'SNPID. Исправление не устранит этот конфликт.',
      'repairRemainingTitle':
          'Исправление выполнено, но библиотеки всё ещё требуют внимания',
      'repairRemainingAdvice':
          'Дубликаты путей или SNPID не устраняются исправлением: удалите '
          'одну из конфликтующих записей.',
      'unmatchedLibraries': 'Нет подходящей папки',
      'ambiguousLibraries': 'Неоднозначные совпадения',
      'selectVisible': 'Выбрать видимые',
      'clearSelection': 'Снять выделение',
      'helperApprovalTitle': 'Требуется согласование администратора',
      'helperApprovalMessage':
          'Разовый компонент администратора недоступен. Переустановите приложение и повторите операцию.',
      'helperUnsupportedMessage':
          'Разовые операции администратора недоступны в этой системе.',
      'close': 'Закрыть',
      'inventoryReadError': 'Не удалось прочитать список библиотек',
      'retry': 'Повторить',
      'noMatches': 'Ничего не найдено',
      'noLibraries': 'Библиотеки не обнаружены',
      'batchPartialFailureMessage':
          'Добавлено: {added}. Не добавлено: {failed} — их файлы не удалось записать, поэтому они не зарегистрированы. Закройте Kontakt и DAW, снимите атрибут «Только чтение» с указанных NICNT и добавьте их снова.',
      'noLibrariesPortableMessage':
          'Включён режим Kontakt Portable: KLM читает только портативную установку ({path}). Библиотеки, зарегистрированные в обычном Kontakt, не показываются. Выключите режим в настройках, чтобы их увидеть.',
      'noMatchesMessage': 'Попробуйте другой запрос или сбросьте фильтры.',
      'noLibrariesMessage':
          'Добавьте библиотеку в KLM или зарегистрируйте её в Kontakt, затем обновите список.',
      'helperPendingTitle': 'Компонент администратора недоступен',
      'helperPendingMessage':
          'Список библиотек доступен в безопасном режиме только для чтения. Изменения записей выполняются разовым встроенным компонентом и не требуют фонового доступа.',
      'understood': 'Понятно',
      'total': 'Всего',
      'healthy': 'Проблем не выявлено',
      'needsAttention': 'Требуют внимания',
      'offline': 'Офлайн',
      'searchHint': 'Поиск по имени, пути или SNPID…',
      'all': 'Все',
      'withWarnings': 'С предупреждениями',
      'sort': 'Сортировка',
      'customOrder': 'Пользовательский порядок',
      'dragToReorder': 'Перетащите, чтобы переместить эту библиотеку',
      'dragToReorderSelected':
          'Перетащите, чтобы переместить выбранные библиотеки вместе',
      'saveChanges': 'Сохранить изменения',
      'classicOrderSaved': 'Классический порядок Kontakt сохранён.',
      'classicOrderSaveFailed': 'Не удалось сохранить порядок',
      'classicOrderNeedsRepair': 'Классическому порядку требуется исправление',
      'recordsRemovedOrderWarning':
          'Выбранные записи удалены, но классический порядок обновить не удалось. {reason}',
      'closeKontaktBeforeOrderSave':
          'Перед сохранением порядка закройте Kontakt и все DAW, использующие Kontakt.',
      'closeKontaktBeforeMutating':
          'Перед добавлением, переносом или удалением библиотек закройте Kontakt и все DAW, использующие Kontakt.',
      'removeRemainingTitle': 'Часть записей осталась на диске или в реестре',
      'removeRemainingAdvice':
          'После удаления KLM всё ещё обнаружил следующие источники регистрации:',
      'diagnosticSourcesLabel': 'Источники',
      'name': 'Имя',
      'status': 'Статус',
      'path': 'Путь',
      'unknownContentPath': 'Путь к контенту неизвестен',
      'actions': 'Действия',
      'showInFolder': 'Показать в папке',
      'viewDiagnostics': 'Просмотр диагностики',
      'repairRecords': 'Исправить записи',
      'relocateLibrary': 'Переместить библиотеку',
      'removeRecords': 'Удалить записи',
      'healthHealthy': 'Проблем не выявлено',
      'healthIncomplete': 'Неполная',
      'healthErrors': 'Есть ошибки',
      'diagnosticsEyebrow': 'СОСТОЯНИЕ СИСТЕМЫ',
      'diagnosticsTitle': 'Диагностика',
      'diagnosticsSubtitle': 'Неполные записи, отсутствующие пути и дубликаты.',
      'allGood': 'Всё в порядке',
      'allGoodMessage': 'Проблем в списке библиотек не обнаружено.',
      'activityEyebrow': 'ЛОКАЛЬНЫЙ ЖУРНАЛ',
      'activityTitle': 'Активность',
      'activitySubtitle': 'Операции и ошибки текущего сеанса.',
      'noActivity': 'Активности пока нет',
      'noActivityMessage': 'Операции появятся здесь.',
      'settingsTitle': 'Настройки',
      'languageSection': 'Язык интерфейса',
      'languageDescription': 'Изменения применяются сразу и сохраняются.',
      'language_en': 'Английский',
      'language_es': 'Испанский',
      'language_pt_BR': 'Португальский (Бразилия)',
      'language_zh': 'Китайский (упрощённый)',
      'language_ru': 'Русский',
      'themeSection': 'Оформление',
      'themeDescription': 'Выберите тему приложения или следуйте системной.',
      'theme_system': 'Системная',
      'theme_light': 'Светлая',
      'theme_dark': 'Тёмная',
      'portableSection': 'Kontakt Portable',
      'portableDescription':
          'Использовать только библиотеки, зарегистрированные выбранной портативной копией.',
      'portableEnable': 'Использовать библиотеки Kontakt Portable',
      'portableChoosePath': 'Выбрать портативную папку',
      'portableInvalidPath': 'В выбранной папке нет UserData/Settings.cfg.',
      'updatesSection': 'Обновления приложения',
      'updatesDescription':
          'Обновления проверяются только пока приложение открыто.',
      'updatesDescriptionWithVersion':
          'Версия {version}. Обновления проверяются только пока приложение открыто.',
      'checkForUpdates': 'Проверить сейчас',
      'updateAvailable': 'Доступно обновление',
      'updateAvailableMessage':
          'Доступна версия Kontakt Library Manager {version} (у вас {currentVersion}).',
      'releaseNotes': 'Что нового',
      'downloadAndInstall': 'Установить обновление',
      'upToDate': 'У вас последняя версия!',
      'upToDateMessage':
          'Версия {version} — самая новая доступная версия Kontakt Library Manager.',
      'updatesUnavailable': 'Служба обновлений недоступна.',
      'feedbackSection': 'Обратная связь',
      'feedbackDescription':
          'Сообщите разработчику о проблеме, предложении или вопросе.',
      'sendFeedback': 'Отправить сообщение',
      'feedbackDialogTitle': 'Отправить сообщение',
      'feedbackType': 'Тип',
      'feedbackTypeBug': 'Проблема',
      'feedbackTypeSuggestion': 'Предложение',
      'feedbackTypeQuestion': 'Вопрос',
      'feedbackMessage': 'Сообщение',
      'feedbackMessageHint': 'Опишите, что произошло или что стоит улучшить.',
      'feedbackEmailOptional': 'Эл. почта (необязательно)',
      'feedbackIncludeTechnicalInfo': 'Включить техническую информацию',
      'feedbackTechnicalInfoDescription':
          'Только версия приложения, платформа и язык.',
      'feedbackMissingMessage': 'Напишите сообщение перед отправкой.',
      'submitFeedback': 'Отправить',
      'feedbackSent': 'Сообщение успешно отправлено.',
      'feedbackFailed': 'Не удалось отправить сообщение.',
      'inventorySummary': 'Обнаружено библиотек: {count}.',
      'operation_inventory_updated_title': 'Список библиотек обновлён',
      'operation_inventory_error_title': 'Ошибка списка библиотек',
      'operation_folder_opened_title': 'Папка открыта',
      'operation_folder_error_title': 'Не удалось открыть папку',
      'operation_library_added_title': 'Библиотека добавлена',
      'operation_library_repaired_title': 'Библиотека исправлена',
      'operation_library_relocated_title': 'Библиотека перемещена',
      'operation_library_removed_title': 'Записи библиотеки удалены',
      'operation_mutation_error_title': 'Операция не выполнена',
      'operation_helper_enabled_title': 'Компонент администратора доступен',
      'operation_classic_order_saved_title': 'Классический порядок сохранён',
      'operation_classic_order_error_title':
          'Не удалось сохранить классический порядок',
      'createMissingXmlTitle': 'Создать отсутствующий XML',
      'createMissingXmlConfirmation':
          'KLM создаст отсутствующий XML Service Center из единственного подходящего NICNT. Существующие файлы, база, каталог, SNPID и реестр изменены не будут. Сначала закройте Kontakt и DAW. Продолжить?',
      'issue_kontakt8_db_state_4':
          'В базе Kontakt 8 указан статус 4: контент может быть недоступен. База не изменялась.',
      'issue_kontakt8_db_path_mismatch':
          'Путь в базе Kontakt 8 отличается от пути в регистрации. Проверьте пути перед изменениями.',
      'issue_kontakt8_db_no_match':
          'В базе Kontakt 8 не найдена подходящая запись. Загрузка библиотеки не проверена.',
      'issue_nicnt_trailer_anomaly':
          'Нестандартная структура двоичного хвоста NICNT. Само по себе это не ошибка: многие такие библиотеки загружаются нормально. Пересобирать хвост нужно, только если Kontakt не загружает эту библиотеку (резервная копия создаётся автоматически).',
      'rebuildNicntTitle': 'Пересобрать хвост NICNT',
      'rebuildNicntConfirmation':
          'Используйте, только если Kontakt не загружает библиотеку. KLM сохранит копию NICNT как <файл>.nicnt.klm-backup и обнулит нестандартный двоичный хвост между метаданными и последним ресурсом. Метаданные, SNPID и авторизационные поля не изменяются. Закройте Kontakt и DAW перед продолжением. Продолжить?',
      'diagnostic_kontakt8_db_unmatched_all_title':
          'Сопоставление с базой не удалось',
      'diagnostic_kontakt8_db_unmatched_all_message':
          'KLM не смог сопоставить записи с базой Kontakt 8. Это не означает, что библиотеки отсутствуют или неисправны.',
      'diagnostic_kontakt8_db_missing_title': 'База Kontakt 8 не найдена',
      'diagnostic_kontakt8_db_missing_message':
          'База Kontakt 8 не найдена, её состояние не проверено.',
      'diagnostic_kontakt8_db_unavailable_title': 'База Kontakt 8 не проверена',
      'diagnostic_kontakt8_db_unavailable_message':
          'Не удалось прочитать базу Kontakt 8.',
      'issue_missing_service_xml':
          'Отдельный XML Service Center не найден. Библиотека при этом может работать.',
      'issue_missing_product_hints':
          'Отдельный XML не найден, сопоставить библиотеку с каталогом не удалось. Она всё равно может работать.',
      'issue_missing_legacy_registration':
          'Отсутствует классическая регистрация Kontakt.',
      'issue_missing_installed_product': 'Отсутствует манифест Kontakt 7/8.',
      'issue_hidden_in_kontakt':
          'Kontakt скрывает эту библиотеку (видимость={visibility}). Исправьте её записи, чтобы отобразить её.',
      'issue_missing_content_path': 'Не удалось определить путь к контенту.',
      'issue_content_offline': 'Путь не существует или диск отключён.',
      'issue_content_permission_denied':
          'Система не позволила KLM проверить путь к контенту.',
      'issue_content_unavailable':
          'Не удалось временно проверить путь к контенту.',
      'issue_duplicate_snpid': 'Этот же SNPID используется другой библиотекой.',
      'issue_catalog_auth_incomplete':
          'Данные авторизации отличаются от каталога. Это не доказывает, что библиотека не работает.',
      'issue_container_snpid_mismatch':
          'SNPID в NICNT не совпадает с регистрацией.',
      'issue_catalog_snpid_mismatch':
          'SNPID «{snpid}» конфликтует с NativeAccess.xml (ожидается '
          '«{expected}» — Kontakt скрывает библиотеку).',
      'issue_catalog_snpid_collision':
          'SNPID «{snpid}» уже занят в NativeAccess.xml продуктом «{owner}» — '
          'Kontakt может скрывать библиотеку.',
      'alignSnpid': 'Исправить SNPID (NativeAccess.xml)',
      'alignAllSnpids': 'Исправить SNPID ({count})',
      'confirmAlignSnpidTitle': 'Исправить конфликты SNPID',
      'confirmAlignSnpidMessage':
          'KLM выровняет SNPID в соответствии с NativeAccess.xml в файле .nicnt, XML Service Center и реестре.',
      'issue_duplicate_path': 'Путь назначен более чем одной библиотеке.',
      'issueKontakt6Incompatible':
          'Метаданные требуют Kontakt {version} или более новой версии.',
      'diagnostic_service_center_missing_title': 'Service Center не найден',
      'diagnostic_service_center_missing_message':
          'Общая папка Service Center не существует.',
      'diagnostic_installed_products_missing_title':
          'Современный каталог не найден',
      'diagnostic_installed_products_missing_message':
          'installed_products для Kontakt 7/8 не существует.',
      'diagnostic_invalid_json_title': 'Нечитаемый JSON',
      'diagnostic_invalid_json_message': 'Не удалось прочитать манифест.',
      'diagnostic_windows_service_center_permission_denied_title':
          'Нет доступа к Service Center',
      'diagnostic_windows_service_center_permission_denied_message':
          'Windows не позволила KLM прочитать папку Service Center.',
      'diagnostic_windows_service_center_unavailable_title':
          'Service Center недоступен',
      'diagnostic_windows_service_center_unavailable_message':
          'Windows не удалось получить список файлов папки Service Center.',
      'diagnostic_windows_service_center_file_permission_denied_title':
          'Нет доступа к файлу Service Center',
      'diagnostic_windows_service_center_file_permission_denied_message':
          'Windows не позволила KLM прочитать файл Service Center.',
      'diagnostic_windows_service_center_file_unavailable_title':
          'Файл Service Center недоступен',
      'diagnostic_windows_service_center_file_unavailable_message':
          'Windows не удалось прочитать файл Service Center.',
      'diagnostic_windows_installed_products_permission_denied_title':
          'Нет доступа к installed_products',
      'diagnostic_windows_installed_products_permission_denied_message':
          'Windows не позволила KLM прочитать папку installed_products.',
      'diagnostic_windows_installed_products_unavailable_title':
          'installed_products недоступен',
      'diagnostic_windows_installed_products_unavailable_message':
          'Windows не удалось получить список файлов папки installed_products.',
      'diagnostic_windows_installed_products_file_permission_denied_title':
          'Нет доступа к файлу installed_products',
      'diagnostic_windows_installed_products_file_permission_denied_message':
          'Windows не позволила KLM прочитать файл installed_products.',
      'diagnostic_windows_installed_products_file_unavailable_title':
          'Файл installed_products недоступен',
      'diagnostic_windows_installed_products_file_unavailable_message':
          'Windows не удалось прочитать файл installed_products.',
      'diagnostic_windows_registry_access_denied_title':
          'Нет доступа к реестру Windows',
      'diagnostic_windows_registry_access_denied_message':
          'Windows не позволила KLM прочитать реестр Native Instruments.',
      'diagnostic_windows_registry_pending_title':
          'Проверка реестра Windows ожидается',
      'diagnostic_windows_registry_pending_message':
          'Список читает XML и JSON. Представления реестра будут включены после проверки на компьютере Windows с Kontakt.',
      'diagnostic_unsupported_platform_title': 'Неподдерживаемая платформа',
      'diagnostic_unsupported_platform_message':
          'Список библиотек доступен только в macOS и Windows.',
      'err_no_metadata_in_selection':
          'Ни одна из выбранных папок не содержит метаданных библиотеки Kontakt.',
      'err_folder_missing': 'Выбранная папка не существует.',
      'err_drive_root': 'Выберите папку библиотеки, а не корень диска.',
      'err_no_nicnt': 'В выбранной папке нет файла .nicnt или *_info.nkx.',
      'err_no_metadata': 'В выбранной папке нет метаданных библиотеки Kontakt.',
      'err_invalid_metadata':
          'В выбранной папке нет корректных метаданных библиотеки Kontakt.',
      'err_duplicate_identity':
          'В выборке есть повторяющиеся значения RegKey или SNPID.',
      'err_duplicate_identity_paths':
          'Дубликат {field} «{value}» найден в разных папках:\n{paths}',
      'err_kontakt_metadata_invalid':
          'Некорректные метаданные библиотеки Kontakt.',
      'err_library_metadata_invalid': 'Некорректные метаданные библиотеки.',
      'err_name_or_regkey_invalid':
          'Некорректное имя библиотеки или ключ реестра.',
      'err_content_dir_invalid':
          'Каталог контента Kontakt недоступен или не существует.',
      'err_producthints_encoding_invalid':
          'Некорректная кодировка XML ProductHints.',
      'err_reparse_rejected':
          'Reparse-точка в пути к метаданным библиотеки отклонена.',
      'err_metadata_update_failed':
          'Не удалось обновить файл метаданных библиотеки.',
      'err_metadata_backup_failed':
          'Не удалось создать резервную копию метаданных библиотеки.',
      'err_ni_registry_backup_failed':
          'Не удалось создать резервную копию реестра Native Instruments.',
      'err_ni_registry_update_failed':
          'Не удалось обновить реестр Native Instruments.',
      'err_windows_locations_unresolved':
          'Не удалось определить расположения библиотек Windows.',
      'err_installed_products_backup_failed':
          'Не удалось создать резервную копию installed_products JSON.',
      'err_installed_products_read_failed':
          'Не удалось прочитать существующий installed_products JSON.',
      'err_installed_products_invalid':
          'Существующий installed_products JSON некорректен или не '
          'поддерживается.',
      'err_installed_products_not_file':
          'Целевой файл installed_products JSON не является обычным файлом.',
      'err_conflicting_file_targets':
          'Операция содержит конфликтующие назначения файлов.',
      'err_conflicting_registry_targets':
          'Операция содержит конфликтующие назначения в реестре.',
      'err_xml_validator_init_failed':
          'Не удалось инициализировать XML-валидатор Windows.',
      'err_native_mutation_failed': 'Нативная операция завершилась с ошибкой.',
      'err_checksum_mismatch':
          'Контрольная сумма нативного запроса не совпадает.',
      'err_native_request_invalid': 'Нативный запрос некорректен.',
      'err_native_request_missing':
          'Нативный запрос отсутствует или слишком велик.',
      'err_helper_cancelled':
          'Операция Windows-помощника отменена или завершилась с ошибкой.',
      'err_helper_no_response': 'Windows-помощник не вернул ответ.',
      'err_unsafe_registry_key': 'Небезопасный ключ реестра Kontakt: {detail}',
      'err_name_or_regkey_invalid_at':
          'Некорректное имя библиотеки или ключ реестра: {detail}',
      'err_library_metadata_invalid_at':
          'Некорректные метаданные библиотеки: {detail}',
      'err_kontakt_metadata_invalid_at':
          'Некорректные метаданные библиотеки Kontakt: {detail}',
      'err_content_dir_invalid_at':
          'Каталог контента Kontakt недоступен или не существует: {detail}',
      'err_native_shell':
          'Нативный компонент Windows (оболочка) недоступен. Переустановите или обновите Kontakt Library Manager.',
      'err_native_registry':
          'Нативный компонент Windows (реестр) недоступен. Переустановите или обновите Kontakt Library Manager.',
      'err_native_elevator':
          'Нативный компонент Windows (повышение прав) отсутствует. Переустановите или обновите Kontakt Library Manager.',
      'err_order_too_large': 'Классический порядок Kontakt слишком велик.',
      'err_backup_incomplete': 'Резервная копия Settings.cfg неполная.',
      'err_relative_path':
          'Не удалось преобразовать путь в относительный формат.',
      'err_same_drive':
          'Библиотека должна находиться на том же диске, что и Kontakt Portable.',
      'err_portable_unconfigured': 'Путь к Kontakt Portable не настроен.',
      'err_library_not_found_in': 'Библиотека не найдена в {detail}',
      'err_file_not_found': 'Не найдено: {detail}',
      'err_explorer_failed': 'Проводник не смог открыть путь.{detail}',
      'err_invalid_field': 'Некорректное значение: {field}',
    },
  };
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => AppLocalizations.supportedLocales.any(
    (supported) => supported.languageCode == locale.languageCode,
  );

  @override
  Future<AppLocalizations> load(Locale locale) =>
      SynchronousFuture<AppLocalizations>(AppLocalizations(locale));

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

extension AppLocalizationsContext on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
}
