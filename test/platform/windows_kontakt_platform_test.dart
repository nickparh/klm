import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kontakt_library_manager/core/metadata/nicnt_container.dart';
import 'package:kontakt_library_manager/core/models/kontakt_library.dart';
import 'package:kontakt_library_manager/platform/windows/windows_kontakt_platform.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'database result is matched through the Windows method channel',
    () async {
      const channel = MethodChannel(
        'com.juanayala.kontaktLibraryManager/windows_registry',
      );
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final root = await Directory.systemTemp.createTemp('klm-db-channel-');
      addTearDown(() => root.delete(recursive: true));
      final service = await Directory('${root.path}/service').create();
      final installed = await Directory('${root.path}/installed').create();
      final content = await Directory('${root.path}/Sultan').create();
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'readInventory') {
          return [
            {
              'name': 'Sultan Drums',
              'regKey': 'Sultan Drums',
              'snpid': 'P65',
              'contentPath': content.path,
            },
          ];
        }
        if (call.method == 'readKontakt8Database') {
          return {
            'status': 'ok',
            'rows': [
              {
                'path': content.path,
                'alias': 'Sultan Drums',
                'state': 4,
                'productId': 'P65',
              },
            ],
          };
        }
        return null;
      });
      final snapshot = await WindowsKontaktPlatform(
        serviceCenterPath: service.path,
        installedProductsPath: installed.path,
      ).scanLibraries();
      expect(
        snapshot.libraries.single.issues.map((i) => i.code),
        contains('kontakt8_db_state_4'),
      );
      expect(
        snapshot.libraries.single.issues.map((i) => i.code),
        isNot(contains('kontakt8_db_no_match')),
      );
    },
  );

  test(
    'zero database matches are a global inconclusive warning, not individual absent claims',
    () async {
      const channel = MethodChannel(
        'com.juanayala.kontaktLibraryManager/windows_registry',
      );
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final root = await Directory.systemTemp.createTemp(
        'klm-db-inconclusive-',
      );
      addTearDown(() => root.delete(recursive: true));
      final service = await Directory('${root.path}/service').create();
      final installed = await Directory('${root.path}/installed').create();
      final content = await Directory('${root.path}/Sultan').create();
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'readInventory') {
          return [
            {
              'name': 'Sultan Drums',
              'regKey': 'Sultan Drums',
              'snpid': 'P65',
              'contentPath': content.path,
            },
          ];
        }
        if (call.method == 'readKontakt8Database') {
          return {
            'status': 'ok',
            'rows': <Object>[],
            'databasePath':
                r'C:\Users\Music\AppData\Local\Native Instruments'
                r'\Kontakt 8\komplete.db3',
            'databaseSize': 1234567,
            'databaseModified': 1764765600,
            'walFilePresent': true,
            'shmFilePresent': false,
          };
        }
        return null;
      });
      final snapshot = await WindowsKontaktPlatform(
        serviceCenterPath: service.path,
        installedProductsPath: installed.path,
      ).scanLibraries();
      expect(
        snapshot.diagnostics.map((d) => d.code),
        contains('kontakt8_db_unmatched_all'),
      );
      final detail = snapshot.diagnostics
          .firstWhere((d) => d.code == 'kontakt8_db_unmatched_all')
          .detail;
      expect(detail, contains('komplete.db3'));
      expect(detail, contains('1234567 bytes'));
      expect(detail, contains('wal: present'));
      expect(detail, contains('Rows: 0'));
      expect(
        snapshot.libraries.single.issues.map((i) => i.code),
        isNot(contains('kontakt8_db_no_match')),
      );
    },
  );

  test(
    'database rows record provenance so a wrong-file read becomes visible',
    () async {
      const channel = MethodChannel(
        'com.juanayala.kontaktLibraryManager/windows_registry',
      );
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final root = await Directory.systemTemp.createTemp('klm-db-provenance-');
      addTearDown(() => root.delete(recursive: true));
      final service = await Directory('${root.path}/service').create();
      final installed = await Directory('${root.path}/installed').create();
      final content = await Directory('${root.path}/Sultan').create();
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'readInventory') {
          return [
            {
              'name': 'Sultan Drums',
              'regKey': 'Sultan Drums',
              'snpid': 'P65',
              'contentPath': content.path,
            },
          ];
        }
        if (call.method == 'readKontakt8Database') {
          return {
            'status': 'ok',
            'rows': [
              {
                'path': r'G:\Lib_OK!\OLD\Wrong Place',
                'alias': 'Sultan Drums',
                'state': 1,
                'productId': '175',
              },
            ],
            'databasePath':
                r'C:\Users\Music\AppData\Local\Native Instruments'
                r'\Kontakt 8\komplete.db3',
            'databaseSize': 42,
            'walFilePresent': false,
          };
        }
        return null;
      });
      final snapshot = await WindowsKontaktPlatform(
        serviceCenterPath: service.path,
        installedProductsPath: installed.path,
      ).scanLibraries();
      final detail = snapshot.diagnostics
          .firstWhere((d) => d.code == 'kontakt8_db_unmatched_all')
          .detail;
      // The stale row and its file origin must be visible in diagnostics so
      // the divergence between two reads can be explained.
      expect(detail, contains(r'G:\Lib_OK!\OLD\Wrong Place [175]'));
      expect(detail, contains('without path: 0'));
      expect(detail, contains('wal: absent'));
    },
  );

  test(
    'an unexpected database payload is reported instead of silently ignored',
    () async {
      const channel = MethodChannel(
        'com.juanayala.kontaktLibraryManager/windows_registry',
      );
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final root = await Directory.systemTemp.createTemp('klm-db-bad-payload-');
      addTearDown(() => root.delete(recursive: true));
      final service = await Directory('${root.path}/service').create();
      final installed = await Directory('${root.path}/installed').create();
      final content = await Directory('${root.path}/Sultan').create();
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'readInventory') {
          return [
            {
              'name': 'Sultan Drums',
              'regKey': 'Sultan Drums',
              'snpid': 'P65',
              'contentPath': content.path,
            },
          ];
        }
        if (call.method == 'readKontakt8Database') {
          return 'not-a-map';
        }
        return null;
      });
      final snapshot = await WindowsKontaktPlatform(
        serviceCenterPath: service.path,
        installedProductsPath: installed.path,
      ).scanLibraries();
      expect(
        snapshot.diagnostics.map((d) => d.code),
        contains('kontakt8_db_unavailable'),
      );
      final unavailable = snapshot.diagnostics.firstWhere(
        (d) => d.code == 'kontakt8_db_unavailable',
      );
      expect(unavailable.detail, contains('Unexpected database payload'));
      expect(
        snapshot.libraries.single.issues.map((i) => i.code),
        isNot(contains('kontakt8_db_no_match')),
      );
    },
  );

  test(
    'a degraded NICNT trailer is flagged and rebuild sanitizes it with a backup',
    () async {
      const channel = MethodChannel(
        'com.juanayala.kontaktLibraryManager/windows_registry',
      );
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final root = await Directory.systemTemp.createTemp('klm-nicnt-rebuild-');
      addTearDown(() => root.delete(recursive: true));
      final service = await Directory('${root.path}/service').create();
      final installed = await Directory('${root.path}/installed').create();
      final content = await Directory('${root.path}/Sultan Drums').create();

      const hintsXml =
          '<?xml version="1.0" encoding="UTF-8" standalone="no" ?>\n'
          '<ProductHints><Product><Name>Sultan Drums</Name>'
          '<RegKey>Sultan Drums</RegKey><SNPID>P65</SNPID>'
          '<Type>Content</Type></Product></ProductHints>';
      final full = NicntContainer.buildMonolith(productHintsXml: hintsXml);
      // Sultan-style degradation: start from a header-only container (no TOC
      // entries, like the real broken files) and plant shifted markers.
      final soundinfos = utf8.encode(
        '<?xml version="1.0" encoding="UTF-8" standalone="no" ?>\r\n'
        '<soundinfos version="110">\r\n  <all/>\r\n</soundinfos>\r\n',
      );
      final degraded = Uint8List(0x7d876 + soundinfos.length);
      degraded.setRange(0, 0x7d100, full);
      degraded.setRange(0x7d876, 0x7d876 + soundinfos.length, soundinfos);
      final mtd = ascii.encode(NicntContainer.mtdMagic);
      final toc = ascii.encode(NicntContainer.tocMagic);
      degraded.setRange(0x7d04a, 0x7d04a + mtd.length, mtd);
      degraded.setRange(0x7d16c, 0x7d16c + toc.length, toc);
      degraded.setRange(0x7d669, 0x7d669 + toc.length, toc);
      final nicntFile = File('${content.path}/Sultan Drums .nicnt');
      await nicntFile.writeAsBytes(degraded, flush: true);
      final originalBytes = await nicntFile.readAsBytes();

      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'readInventory') {
          return [
            {
              'name': 'Sultan Drums',
              'regKey': 'Sultan Drums',
              'snpid': 'P65',
              'contentPath': content.path,
            },
          ];
        }
        return null;
      });

      final platform = WindowsKontaktPlatform(
        serviceCenterPath: service.path,
        installedProductsPath: installed.path,
      );
      final snapshot = await platform.scanLibraries();
      expect(
        snapshot.libraries.single.issues.map((issue) => issue.code),
        contains('nicnt_trailer_anomaly'),
      );
      // Non-standard trailers are informational: many load fine in Kontakt,
      // so they must not mark the card or the "needs attention" counter.
      final trailerIssue = snapshot.libraries.single.issues.firstWhere(
        (issue) => issue.code == 'nicnt_trailer_anomaly',
      );
      expect(trailerIssue.severity, IssueSeverity.information);

      await platform.rebuildNicntTrailer(snapshot.libraries.single);

      final sanitized = await nicntFile.readAsBytes();
      expect(sanitized.length, originalBytes.length);
      final inspection = NicntContainer.inspectTrailer(sanitized);
      expect(inspection.anomalous, isFalse);
      expect(inspection.markerOffsets, isEmpty);
      expect(NicntContainer.validateContainerBytes(sanitized), isTrue);
      // The metadata region stays byte-identical.
      final xmlEnd = NicntContainer.productHintsEnd(originalBytes);
      for (var i = 0; i < xmlEnd; i++) {
        if (sanitized[i] != originalBytes[i]) {
          fail('metadata byte 0x${i.toRadixString(16)} was modified');
        }
      }
      // An automatic backup holds the original container.
      final backup = File('${content.path}/Sultan Drums .nicnt.klm-backup');
      expect(backup.existsSync(), isTrue);
      expect(backup.readAsBytesSync(), originalBytes);

      // A consistent container is refused so healthy libraries stay intact.
      await expectLater(
        platform.rebuildNicntTrailer(snapshot.libraries.single),
        throwsA(isA<FormatException>()),
      );
    },
  );

  test(
    'rebuild refuses containers whose trailer holds real resources',
    () async {
      const channel = MethodChannel(
        'com.juanayala.kontaktLibraryManager/windows_registry',
      );
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final root = await Directory.systemTemp.createTemp('klm-nicnt-payload-');
      addTearDown(() => root.delete(recursive: true));
      final content = await Directory('${root.path}/Payload Lib').create();
      const hintsXml =
          '<ProductHints><Product><Name>Payload Lib</Name>'
          '<RegKey>Payload Lib</RegKey><SNPID>P01</SNPID>'
          '<Type>Content</Type></Product></ProductHints>';
      // A real container with a wallpaper payload and a named TOC entry.
      final full = NicntContainer.buildMonolith(
        productHintsXml: hintsXml,
        wallpaperPngBytes: Uint8List.fromList(
          List.generate(4096, (i) => (i * 17) % 253),
        ),
      );
      // Degrade only the marker placement so the container looks anomalous.
      final degraded = Uint8List.fromList(full);
      final mtd = ascii.encode(NicntContainer.mtdMagic);
      degraded.setRange(0x7d100, 0x7d100 + 640, Uint8List(640));
      degraded.setRange(0x7d04a, 0x7d04a + mtd.length, mtd);
      final nicntFile = File('${content.path}/Payload Lib .nicnt');
      await nicntFile.writeAsBytes(degraded, flush: true);

      final platform = WindowsKontaktPlatform();
      final before = await nicntFile.readAsBytes();
      await expectLater(
        platform.rebuildNicntTrailer(
          KontaktLibrary(
            id: 'payload',
            name: 'Payload Lib',
            regKey: 'Payload Lib',
            snpid: 'P01',
            contentPath: content.path,
            sources: const {RegistrationSource.windowsRegistry},
          ),
        ),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            contains('real resource data'),
          ),
        ),
      );
      // The file was not touched.
      expect(await nicntFile.readAsBytes(), before);
      expect(
        File('${content.path}/Payload Lib .nicnt.klm-backup').existsSync(),
        isFalse,
      );
    },
  );

  test('NICNT trailer rebuild refuses to run while Kontakt is open', () async {
    const channel = MethodChannel(
      'com.juanayala.kontaktLibraryManager/windows_registry',
    );
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final root = await Directory.systemTemp.createTemp('klm-nicnt-lock-');
    addTearDown(() => root.delete(recursive: true));
    final service = await Directory('${root.path}/service').create();
    final installed = await Directory('${root.path}/installed').create();
    final content = await Directory('${root.path}/Sultan Drums').create();
    const hintsXml =
        '<ProductHints><Product><Name>Sultan Drums</Name>'
        '<RegKey>Sultan Drums</RegKey><SNPID>P65</SNPID>'
        '<Type>Content</Type></Product></ProductHints>';
    final full = NicntContainer.buildMonolith(productHintsXml: hintsXml);
    final soundinfos = utf8.encode(
      '<?xml version="1.0" encoding="UTF-8" standalone="no" ?>\r\n'
      '<soundinfos version="110">\r\n  <all/>\r\n</soundinfos>\r\n',
    );
    final degraded = Uint8List(0x7d876 + soundinfos.length);
    degraded.setRange(0, 0x7d100, full);
    degraded.setRange(0x7d876, 0x7d876 + soundinfos.length, soundinfos);
    final mtd = ascii.encode(NicntContainer.mtdMagic);
    degraded.setRange(0x7d04a, 0x7d04a + mtd.length, mtd);
    await File(
      '${content.path}/Sultan Drums .nicnt',
    ).writeAsBytes(degraded, flush: true);

    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'isKontaktRunning') return true;
      return <Map<String, Object?>>[];
    });

    final platform = WindowsKontaktPlatform(
      serviceCenterPath: service.path,
      installedProductsPath: installed.path,
    );
    await expectLater(
      platform.rebuildNicntTrailer(
        KontaktLibrary(
          id: 'sultan',
          name: 'Sultan Drums',
          regKey: 'Sultan Drums',
          snpid: 'P65',
          contentPath: content.path,
          sources: const {RegistrationSource.windowsRegistry},
        ),
      ),
      throwsA(
        isA<PlatformException>().having(
          (error) => error.code,
          'code',
          'kontakt_running',
        ),
      ),
    );
  });

  test('Windows exposes classic library ordering', () {
    final capabilities = WindowsKontaktPlatform().capabilities;

    expect(capabilities.canReadInventory, isTrue);
    expect(capabilities.privilegedMutationsAvailable, isTrue);
    expect(capabilities.registryLayoutVerified, isTrue);
    expect(capabilities.canManageClassicOrder, isTrue);
  });

  test('Windows persists and reads per-user classic order without UAC', () {
    final platform = _source(
      'lib/platform/windows/windows_kontakt_platform.dart',
    );
    final registryBridge = _source('windows/runner/registry_bridge.cpp');

    expect(
      platform,
      contains("invokeMethod<void>('writeClassicOrder', entries)"),
    );
    expect(platform, isNot(contains("mode: 'classicOrder'")));
    expect(platform, isNot(contains('_classicOrderUnsupported')));
    expect(
      registryBridge,
      contains('call.method_name() == "writeClassicOrder"'),
    );
    expect(registryBridge, contains('HKEY_CURRENT_USER'));
    expect(registryBridge, contains('L"UserListIndex"'));
    expect(registryBridge, contains('L"browserLibsAZSort"'));
    expect(registryBridge, contains('RestoreRegistryBackup'));
  });

  test('Windows registry bridge exposes access-denied diagnostics', () {
    final registryBridge = _source('windows/runner/registry_bridge.cpp');

    expect(registryBridge, contains('registry_access_denied'));
    expect(registryBridge, contains('ERROR_ACCESS_DENIED'));
  });

  test('standard inventory ignores plugin ProductHints records', () async {
    final root = await Directory.systemTemp.createTemp('klm-windows-scan-');
    addTearDown(() => root.delete(recursive: true));
    final serviceCenter = await Directory('${root.path}/service').create();
    final installed = await Directory('${root.path}/installed').create();
    final content = await Directory('${root.path}/content').create();

    await File('${serviceCenter.path}/Kontakt Library.xml').writeAsString('''
<ProductHints><Product>
  <Name>Kontakt Library</Name><RegKey>Kontakt Library</RegKey><SNPID>K01</SNPID>
  <Type>Content</Type>
</Product></ProductHints>
''');
    await File('${serviceCenter.path}/Waves Plugin.xml').writeAsString('''
<ProductHints><Product>
  <Name>Waves Plugin</Name><RegKey>Waves Plugin</RegKey><SNPID>W01</SNPID>
  <Type>Plugin</Type><Company>Waves</Company>
  <Relevance><Application>Maschine</Application></Relevance>
</Product></ProductHints>
''');
    await File(
      '${installed.path}/Kontakt Library.json',
    ).writeAsString('{"ContentDir":"${content.path}"}');
    await File('${installed.path}/Waves Plugin.json').writeAsString(
      '{"RegKey":"Waves Plugin","SNPID":"W01","ContentDir":"${content.path}"}',
    );

    final snapshot = await WindowsKontaktPlatform(
      serviceCenterPath: serviceCenter.path,
      installedProductsPath: installed.path,
    ).scanLibraries();

    expect(snapshot.libraries.map((library) => library.name), [
      'Kontakt Library',
    ]);
  });

  test(
    'includes installer JSON libraries by reading Kontakt metadata on disk',
    () async {
      const channel = MethodChannel(
        'com.juanayala.kontaktLibraryManager/windows_registry',
      );
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      messenger.setMockMethodCallHandler(channel, (call) async => const []);

      final root = await Directory.systemTemp.createTemp(
        'klm-windows-installer-',
      );
      addTearDown(() => root.delete(recursive: true));
      final serviceCenter = await Directory('${root.path}/service').create();
      final installed = await Directory('${root.path}/installed').create();
      final content = await Directory('${root.path}/content').create();
      final pluginContent = await Directory('${root.path}/plugin').create();
      await File('${content.path}/Electric Mint.nicnt').writeAsString('''
<ProductHints><Product>
  <Name>Session Guitarist - Electric Mint</Name>
  <RegKey>Session Guitarist - Electric Mint</RegKey>
  <SNPID>K54</SNPID>
  <Type>Content</Type>
  <Relevance><Application>Kontakt</Application></Relevance>
</Product></ProductHints>
''');
      await File(
        '${installed.path}/Session Guitarist - Electric Mint.json',
      ).writeAsString(
        jsonEncode({'ContentDir': content.path, 'ContentVersion': '1.1.0'}),
      );
      await File('${installed.path}/Waves-CLA-76 Stereo.json').writeAsString(
        jsonEncode({
          'ContentDir': pluginContent.path,
          'ContentVersion': '1.0.0',
        }),
      );

      final snapshot = await WindowsKontaktPlatform(
        serviceCenterPath: serviceCenter.path,
        installedProductsPath: installed.path,
      ).scanLibraries();

      expect(snapshot.libraries.map((library) => library.name), [
        'Session Guitarist - Electric Mint',
      ]);
      expect(snapshot.libraries.single.snpid, 'K54');
      expect(snapshot.libraries.single.contentPath, content.path);
    },
  );

  test(
    'includes Registry installer libraries without SNPID when NICNT exists',
    () async {
      const channel = MethodChannel(
        'com.juanayala.kontaktLibraryManager/windows_registry',
      );
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final root = await Directory.systemTemp.createTemp(
        'klm-windows-registry-installer-',
      );
      addTearDown(() => root.delete(recursive: true));
      final serviceCenter = await Directory('${root.path}/service').create();
      final installed = await Directory('${root.path}/installed').create();
      final content = await Directory('${root.path}/content').create();
      await File('${content.path}/Electric Mint.nicnt').writeAsString('''
<ProductHints><Product>
  <Name>Session Guitarist - Electric Mint</Name>
  <RegKey>Session Guitarist - Electric Mint</RegKey>
  <SNPID>K54</SNPID>
  <Type>Content</Type>
  <Relevance><Application>Kontakt</Application></Relevance>
</Product></ProductHints>
''');
      messenger.setMockMethodCallHandler(channel, (call) async {
        return <Map<String, Object?>>[
          <String, Object?>{
            'name': 'Session Guitarist - Electric Mint',
            'regKey': 'Session Guitarist - Electric Mint',
            'contentPath': content.path,
            'visibility': 3,
          },
        ];
      });

      final snapshot = await WindowsKontaktPlatform(
        serviceCenterPath: serviceCenter.path,
        installedProductsPath: installed.path,
      ).scanLibraries();

      expect(
        snapshot.libraries.single.name,
        'Session Guitarist - Electric Mint',
      );
      expect(snapshot.libraries.single.snpid, 'K54');
      expect(snapshot.libraries.single.visibility, 3);
    },
  );

  test('keeps registry libraries whose content folder is missing', () async {
    const channel = MethodChannel(
      'com.juanayala.kontaktLibraryManager/windows_registry',
    );
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final root = await Directory.systemTemp.createTemp('klm-windows-orphan-');
    addTearDown(() => root.delete(recursive: true));
    final serviceCenter = await Directory('${root.path}/service').create();
    final installed = await Directory('${root.path}/installed').create();
    messenger.setMockMethodCallHandler(channel, (call) async {
      return <Map<String, Object?>>[
        <String, Object?>{
          'name': 'Deep Solo Violin',
          'regKey': 'Deep Solo Violin',
          'contentPath': '${root.path}/missing-content',
        },
      ];
    });

    final snapshot = await WindowsKontaktPlatform(
      serviceCenterPath: serviceCenter.path,
      installedProductsPath: installed.path,
    ).scanLibraries();

    expect(snapshot.libraries.map((library) => library.name), [
      'Deep Solo Violin',
    ]);
    expect(
      snapshot.libraries.single.contentPath,
      '${root.path}/missing-content',
    );
    expect(
      snapshot.libraries.single.sources,
      contains(RegistrationSource.windowsRegistry),
    );
  });

  test('skips application registry keys without library markers', () async {
    const channel = MethodChannel(
      'com.juanayala.kontaktLibraryManager/windows_registry',
    );
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final root = await Directory.systemTemp.createTemp('klm-windows-app-key-');
    addTearDown(() => root.delete(recursive: true));
    final serviceCenter = await Directory('${root.path}/service').create();
    final installed = await Directory('${root.path}/installed').create();
    messenger.setMockMethodCallHandler(channel, (call) async {
      return <Map<String, Object?>>[
        <String, Object?>{
          'name': 'Kontakt 8',
          'regKey': 'Kontakt 8',
          'contentPath':
              r'C:\Program Files\Common Files\Native Instruments\Kontakt 8',
        },
        <String, Object?>{'name': 'Native Access', 'regKey': 'Native Access'},
      ];
    });

    final snapshot = await WindowsKontaktPlatform(
      serviceCenterPath: serviceCenter.path,
      installedProductsPath: installed.path,
    ).scanLibraries();

    expect(snapshot.libraries, isEmpty);
  });

  test(
    'standard inventory prefers the native Windows registry bridge',
    () async {
      const channel = MethodChannel(
        'com.juanayala.kontaktLibraryManager/windows_registry',
      );
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'readKontakt8Database') return null;
        expect(call.method, 'readInventory');
        return <Map<String, Object?>>[
          <String, Object?>{
            'name': 'Native Library',
            'regKey': 'Native Library',
            'snpid': 'N01',
            'contentPath': Directory.systemTemp.path,
            'visibility': 3,
            'userListIndex': 4,
          },
        ];
      });

      final root = await Directory.systemTemp.createTemp('klm-native-scan-');
      addTearDown(() => root.delete(recursive: true));
      final serviceCenter = await Directory('${root.path}/service').create();
      final installed = await Directory('${root.path}/installed').create();
      await File('${serviceCenter.path}/Native Library.xml').writeAsString('''
<ProductHints><Product>
  <Name>Native Library</Name><RegKey>Native Library</RegKey><SNPID>N01</SNPID>
  <Type>Content</Type>
</Product></ProductHints>
''');

      final snapshot = await WindowsKontaktPlatform(
        serviceCenterPath: serviceCenter.path,
        installedProductsPath: installed.path,
      ).scanLibraries();

      final library = snapshot.libraries.single;
      expect(library.sources, contains(RegistrationSource.windowsRegistry));
      expect(library.userListIndex, 4);
      expect(snapshot.diagnostics, isEmpty);
    },
  );

  test(
    'standard inventory lets the Registry replace a stale JSON path',
    () async {
      const channel = MethodChannel(
        'com.juanayala.kontaktLibraryManager/windows_registry',
      );
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final root = await Directory.systemTemp.createTemp('klm-windows-path-');
      addTearDown(() => root.delete(recursive: true));
      final serviceCenter = await Directory('${root.path}/service').create();
      final installed = await Directory('${root.path}/installed').create();
      final staleContent = await Directory('${root.path}/stale').create();
      final currentContent = await Directory('${root.path}/current').create();
      await File('${serviceCenter.path}/Native Library.xml').writeAsString('''
<ProductHints><Product>
  <Name>Native Library</Name><RegKey>Native Library</RegKey><SNPID>N01</SNPID>
  <Type>Content</Type>
</Product></ProductHints>
''');
      await File(
        '${installed.path}/Native Library.json',
      ).writeAsString('{"ContentDir":"${staleContent.path}"}');
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'readInventory');
        return <Map<String, Object?>>[
          <String, Object?>{
            'name': 'Native Library',
            'regKey': 'Native Library',
            'snpid': 'N01',
            'contentPath': currentContent.path,
            'visibility': 3,
          },
        ];
      });

      final snapshot = await WindowsKontaktPlatform(
        serviceCenterPath: serviceCenter.path,
        installedProductsPath: installed.path,
      ).scanLibraries();

      expect(snapshot.libraries.single.contentPath, currentContent.path);
      expect(
        snapshot.libraries.single.sources,
        contains(RegistrationSource.windowsRegistry),
      );
    },
  );

  test(
    'standard inventory reports native bridge failures without fallback',
    () async {
      const channel = MethodChannel(
        'com.juanayala.kontaktLibraryManager/windows_registry',
      );
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      messenger.setMockMethodCallHandler(channel, (call) async {
        throw PlatformException(code: 'registry_read_failed');
      });

      final root = await Directory.systemTemp.createTemp('klm-registry-error-');
      addTearDown(() => root.delete(recursive: true));
      final serviceCenter = await Directory('${root.path}/service').create();
      final installed = await Directory('${root.path}/installed').create();
      await File('${serviceCenter.path}/Native Library.xml').writeAsString('''
<ProductHints><Product>
  <Name>Native Library</Name><RegKey>Native Library</RegKey><SNPID>N01</SNPID>
  <Type>Content</Type>
</Product></ProductHints>
''');

      final snapshot = await WindowsKontaktPlatform(
        serviceCenterPath: serviceCenter.path,
        installedProductsPath: installed.path,
      ).scanLibraries();

      expect(snapshot.libraries.map((library) => library.name), [
        'Native Library',
      ]);
      expect(
        snapshot.diagnostics.map((diagnostic) => diagnostic.code),
        contains('windows_registry_native_failed'),
      );
    },
  );

  test(
    'standard inventory reports unreadable Windows catalog folders',
    () async {
      const channel = MethodChannel(
        'com.juanayala.kontaktLibraryManager/windows_registry',
      );
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      messenger.setMockMethodCallHandler(channel, (call) async => const []);

      final root = await Directory.systemTemp.createTemp('klm-windows-folder-');
      addTearDown(() => root.delete(recursive: true));
      final serviceFile = File('${root.path}/service-file');
      await serviceFile.writeAsString('not a directory');
      final installed = await Directory('${root.path}/installed').create();

      final snapshot = await WindowsKontaktPlatform(
        serviceCenterPath: serviceFile.path,
        installedProductsPath: installed.path,
      ).scanLibraries();

      expect(
        snapshot.diagnostics.map((diagnostic) => diagnostic.code),
        contains('windows_service_center_unavailable'),
      );
    },
  );

  test(
    'standard inventory reports Registry access denial separately',
    () async {
      const channel = MethodChannel(
        'com.juanayala.kontaktLibraryManager/windows_registry',
      );
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      messenger.setMockMethodCallHandler(channel, (call) async {
        throw PlatformException(code: 'registry_access_denied');
      });

      final root = await Directory.systemTemp.createTemp(
        'klm-registry-denied-',
      );
      addTearDown(() => root.delete(recursive: true));
      final serviceCenter = await Directory('${root.path}/service').create();
      final installed = await Directory('${root.path}/installed').create();

      final snapshot = await WindowsKontaktPlatform(
        serviceCenterPath: serviceCenter.path,
        installedProductsPath: installed.path,
      ).scanLibraries();

      expect(
        snapshot.diagnostics.map((diagnostic) => diagnostic.code),
        contains('windows_registry_access_denied'),
      );
    },
  );

  test('Windows native helper supports transactional mutation batches', () {
    final nativeMutation = _source('windows/runner/native_mutation.cpp');

    expect(nativeMutation, contains('kMaximumOperations = 1000'));
    expect(
      nativeMutation,
      contains('request->operations.reserve(operation_count)'),
    );
    expect(nativeMutation, contains('file_targets'));
    expect(nativeMutation, contains('registry_targets'));
    expect(
      nativeMutation,
      contains('The mutation contains conflicting file targets.'),
    );
    expect(
      nativeMutation,
      contains('The mutation contains conflicting registry targets.'),
    );
  });

  test('Windows runtime does not include a PowerShell fallback', () {
    final platform = _source(
      'lib/platform/windows/windows_kontakt_platform.dart',
    );
    final elevator = _source('windows/runner/elevated_process_runner.cpp');
    final windowsCmake = _source('windows/CMakeLists.txt');
    final appcastGenerator = _source('tool/generate_appcast.dart');

    expect(platform, isNot(contains('powershell.exe')));
    expect(platform, isNot(contains('KontaktLibraryHelper.ps1')));
    expect(elevator, isNot(contains('powershell.exe')));
    expect(elevator, isNot(contains('KontaktLibraryHelper.ps1')));
    expect(windowsCmake, isNot(contains('KontaktLibraryHelper.ps1')));
    expect(appcastGenerator, isNot(contains('powershell')));
    expect(appcastGenerator, contains('--platform'));
    expect(
      File('windows/runner/KontaktLibraryHelper.ps1').existsSync(),
      isFalse,
    );
    expect(File('tool/generate_windows_appcast.ps1').existsSync(), isFalse);
    expect(File('tool/generate_macos_appcast.sh').existsSync(), isFalse);
  });

  test('Windows mutations use the self-contained native elevator', () {
    final platform = _source(
      'lib/platform/windows/windows_kontakt_platform.dart',
    );
    final elevator = _source('windows/runner/elevated_process_runner.cpp');
    final runnerCmake = _source('windows/runner/CMakeLists.txt');
    final windowsCmake = _source('windows/CMakeLists.txt');

    expect(platform, contains('KontaktLibraryElevator.exe'));
    expect(platform, contains("'--native-mutation'"));
    expect(platform, contains('WindowsNativeMutationCodec.encode(request)'));
    expect(platform, contains("code: 'native_elevator_unavailable'"));
    expect(elevator, contains('execute_info.lpVerb = L"runas"'));
    expect(elevator, contains('L"--apply-native-mutation"'));
    expect(elevator, contains('RunNativeMutation(arguments[2]'));
    expect(elevator, contains('IsAdministrator()'));
    expect(runnerCmake, contains('add_executable(kontakt_library_elevator'));
    expect(runnerCmake, contains('"native_mutation.cpp"'));
    expect(runnerCmake, contains('"bcrypt.lib"'));
    expect(runnerCmake, contains('MSVC_RUNTIME_LIBRARY'));
    expect(windowsCmake, contains('install(TARGETS kontakt_library_elevator'));
  });

  test('Unified appcast generation stays native to Dart tooling', () {
    final generator = _source('tool/generate_appcast.dart');

    expect(generator, contains('WinSparkle could not sign the installer'));
    expect(generator, contains('base64Decode(signature)'));
    expect(generator, contains('Installer signature verification failed'));
    expect(generator, contains('KLM_SPARKLE_PRIVATE_KEY'));
    expect(generator, contains('Sparkle appcast generation'));
    expect(generator, contains('sign_update'));
    expect(generator, contains('Sparkle-\$_sparkleVersion.tar.xz'));
    expect(
      generator,
      contains(
        '1cb340cbbef04c6c0d162078610c25e2221031d794a3449d89f2f56f4df77c95',
      ),
    );
  });

  test(
    'native mutations retain transport checks and transactional rollback',
    () {
      final nativeMutation = _source('windows/runner/native_mutation.cpp');
      final platform = _source(
        'lib/platform/windows/windows_kontakt_platform.dart',
      );

      expect(nativeMutation, contains('kMaximumRequestBytes = 2500000'));
      expect(nativeMutation, contains('VerifySha256'));
      expect(nativeMutation, contains('ValidateTransport'));
      expect(nativeMutation, contains('PathHasReparsePoint'));
      expect(nativeMutation, contains('ValidateProductHints'));
      expect(nativeMutation, contains('CaptureFileBackup'));
      expect(nativeMutation, contains('CaptureRegistryBackup'));
      expect(nativeMutation, contains('RestoreFileBackup'));
      expect(nativeMutation, contains('RestoreRegistryBackup'));
      expect(nativeMutation, contains('UpdateContentDirectoryJson'));
      expect(nativeMutation, contains('The existing installed_products JSON'));
      expect(
        nativeMutation,
        contains('key == "ContentDir" || key == "contentDir"'),
      );
      expect(nativeMutation, contains('key == "contentDir"'));
      expect(nativeMutation, contains('canonical_key = "\\"ContentDir\\""'));
      expect(platform, contains('preferValues: true'));
      expect(nativeMutation, contains('ContentDirectoryJson('));
      expect(nativeMutation, contains('KEY_WOW64_64KEY'));
      expect(nativeMutation, contains('KEY_WOW64_32KEY'));
    },
  );

  test(
    'reveals a library folder with spaces through the shell bridge',
    () async {
      const channel = MethodChannel(
        'com.juanayala.kontaktLibraryManager/windows_shell',
      );
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      String? revealed;
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'revealInExplorer');
        revealed = call.arguments as String;
        return null;
      });

      await WindowsKontaktPlatform().revealInFileManager(
        r'C:\Users\Public\Documents\Kontakt Content Library\24K Drums\',
      );

      expect(
        revealed,
        r'C:\Users\Public\Documents\Kontakt Content Library\24K Drums',
      );
    },
  );

  test('reports a real Explorer failure for the library folder', () async {
    const channel = MethodChannel(
      'com.juanayala.kontaktLibraryManager/windows_shell',
    );
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    messenger.setMockMethodCallHandler(channel, (call) async {
      throw PlatformException(code: 'path_not_found', message: 'missing');
    });

    await expectLater(
      WindowsKontaktPlatform().revealInFileManager(
        r'C:\Users\Public\Documents\Kontakt Content Library\24K Drums',
      ),
      throwsA(isA<FileSystemException>()),
    );
  });

  test('opens the library folder instead of launching explorer.exe', () {
    final platform = _source(
      'lib/platform/windows/windows_kontakt_platform.dart',
    );
    final shellBridge = _source('windows/runner/shell_bridge.cpp');
    final window = _source('windows/runner/flutter_window.cpp');

    expect(platform, isNot(contains('explorer.exe')));
    expect(platform, contains("'revealInExplorer'"));
    expect(shellBridge, contains('ShellExecuteExW'));
    expect(shellBridge, contains('L"explore"'));
    expect(shellBridge, isNot(contains('SHOpenFolderAndSelectItems')));
    expect(shellBridge, contains('call.method_name() != "revealInExplorer"'));
    expect(window, contains('ShellBridge'));
  });

  test(
    'excludes Kontakt 8 application entries even with SNPID or list index',
    () async {
      const channel = MethodChannel(
        'com.juanayala.kontaktLibraryManager/windows_registry',
      );
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      messenger.setMockMethodCallHandler(channel, (call) async {
        return <Map<String, Object?>>[
          <String, Object?>{
            'name': 'Kontakt 8',
            'regKey': 'Kontakt 8',
            'subKey': 'Kontakt 8',
            'snpid': 'KT8KP8',
            'userListIndex': 1,
          },
        ];
      });

      final root = await Directory.systemTemp.createTemp('klm-kontakt8-app-');
      addTearDown(() => root.delete(recursive: true));
      final serviceCenter = await Directory('${root.path}/service').create();
      final installed = await Directory('${root.path}/installed').create();
      await File('${serviceCenter.path}/NativeAccess.xml').writeAsString('''
<ProductHints>
  <Product>
    <Name>Kontakt 8</Name>
    <Type>App</Type>
    <RegKey>Kontakt 8</RegKey>
    <SNPID>KT8KP8</SNPID>
    <Icon>kontakt</Icon>
  </Product>
</ProductHints>
''');

      final snapshot = await WindowsKontaktPlatform(
        serviceCenterPath: serviceCenter.path,
        installedProductsPath: installed.path,
      ).scanLibraries();

      expect(snapshot.libraries, isEmpty);
    },
  );

  test(
    'expands removal payloads for mismatched registry subkeys and file stems',
    () async {
      const channel = MethodChannel(
        'com.juanayala.kontaktLibraryManager/windows_registry',
      );
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final root = await Directory.systemTemp.createTemp('klm-remove-aliases-');
      addTearDown(() => root.delete(recursive: true));
      final serviceCenter = await Directory('${root.path}/service').create();
      final installed = await Directory('${root.path}/installed').create();
      final content = await Directory('${root.path}/kepler').create();

      await File('${serviceCenter.path}/Elements - Kepler.xml').writeAsString(
        '''
<ProductHints><Product>
  <Name>Elements Kepler</Name>
  <RegKey>Elements Kepler</RegKey>
  <SNPID>111</SNPID>
  <Type>Content</Type>
</Product></ProductHints>
''',
      );
      await File(
        '${installed.path}/Elements - Kepler [Zero-G].json',
      ).writeAsString(
        jsonEncode({'RegKey': 'Elements Kepler', 'ContentDir': content.path}),
      );
      messenger.setMockMethodCallHandler(channel, (call) async {
        return <Map<String, Object?>>[
          <String, Object?>{
            'name': 'Elements Kepler',
            'regKey': 'Elements Kepler',
            'subKey': 'Elements - Kepler',
            'snpid': '111',
            'contentPath': content.path,
            'visibility': 3,
          },
        ];
      });

      final platform = WindowsKontaktPlatform(
        serviceCenterPath: serviceCenter.path,
        installedProductsPath: installed.path,
      );
      final snapshot = await platform.scanLibraries();

      expect(snapshot.libraries, hasLength(1));
      final payloads = platform.removePayloadsForTesting(
        snapshot.libraries.single,
      );
      expect(
        payloads.map((item) => item['name']),
        containsAll(<String>[
          'Elements Kepler',
          'Elements - Kepler',
          'Elements - Kepler [Zero-G]',
        ]),
      );
      expect(
        payloads.map((item) => item['regKey']),
        containsAll(<String>['Elements Kepler', 'Elements - Kepler']),
      );
    },
  );

  test(
    'preserves trailing-space HKCU subkeys across hives and blocks open Kontakt',
    () async {
      const channel = MethodChannel(
        'com.juanayala.kontaktLibraryManager/windows_registry',
      );
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final root = await Directory.systemTemp.createTemp('klm-hkcu-subkeys-');
      addTearDown(() => root.delete(recursive: true));
      final serviceCenter = await Directory('${root.path}/service').create();
      final installed = await Directory('${root.path}/installed').create();
      final hklmDir = await Directory('${root.path}/hklm').create();
      final hkcuDir = await Directory('${root.path}/hkcu').create();

      var kontaktRunning = true;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'isKontaktRunning') return kontaktRunning;
        return <Map<String, Object?>>[
          <String, Object?>{
            'name': 'Elements Kepler',
            'regKey': 'Elements Kepler',
            'subKey': 'Elements Kepler',
            'hivePath': r'HKLM\SOFTWARE\Native Instruments\Elements Kepler',
            'snpid': '111',
            'contentPath': hklmDir.path,
            'visibility': 3,
          },
          <String, Object?>{
            'name': 'Elements Kepler',
            'regKey': 'Elements Kepler',
            'subKey': 'Elements Kepler ',
            'hivePath': r'HKCU\SOFTWARE\Native Instruments\Elements Kepler ',
            'snpid': '111',
            'contentPath': hkcuDir.path,
          },
        ];
      });

      final platform = WindowsKontaktPlatform(
        serviceCenterPath: serviceCenter.path,
        installedProductsPath: installed.path,
      );
      final snapshot = await platform.scanLibraries();
      final library = snapshot.libraries.single;

      expect(library.contentPath, hklmDir.path);
      expect(
        library.originPaths,
        containsAll(<String>[
          r'HKLM\SOFTWARE\Native Instruments\Elements Kepler',
          r'HKCU\SOFTWARE\Native Instruments\Elements Kepler ',
        ]),
      );
      final payloads = platform.removePayloadsForTesting(library);
      expect(
        payloads.map((item) => item['regKey']),
        containsAll(<String>['Elements Kepler', 'Elements Kepler ']),
      );

      await expectLater(
        platform.removeLibrary(library),
        throwsA(
          isA<PlatformException>().having(
            (e) => e.code,
            'code',
            'kontakt_running',
          ),
        ),
      );
      kontaktRunning = false;
    },
  );
}

String _source(String path) =>
    File(path).readAsStringSync().replaceAll('\r\n', '\n');
