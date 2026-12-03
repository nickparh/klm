import 'dart:io';

enum RegistrationSource {
  serviceCenter,
  nativeAccessCatalog,
  preferences,
  installedProducts,
  windowsRegistry,
  portableSettings,
}

enum IssueSeverity { information, warning, error }

enum LibraryHealth { healthy, warning, error }

class LibraryIssue {
  const LibraryIssue({
    required this.code,
    required this.message,
    required this.severity,
  });

  final String code;
  final String message;
  final IssueSeverity severity;

  @override
  bool operator ==(Object other) =>
      other is LibraryIssue &&
      other.code == code &&
      other.message == message &&
      other.severity == severity;

  @override
  int get hashCode => Object.hash(code, message, severity);
}

class KontaktLibrary {
  const KontaktLibrary({
    required this.id,
    required this.name,
    this.regKey,
    this.snpid,
    this.catalogSnpid,
    this.catalogConflictOwner,
    this.contentPath,
    this.minimumKontaktVersion,
    this.visibility,
    this.userListIndex,
    this.hu,
    this.jdx,
    this.upid,
    this.authSystem,
    this.sources = const <RegistrationSource>{},
    this.issues = const <LibraryIssue>[],
    this.registryKeys = const <String>{},
    this.serviceCenterStems = const <String>{},
    this.installedProductStems = const <String>{},
    this.originPaths = const <String>{},
  });

  static final RegExp _kontaktEnginePattern = RegExp(
    r'^kontakt(?:\s+\d+(?:\.\d+)*)?(?:\s+(?:player|application))?$',
    caseSensitive: false,
  );

  static const Set<String> _nonLibraryProductIdentities = <String>{
    'servicecenter',
    'service center',
    'service center 2',
    'native access',
    'native access 2',
    'controller editor',
  };

  /// True when [value] names the Kontakt host application or NI utility
  /// itself (for example `Kontakt 8` or `Kontakt 8 Player`) rather than a
  /// sample library such as `Kontakt Factory Library 2`.
  static bool isKontaktEngineIdentity(String? value) {
    final normalized = value?.trim().toLowerCase();
    if (normalized == null || normalized.isEmpty) return false;
    if (_nonLibraryProductIdentities.contains(normalized)) return true;
    return _kontaktEnginePattern.hasMatch(normalized);
  }

  final String id;
  final String name;
  final String? regKey;
  final String? snpid;
  final String? catalogSnpid;
  final String? catalogConflictOwner;
  final String? contentPath;
  final String? minimumKontaktVersion;
  final int? visibility;
  final int? userListIndex;
  final String? hu;
  final String? jdx;
  final String? upid;
  final String? authSystem;
  final Set<RegistrationSource> sources;
  final List<LibraryIssue> issues;
  final Set<String> registryKeys;
  final Set<String> serviceCenterStems;
  final Set<String> installedProductStems;
  final Set<String> originPaths;

  bool get hasServiceCenter =>
      sources.contains(RegistrationSource.serviceCenter);

  bool get hasNativeAccessCatalog =>
      sources.contains(RegistrationSource.nativeAccessCatalog);

  bool get hasProductHints => hasServiceCenter || hasNativeAccessCatalog;

  bool get hasLegacyRegistration =>
      sources.contains(RegistrationSource.preferences) ||
      sources.contains(RegistrationSource.windowsRegistry);

  bool get hasInstalledProduct =>
      sources.contains(RegistrationSource.installedProducts);

  bool get supportsKontakt6 {
    final version = minimumKontaktVersion;
    if (version == null || version.isEmpty) return true;
    final major = int.tryParse(version.split('.').first);
    return major == null || major <= 6;
  }

  bool get registeredForKontakt6 =>
      hasServiceCenter && hasLegacyRegistration && supportsKontakt6;

  /// Classic browser registration used by Kontakt 7 and 8.
  /// Kontakt writes installed_products JSON on launch, so that file is not
  /// required beforehand. ContentDir is: without it Kontakt marks the
  /// library as not found.
  bool get registeredForKontakt78 =>
      hasLegacyRegistration || hasInstalledProduct;

