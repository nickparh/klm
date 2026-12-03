import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kontakt_library_manager/core/models/kontakt_library.dart';
import 'package:kontakt_library_manager/platform/windows/kontakt8_database.dart';
import 'package:kontakt_library_manager/platform/windows/windows_native_mutation_codec.dart';

void main() {
  const lib = KontaktLibrary(
    id: 'sultan',
    name: 'Sultan',
    regKey: 'Sultan',
    snpid: 'P65',
    contentPath: r'G:\Lib\Sultan',
    sources: {RegistrationSource.windowsRegistry},
  );
  test(
    'state 4 matched by path becomes an error without changing database',
    () {
      final rows = <Map<String, Object?>>[
        {'path': r'g:/lib/sultan/', 'state': 4, 'productId': 'P65'},
      ];
      final result = Kontakt8Database.apply([lib], rows).single;
      expect(result.issues.single.code, 'kontakt8_db_state_4');
      expect(result.health, LibraryHealth.error);
      expect(rows.single['state'], 4);
    },
  );
  test('unique product id reports a changed database path', () {
    final result = Kontakt8Database.apply(
      [lib],
      [
        {'path': r'C:\old', 'state': 4, 'productId': 'p65'},
      ],
    ).single;
    expect(
      result.issues.map((i) => i.code),
      containsAll(['kontakt8_db_path_mismatch', 'kontakt8_db_state_4']),
    );
  });
  test('missing database entry is a warning, not proof of a fault', () {
    final result = Kontakt8Database.apply([lib], []).single;
    expect(result.issues.single.code, 'kontakt8_db_no_match');
    expect(result.health, LibraryHealth.warning);
  });
  test('ambiguous database matches do not fabricate a diagnosis', () {
    final result = Kontakt8Database.apply(
      [lib],
      [
        {'path': r'G:\Lib\Sultan', 'state': 4},
        {'path': r'G:\Lib\Sultan', 'state': 1},
      ],
    ).single;
    expect(result.issues, isEmpty);
  });
  test(
    'Windows bridge reads database read-only and XML action never overwrites',
    () {
      final bridge = File(
        'windows/runner/registry_bridge.cpp',
      ).readAsStringSync();
      final helper = File(
        'windows/runner/native_mutation.cpp',
      ).readAsStringSync();
      expect(bridge, contains('SQLITE_OPEN_READONLY'));
      expect(
        bridge,
        contains(
          'SELECT path, alias, state, product_id, upid, content_type FROM k_content_path',
        ),
      );
      expect(helper, contains('kCreateMissingXml'));
      expect(
        helper,
        contains('CREATE_NEW, FILE_ATTRIBUTE_NORMAL | FILE_FLAG_WRITE_THROUGH'),
      );
      final request = WindowsNativeMutationCodec.encode({
        'operation': 'createMissingXml',
        'name': 'Sultan',
        'regKey': 'Sultan',
      });
      expect(request[20], 4);
    },
  );
}
