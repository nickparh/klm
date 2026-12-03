import 'package:kontakt_library_manager/core/models/kontakt_library.dart';

/// Conservative comparison: match only an unambiguous normalized content path
/// or, failing that, an unambiguous product ID. Never changes the database.
class Kontakt8Database {
  static String _path(String? path) => (path ?? '')
      .replaceAll('/', r'\')
      .replaceAll(RegExp(r'\\+$'), '')
      .trim()
      .toLowerCase();

  static List<KontaktLibrary> apply(
    List<KontaktLibrary> libraries,
    List<Map<String, Object?>> rows,
  ) {
    return libraries
        .map((library) {
          final path = _path(library.contentPath);
          final byPath = path.isEmpty
              ? <Map<String, Object?>>[]
              : rows.where((r) => _path(r['path'] as String?) == path).toList();
          final id = library.snpid?.trim().toLowerCase();
          final byId = id == null || id.isEmpty
              ? <Map<String, Object?>>[]
              : rows
                    .where(
                      (r) =>
                          (r['productId'] as String? ?? '')
                              .trim()
                              .toLowerCase() ==
                          id,
                    )
                    .toList();
          final match = byPath.length == 1
              ? byPath.single
              : byPath.isEmpty && byId.length == 1
              ? byId.single
              : null;
          if (match == null) {
            if (path.isNotEmpty &&
                byPath.isEmpty &&
                byId.isEmpty &&
                (library.hasLegacyRegistration ||
                    library.hasInstalledProduct)) {
              return library.copyWith(
                issues: [
                  ...library.issues,
                  // Proven non-authoritative: working libraries (Cinematic
                  // Studio Series) load in Kontakt without a matching
                  // k_content_path row. Informational, never "needs
                  // attention"; state 4 and path mismatches stay stronger.
                  const LibraryIssue(
                    code: 'kontakt8_db_no_match',
                    message:
                        'No matching entry was found in the Kontakt 8 database; playback has not been verified.',
                    severity: IssueSeverity.information,
                  ),
                ],
              );
            }
            return library;
          }
          final issues = <LibraryIssue>[];
          final dbPath = _path(match['path'] as String?);
          if (path.isNotEmpty && dbPath.isNotEmpty && path != dbPath) {
            issues.add(
              const LibraryIssue(
                code: 'kontakt8_db_path_mismatch',
                message:
                    'Kontakt 8 database and registration have different content paths. Check the path before making changes.',
                severity: IssueSeverity.warning,
              ),
            );
          }
          if (match['state'] == 4) {
            issues.add(
              const LibraryIssue(
                code: 'kontakt8_db_state_4',
                message:
                    'Kontakt 8 database reports state 4 for this library; Kontakt may not find its content. The database was not changed.',
                severity: IssueSeverity.error,
              ),
            );
          }
          return issues.isEmpty
              ? library
              : library.copyWith(issues: [...library.issues, ...issues]);
        })
        .toList(growable: false);
  }
}
