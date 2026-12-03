import 'package:kontakt_library_manager/core/models/kontakt_library.dart';

class InventoryAssembler {
  final List<_MutableLibrary> _items = <_MutableLibrary>[];

  void setUserListIndex({required String regKey, required int userListIndex}) {
    final normalizedRegKey = _normalize(regKey);
    for (final item in _items) {
      if (item.matchesIdentity(normalizedRegKey)) {
        item.userListIndex = userListIndex;
        return;
      }
    }
  }

  void add({
    required String name,
    String? regKey,
    String? registrySubKey,
    String? serviceCenterStem,
    String? installedProductStem,
    String? originPath,
    String? snpid,
    String? hu,
    String? jdx,
    String? upid,
    String? authSystem,
    String? contentPath,
    String? minimumKontaktVersion,
    int? visibility,
    int? userListIndex,
    bool preferContentPath = false,
    bool preferValues = false,
    required RegistrationSource source,
    List<LibraryIssue> issues = const <LibraryIssue>[],
  }) {
    final cleanName = name.trim();
    if (cleanName.isEmpty) return;
    final cleanRegKey = _clean(regKey);
    final cleanRegistrySubKey = _clean(registrySubKey);
    final cleanServiceCenterStem = _clean(serviceCenterStem);
    final cleanInstalledProductStem = _clean(installedProductStem);
    final cleanOriginPath = _clean(originPath);

    final candidateIdentities = <String>{
      _normalize(cleanName),
      if (cleanRegKey != null) _normalize(cleanRegKey),
      if (cleanRegistrySubKey != null) _normalize(cleanRegistrySubKey),
      if (cleanServiceCenterStem != null) _normalize(cleanServiceCenterStem),
      if (cleanInstalledProductStem != null)
        _normalize(cleanInstalledProductStem),
    };

    _MutableLibrary? match;
    for (final item in _items) {
      if (candidateIdentities.any(item.matchesIdentity)) {
        match = item;
        break;
      }
    }

    match ??= _MutableLibrary(name: cleanName)..regKey = cleanRegKey;
    if (!_items.contains(match)) _items.add(match);
    final cleanContentPath = _clean(contentPath);
    final cleanSnpid = _clean(snpid);
    final cleanMinimumKontaktVersion = _clean(minimumKontaktVersion);
    if (preferValues) {
      match
        ..name = cleanName
        ..regKey = cleanRegKey ?? match.regKey
        ..snpid = cleanSnpid ?? match.snpid
        ..minimumKontaktVersion =
            cleanMinimumKontaktVersion ?? match.minimumKontaktVersion
        ..visibility = visibility ?? match.visibility
        ..userListIndex = userListIndex ?? match.userListIndex;
    } else {
      match
        ..name = match.name.isEmpty ? cleanName : match.name
        ..regKey ??= cleanRegKey
        ..snpid ??= cleanSnpid
        ..minimumKontaktVersion ??= cleanMinimumKontaktVersion
        ..visibility ??= visibility
        ..userListIndex ??= userListIndex;
    }
    if (source == RegistrationSource.serviceCenter) {
      match.hu = _clean(hu);
      match.jdx = _clean(jdx);
      match.upid = _clean(upid);
      match.authSystem = _clean(authSystem);
    }
    if (regKey != null && regKey.trim().isNotEmpty) {
      match.addRegistryKey(regKey);
    }
    if (cleanRegKey != null) match.addRegistryKey(cleanRegKey);
    if (registrySubKey != null && registrySubKey.trim().isNotEmpty) {
      match.addRegistryKey(registrySubKey);
    }
    if (cleanRegistrySubKey != null) match.addRegistryKey(cleanRegistrySubKey);
    if (cleanServiceCenterStem != null) {
      match.addServiceCenterStem(cleanServiceCenterStem);
    }
    if (cleanInstalledProductStem != null) {
      match.addInstalledProductStem(cleanInstalledProductStem);
    }
    if (cleanOriginPath != null) {
      match.addOriginPath(originPath!);
    }
    if (source == RegistrationSource.serviceCenter) {
      match.addServiceCenterStem(cleanName);
    } else if (source == RegistrationSource.installedProducts) {
      match.addInstalledProductStem(cleanName);
    } else if (source == RegistrationSource.windowsRegistry) {
      match.addRegistryKey(cleanRegKey ?? cleanName);
    }
    match
      ..sources.add(source)
      ..issues.addAll(issues);
    if (cleanContentPath != null &&
        (preferContentPath || match.contentPath == null)) {
      match.contentPath = cleanContentPath;
    }
  }

