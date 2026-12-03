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
  test('all seven real-world reported paths and IDs match database rows', () {
    final rows = <Map<String, Object?>>[
      {
        'alias': 'Carousel',
        'path': r'G:\Lib_OK!\SONOKINETIC\Sonokinetic Carousel',
        'state': 1,
        'productId': 'V70',
      },
      {
        'alias': 'HurdyGurdy',
        'path': r'G:\Lib_OK!\SONOKINETIC\Sonokinetic.Hurdy.Gurdy.KONTAKT',
        'state': 1,
        'productId': 'SSS',
      },
      {
        'alias': 'Sleigh Bells',
        'path': r'G:\Lib_OK!\SONOKINETIC\Sleighbells',
        'state': 1,
        'productId': 'P62',
      },
      {
        'alias': 'Sultan Drums',
        'path': r'G:\Lib_OK!\SONOKINETIC\Sonokinetic Sultan Drums KONTAKT',
        'state': 1,
        'productId': 'P65',
      },
      {
        'alias': 'Sultan Strings',
        'path':
            r'G:\Lib_OK!\SONOKINETIC\Sonokinetic - Sultan Strings KONTAKT ONLY',
        'state': 1,
        'productId': 'P66',
      },
      {
        'alias': 'Toccata',
        'path': r'G:\Lib_OK!\SONOKINETIC\Toccata',
        'state': 1,
        'productId': 'P68',
      },
      {
        'alias': 'Vivace',
        'path': r'G:\Lib_OK!\SONOKINETIC\Sonokinetic Vivace 1.2',
        'state': 1,
        'productId': '979',
      },
    ];
    final libraries = rows
        .map(
          (r) => KontaktLibrary(
            id: r['alias'] as String,
            name: r['alias'] as String,
            snpid: r['productId'] as String,
            contentPath: r['path'] as String,
            sources: const {RegistrationSource.windowsRegistry},
          ),
        )
        .toList();
    final result = Kontakt8Database.apply(libraries, rows);
    expect(result.length, 7);
    expect(result.expand((r) => r.issues), isEmpty);
  });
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
  test('missing database entry is informational, not proof of a fault', () {
    final result = Kontakt8Database.apply([lib], []).single;
    expect(result.issues.single.code, 'kontakt8_db_no_match');
    expect(result.issues.single.severity, IssueSeverity.information);
    expect(result.health, LibraryHealth.healthy);
  });
  test(
    'an extra non-target row and mixed normalization still match every library',
    () {
      // Mirrors the reported diagnostic: eight rows total, seven targets,
      // the eighth belonging to an unrelated product.
      final rows = <Map<String, Object?>>[
        {
          'alias': 'Carousel',
          'path': r'g:\Lib_OK!\SONOKINETIC\Sonokinetic Carousel\',
          'state': 1,
          'productId': 'v70',
        },
        {
          'alias': 'HurdyGurdy',
          'path': 'G:/Lib_OK!/SONOKINETIC/Sonokinetic.Hurdy.Gurdy.KONTAKT',
          'state': 1,
          'productId': 'SSS',
        },
        {
          'alias': 'Sleigh Bells',
          'path': r'G:\Lib_OK!\SONOKINETIC\Sleighbells',
          'state': 1,
          'productId': 'P62',
        },
        {
          'alias': 'Sultan Drums',
          'path': r'G:\LIB_OK!\sonokinetic\SONOKINETIC Sultan Drums KONTAKT',
          'state': 1,
          'productId': 'P65',
        },
        {
          'alias': 'Sultan Strings',
          'path':
              r'G:\Lib_OK!\SONOKINETIC\Sonokinetic - Sultan Strings KONTAKT ONLY',
          'state': 1,
          'productId': 'P66',
        },
        {
          'alias': 'Toccata',
          'path': r'G:\Lib_OK!\SONOKINETIC\Toccata',
          'state': 1,
          'productId': 'P68',
        },
        {
          'alias': 'Vivace',
          'path': r'G:\Lib_OK!\SONOKINETIC\Sonokinetic Vivace 1.2',
          'state': 1,
          'productId': '979',
        },
        {
          'alias': 'Unrelated Product',
          'path': r'C:\Users\Music\Documents\NI\Unrelated Product',
          'state': 1,
          'productId': 'X01',
        },
      ];
      final libraries = <KontaktLibrary>[
        for (final row in rows.take(7))
          KontaktLibrary(
            id: row['alias'] as String,
            name: row['alias'] as String,
            snpid: (row['productId'] as String).toUpperCase(),
            contentPath: (row['path'] as String)
                .replaceAll('/', r'\')
                .toLowerCase(),
            sources: const {RegistrationSource.windowsRegistry},
          ),
      ];
      final result = Kontakt8Database.apply(libraries, rows);
      expect(result.length, 7);
      expect(result.expand((r) => r.issues), isEmpty);
    },
  );
  test('rows without a path or product id never crash matching', () {
    final rows = <Map<String, Object?>>[
      {'alias': 'Broken Row', 'state': 1},
      {'path': r'G:\Lib\Sultan', 'state': 1},
      {'productId': 'P65', 'state': 1},
    ];
    final result = Kontakt8Database.apply([lib], rows);
    // The second row matches by path; the other rows are simply skipped.
    expect(result.single.issues, isEmpty);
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
  test(
    'Windows database bridge never writes SQL and reports file provenance',
    () {
      final bridge = File(
        'windows/runner/registry_bridge.cpp',
      ).readAsStringSync();
      expect(bridge, isNot(contains('sqlite3_exec')));
      expect(bridge, isNot(contains('INSERT INTO')));
      expect(bridge, isNot(contains('UPDATE ')));
      expect(bridge, isNot(contains('DELETE FROM')));
      expect(bridge, contains('"databasePath"'));
      expect(bridge, contains('"databaseSize"'));
      expect(bridge, contains('"databaseModified"'));
      expect(bridge, contains('"walFilePresent"'));
      expect(bridge, contains('"shmFilePresent"'));
    },
  );
}