  bool get contentPathExists {
    final path = contentPath;
    return path != null && path.isNotEmpty && Directory(path).existsSync();
  }

  static const Set<String> snpidIssueCodes = <String>{
    'catalog_snpid_mismatch',
    'catalog_snpid_collision',
    'duplicate_snpid',
    'missing_snpid',
    'catalog_auth_incomplete',
    'container_snpid_mismatch',
  };

  bool get needsSnpidAlignment =>
      issues.any((issue) => snpidIssueCodes.contains(issue.code));

  bool get canAlignSnpid =>
      needsSnpidAlignment &&
      contentPath != null &&
      contentPath!.trim().isNotEmpty &&
      !issues.any((issue) => issue.code == 'content_offline');

  LibraryHealth get health {
    if (issues.any((issue) => issue.severity == IssueSeverity.error)) {
      return LibraryHealth.error;
    }
    if (issues.any((issue) => issue.severity == IssueSeverity.warning)) {
      return LibraryHealth.warning;
    }
    return LibraryHealth.healthy;
  }

  KontaktLibrary copyWith({
    String? id,
    String? name,
    String? regKey,
    String? snpid,
    String? catalogSnpid,
    String? catalogConflictOwner,
    String? contentPath,
    String? minimumKontaktVersion,
    int? visibility,
    int? userListIndex,
    String? hu,
    String? jdx,
    String? upid,
    String? authSystem,
    Set<RegistrationSource>? sources,
    List<LibraryIssue>? issues,
    Set<String>? registryKeys,
    Set<String>? serviceCenterStems,
    Set<String>? installedProductStems,
    Set<String>? originPaths,
  }) {
    return KontaktLibrary(
      id: id ?? this.id,
      name: name ?? this.name,
      regKey: regKey ?? this.regKey,
      snpid: snpid ?? this.snpid,
      catalogSnpid: catalogSnpid ?? this.catalogSnpid,
      catalogConflictOwner: catalogConflictOwner ?? this.catalogConflictOwner,
      contentPath: contentPath ?? this.contentPath,
      minimumKontaktVersion:
          minimumKontaktVersion ?? this.minimumKontaktVersion,
      visibility: visibility ?? this.visibility,
      userListIndex: userListIndex ?? this.userListIndex,
      hu: hu ?? this.hu,
      jdx: jdx ?? this.jdx,
      upid: upid ?? this.upid,
      authSystem: authSystem ?? this.authSystem,
      sources: sources ?? this.sources,
      issues: issues ?? this.issues,
      registryKeys: registryKeys ?? this.registryKeys,
      serviceCenterStems: serviceCenterStems ?? this.serviceCenterStems,
      installedProductStems:
          installedProductStems ?? this.installedProductStems,
      originPaths: originPaths ?? this.originPaths,
    );
  }
}

class ProductMetadata {
  const ProductMetadata({
    required this.name,
    required this.regKey,
    required this.snpid,
    this.visibility,
    this.hu,
    this.jdx,
    this.upid,
    this.authSystem,
    this.minimumKontaktVersion,
    this.productType,
    this.company,
    this.poweredBy,
    this.icon,
    this.applications = const <String>{},
  });

  final String name;
  final String regKey;
  final String snpid;
  final int? visibility;
  final String? hu;
  final String? jdx;
  final String? upid;
  final String? authSystem;
  final String? minimumKontaktVersion;
  final String? productType;
  final String? company;
  final String? poweredBy;
  final String? icon;
  final Set<String> applications;