  List<KontaktLibrary> build() {
    return _items
        .map((item) {
          final identity = item.regKey ?? item.snpid ?? item.name;
          return KontaktLibrary(
            id: _normalize(identity).replaceAll(RegExp(r'[^a-z0-9]+'), '-'),
            name: item.name,
            regKey: item.regKey,
            snpid: item.snpid,
            hu: item.hu,
            jdx: item.jdx,
            upid: item.upid,
            authSystem: item.authSystem,
            contentPath: item.contentPath,
            minimumKontaktVersion: item.minimumKontaktVersion,
            visibility: item.visibility,
            userListIndex: item.userListIndex,
            sources: Set<RegistrationSource>.unmodifiable(item.sources),
            issues: List<LibraryIssue>.unmodifiable(item.issues),
            registryKeys: Set<String>.unmodifiable(item.registryKeys),
            serviceCenterStems: Set<String>.unmodifiable(
              item.serviceCenterStems,
            ),
            installedProductStems: Set<String>.unmodifiable(
              item.installedProductStems,
            ),
            originPaths: Set<String>.unmodifiable(item.originPaths),
          );
        })
        .toList(growable: false);
  }

  static String _normalize(String value) => value.trim().toLowerCase();

  String? _clean(String? value) {
    final clean = value?.trim();
    return clean == null || clean.isEmpty ? null : clean;
  }
}

class _MutableLibrary {
  _MutableLibrary({required this.name});

  String name;
  String? regKey;
  String? snpid;
  String? hu;
  String? jdx;
  String? upid;
  String? authSystem;
  String? contentPath;
  String? minimumKontaktVersion;
  int? visibility;
  int? userListIndex;
  final Set<RegistrationSource> sources = <RegistrationSource>{};
  final List<LibraryIssue> issues = <LibraryIssue>[];
  final Set<String> registryKeys = <String>{};
  final Set<String> serviceCenterStems = <String>{};
  final Set<String> installedProductStems = <String>{};
  final Set<String> originPaths = <String>{};

  bool matchesIdentity(String normalizedCandidate) {
    if (InventoryAssembler._normalize(name) == normalizedCandidate) {
      return true;
    }
    if (regKey != null &&
        InventoryAssembler._normalize(regKey!) == normalizedCandidate) {
      return true;
    }
    for (final alias in registryKeys) {
      if (InventoryAssembler._normalize(alias) == normalizedCandidate) {
        return true;
      }
    }
    for (final alias in serviceCenterStems) {
      if (InventoryAssembler._normalize(alias) == normalizedCandidate) {
        return true;
      }
    }
    for (final alias in installedProductStems) {
      if (InventoryAssembler._normalize(alias) == normalizedCandidate) {
        return true;
      }
    }
    return false;
  }

  void addRegistryKey(String value) {
    if (InventoryAssembler._normalize(value).isEmpty) return;
    final lower = value.toLowerCase();
    if (registryKeys.any((existing) => existing.toLowerCase() == lower)) {
      return;
    }
    registryKeys.add(value);
  }

  void addServiceCenterStem(String value) {
    _addCaseInsensitive(serviceCenterStems, value);
  }

  void addInstalledProductStem(String value) {
    _addCaseInsensitive(installedProductStems, value);
  }

  void addOriginPath(String value) {
    if (value.trim().isEmpty) return;
    final lower = value.toLowerCase();
    if (originPaths.any((existing) => existing.toLowerCase() == lower)) {
      return;
    }
    originPaths.add(value);
  }

  void _addCaseInsensitive(Set<String> target, String value) {
    final normalized = InventoryAssembler._normalize(value);
    if (normalized.isEmpty) return;
    if (target.any(
      (existing) => InventoryAssembler._normalize(existing) == normalized,
    )) {
      return;
    }
    target.add(value.trim());
  }
}