  bool get isKontaktLibraryMetadata {
    if (KontaktLibrary.isKontaktEngineIdentity(name) ||
        KontaktLibrary.isKontaktEngineIdentity(regKey)) {
      return false;
    }

    final normalizedType = productType?.trim().toLowerCase();
    if (normalizedType != null &&
        normalizedType.isNotEmpty &&
        normalizedType != 'content') {
      return false;
    }

    final normalizedApplications = applications
        .map((application) => application.trim().toLowerCase())
        .where((application) => application.isNotEmpty)
        .toSet();
    if (normalizedApplications.any((app) => app.contains('kontakt')) ||
        (poweredBy?.toLowerCase().contains('kontakt') ?? false) ||
        (icon?.toLowerCase().contains('kontakt') ?? false)) {
      return true;
    }
    if (normalizedApplications.isNotEmpty) return false;

    final normalizedPoweredBy = poweredBy?.trim().toLowerCase();
    if (normalizedPoweredBy?.isNotEmpty == true) {
      return normalizedPoweredBy!.contains('kontakt');
    }

    final normalizedIcon = icon?.trim().toLowerCase();
    if (normalizedIcon?.contains('kontakt') == true) return true;

    // Older third-party Kontakt libraries commonly expose only Type=Content.
    // Keep accepting them when no engine-specific marker contradicts it.
    return normalizedType == 'content';
  }

  static const Set<String> _nonLibraryProductTypes = <String>{
    'app',
    'application',
    'plugin',
    'effect',
    'utility',
    'bundle',
    'driver',
    'firmware',
  };

  bool get isExplicitlyNonKontaktProduct {
    if (KontaktLibrary.isKontaktEngineIdentity(name) ||
        KontaktLibrary.isKontaktEngineIdentity(regKey)) {
      return true;
    }
    final type = productType?.trim().toLowerCase();
    if (type != null && _nonLibraryProductTypes.contains(type)) return true;
    if (isKontaktLibraryMetadata || isKontaktContainerMetadata) return false;
    return applications.isNotEmpty ||
        (poweredBy?.trim().isNotEmpty ?? false) ||
        icon?.trim().toLowerCase() == 'reaktor';
  }

  /// Relaxed classification for files inside Kontakt-specific `.nicnt`,
  /// `*_info.nkx`, and `*_info.nkc` containers, where third-party generators
  /// frequently omit `<Type>` or use custom labels like `3rdparty`/`Library`.
  bool get isKontaktContainerMetadata {
    if (KontaktLibrary.isKontaktEngineIdentity(name) ||
        KontaktLibrary.isKontaktEngineIdentity(regKey)) {
      return false;
    }

    final normalizedType = productType?.trim().toLowerCase();
    if (normalizedType != null &&
        normalizedType.isNotEmpty &&
        _nonLibraryProductTypes.contains(normalizedType)) {
      return false;
    }

    final normalizedApplications = applications
        .map((application) => application.trim().toLowerCase())
        .where((application) => application.isNotEmpty)
        .toSet();
    if (normalizedApplications.any((app) => app.contains('kontakt')) ||
        (poweredBy?.toLowerCase().contains('kontakt') ?? false) ||
        (icon?.toLowerCase().contains('kontakt') ?? false)) {
      return true;
    }
    if (normalizedApplications.isNotEmpty) return false;

    final normalizedPoweredBy = poweredBy?.trim().toLowerCase();
    if (normalizedPoweredBy?.isNotEmpty == true) {
      return normalizedPoweredBy!.contains('kontakt');
    }

    final normalizedIcon = icon?.trim().toLowerCase();
    if (normalizedIcon != null &&
        normalizedIcon.isNotEmpty &&
        normalizedIcon == 'reaktor') {
      return false;
    }

    return true;
  }

  ProductMetadata copyWith({
    String? name,
    String? regKey,
    String? snpid,
    int? visibility,
    String? hu,
    String? jdx,
    String? upid,
    String? authSystem,
    String? minimumKontaktVersion,
    String? productType,
    String? company,
    String? poweredBy,
    String? icon,
    Set<String>? applications,
  }) {
    return ProductMetadata(
      name: name ?? this.name,
      regKey: regKey ?? this.regKey,
      snpid: snpid ?? this.snpid,
      visibility: visibility ?? this.visibility,
      hu: hu ?? this.hu,
      jdx: jdx ?? this.jdx,
      upid: upid ?? this.upid,
      authSystem: authSystem ?? this.authSystem,
      minimumKontaktVersion:
          minimumKontaktVersion ?? this.minimumKontaktVersion,
      productType: productType ?? this.productType,
      company: company ?? this.company,
      poweredBy: poweredBy ?? this.poweredBy,
      icon: icon ?? this.icon,
      applications: applications ?? this.applications,
    );
  }
}
