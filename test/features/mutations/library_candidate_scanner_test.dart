import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kontakt_library_manager/core/models/kontakt_mutation.dart';
import 'package:kontakt_library_manager/features/mutations/library_candidate_scanner.dart';

void main() {
  const scanner = LibraryCandidateScanner();

  test('prefers NICNT metadata and builds a validated candidate', () async {
    final directory = await Directory.systemTemp.createTemp('klm-candidate-');
    addTearDown(() => directory.delete(recursive: true));
    await File('${directory.path}/Library.nicnt').writeAsString(
      _productHints(name: 'Test Library', regKey: 'Test Library', snpid: 'za6'),
    );
    await File('${directory.path}/Ignored_info.nkx').writeAsString(
      _productHints(name: 'Ignored', regKey: 'Ignored', snpid: 'DEF'),
    );

    final candidates = await scanner.scanDirectory(directory.path);

    expect(candidates, hasLength(1));
    expect(candidates.single.metadata.name, 'Test Library');
    expect(candidates.single.metadata.snpid, 'za6');
    expect(candidates.single.metadataPath, endsWith('Library.nicnt'));
    expect(candidates.single.productHintsXml, contains('<ProductHints>'));
    expect(candidates.single.productHintsXml, contains('<SNPID>za6</SNPID>'));
    expect(candidates.single.toUpsertRequest()['snpid'], 'za6');
    expect(candidates.single.toUpsertRequest().keys, isNot(contains('target')));
  });

  test('keeps double spaces of the vendor identity exactly', () async {
    final directory = await Directory.systemTemp.createTemp('klm-spacing-');
    addTearDown(() => directory.delete(recursive: true));
    await File('${directory.path}/EDM Drumstep  Vol. 1.nicnt').writeAsString(
      _productHints(
        name: 'EDM Drumstep  Vol. 1',
        regKey: 'EDM Drumstep  Vol. 1',
        snpid: '2d3',
      ),
    );

    final candidate = (await scanner.scanDirectory(directory.path)).single;

    expect(candidate.metadata.name, 'EDM Drumstep  Vol. 1');
    expect(candidate.metadata.regKey, 'EDM Drumstep  Vol. 1');
    expect(candidate.metadata.snpid, '2d3');
    expect(candidate.patchExistingNicnt, isFalse);
    expect(
      candidate.productHintsXml,
      contains('<RegKey>EDM Drumstep  Vol. 1</RegKey>'),
    );
    expect(candidate.toUpsertRequest()['regKey'], 'EDM Drumstep  Vol. 1');
  });

  test(
    'readKontaktLibraryMetadata returns null for non-Kontakt folders',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'klm-meta-empty-',
      );
      addTearDown(() => directory.delete(recursive: true));

      expect(await scanner.readKontaktLibraryMetadata(directory.path), isNull);
    },
  );

  test('readKontaktLibraryMetadata extracts Kontakt ProductHints', () async {
    final directory = await Directory.systemTemp.createTemp('klm-meta-ok-');
    addTearDown(() => directory.delete(recursive: true));
    await File(
      '${directory.path}/Library.nicnt',
    ).writeAsString(_productHints(name: 'Mint', regKey: 'Mint', snpid: 'K54'));

    final metadata = await scanner.readKontaktLibraryMetadata(directory.path);

    expect(metadata?.name, 'Mint');
    expect(metadata?.snpid, 'K54');
    expect(metadata?.isKontaktLibraryMetadata, isTrue);
  });

  test('rejects a folder without Kontakt metadata', () async {
    final directory = await Directory.systemTemp.createTemp('klm-empty-');
    addTearDown(() => directory.delete(recursive: true));

    expect(
      () => scanner.scanDirectory(directory.path),
      throwsA(isA<LibraryCandidateException>()),
    );
  });

  test('rejects Reaktor content even when it uses ProductHints', () async {
    final directory = await Directory.systemTemp.createTemp('klm-reaktor-');
    addTearDown(() => directory.delete(recursive: true));
    await File('${directory.path}/Reaktor.nicnt').writeAsString('''
<ProductHints><Product>
  <Name>Reaktor Library</Name><RegKey>Reaktor Library</RegKey><SNPID>R01</SNPID>
  <Type>Content</Type><PoweredBy>Reaktor</PoweredBy>
  <Relevance><Application>Reaktor</Application></Relevance>
</Product></ProductHints>
''');

    expect(
      () => scanner.scanDirectory(directory.path),
      throwsA(isA<LibraryCandidateException>()),
    );
  });

  test(
    'accepts Kontakt libraries powered by another Native Instruments app',
    () async {
      final directory = await Directory.systemTemp.createTemp('klm-maschine-');
      addTearDown(() => directory.delete(recursive: true));
      await File('${directory.path}/Noire.nicnt').writeAsString('''
<ProductHints spec="1.0.16"><Product version="1">
  <Name>Noire</Name><Type>Content</Type>
  <Relevance><Application minVersion="5.6.8.0">kontakt</Application></Relevance>
  <PoweredBy>Maschine</PoweredBy><SNPID>K07</SNPID><RegKey>Noire</RegKey>
  <Icon>kontakt</Icon>
</Product></ProductHints>
''');

      final candidates = await scanner.scanDirectory(directory.path);

      expect(candidates.single.metadata.name, 'Noire');
      expect(candidates.single.metadata.applications, contains('kontakt'));
    },
  );

  test('rejects unsafe names before creating a mutation request', () async {
    final directory = await Directory.systemTemp.createTemp('klm-unsafe-');
    addTearDown(() => directory.delete(recursive: true));
    await File('${directory.path}/Unsafe.nicnt').writeAsString(
      _productHints(name: '../Escape', regKey: 'Escape', snpid: 'ABC'),
    );

    expect(() => scanner.scanDirectory(directory.path), throwsA(anything));
  });

  test('rejects duplicate identities in a batch', () async {
    final first = await Directory.systemTemp.createTemp('klm-batch-a-');
    final second = await Directory.systemTemp.createTemp('klm-batch-b-');
    addTearDown(() => first.delete(recursive: true));
    addTearDown(() => second.delete(recursive: true));
    final xml = _productHints(
      name: 'Duplicate',
      regKey: 'Duplicate',
      snpid: 'ABC',
    );
    await File('${first.path}/First.nicnt').writeAsString(xml);
    await File('${second.path}/Second.nicnt').writeAsString(xml);

    LibraryCandidateException? caught;
    try {
      await scanner.scanDirectories([first.path, second.path]);
    } on LibraryCandidateException catch (error) {
      caught = error;
    }

    expect(caught, isNotNull, reason: 'duplicate batch must be rejected');
    final exception = caught!;
    expect(
      exception.message,
      'The selection contains duplicate RegKey or SNPID values.',
    );
    expect(exception.conflictField, 'RegKey');
    expect(exception.conflictValue, 'Duplicate');
    expect(
      exception.conflictingPaths,
      unorderedEquals([
        await first.resolveSymbolicLinks(),
        await second.resolveSymbolicLinks(),
      ]),
    );
  });

  test(
    'skips folders without metadata and installs the rest of a batch',
    () async {
      final library = await Directory.systemTemp.createTemp('klm-batch-ok-');
      final empty = await Directory.systemTemp.createTemp('klm-batch-empty-');
      addTearDown(() => library.delete(recursive: true));
      addTearDown(() => empty.delete(recursive: true));
      await File('${library.path}/Piano.nicnt').writeAsString(
        _productHints(name: 'Piano', regKey: 'Piano', snpid: 'p01'),
      );

      final result = await scanner.scanDirectories([library.path, empty.path]);

      expect(result.candidates, hasLength(1));
      expect(result.candidates.single.metadata.name, 'Piano');
      expect(result.skipped, hasLength(1));
      expect(result.skipped.single.path, empty.path);
      expect(
        result.skipped.single.reason,
        LibraryCandidateSkipReason.missingMetadata,
      );
    },
  );

  test('discovers nested libraries under a parent folder', () async {
    final root = await Directory.systemTemp.createTemp('klm-nested-');
    addTearDown(() => root.delete(recursive: true));
    final first = await Directory('${root.path}/First').create();
    final second = await Directory(
      '${root.path}/Vendor/Second',
    ).create(recursive: true);
    await Directory('${root.path}/Samples').create();
    await File('${first.path}/First.nicnt').writeAsString(
      _productHints(name: 'First', regKey: 'First', snpid: 'n01'),
    );
    await File('${second.path}/Second.nicnt').writeAsString(
      _productHints(name: 'Second', regKey: 'Second', snpid: 'n02'),
    );

    final result = await scanner.scanDirectories([root.path]);

    expect(
      result.candidates.map((candidate) => candidate.metadata.name).toSet(),
      {'First', 'Second'},
    );
    expect(result.skipped, isEmpty);
  });

  test('points ContentDir at the library root when NICNT is nested', () async {
    final library = await Directory.systemTemp.createTemp('klm-content-root-');
    addTearDown(() => library.delete(recursive: true));
    await Directory('${library.path}/Instruments').create();
    final docs = await Directory('${library.path}/Documentation').create();
    await File('${docs.path}/Nested.nicnt').writeAsString(
      _productHints(name: 'Nested', regKey: 'Nested', snpid: 'n03'),
    );

    final candidates = await scanner.scanDirectory(docs.path);

    expect(candidates.single.contentPath, await library.resolveSymbolicLinks());
  });

  test(
    'keeps ContentDir on the metadata folder when it already has content',
    () async {
      final library = await Directory.systemTemp.createTemp(
        'klm-content-keep-',
      );
      addTearDown(() => library.delete(recursive: true));
      await Directory('${library.path}/Instruments').create();
      await File('${library.path}/Library.nicnt').writeAsString(
        _productHints(name: 'Root Lib', regKey: 'Root Lib', snpid: 'n04'),
      );

      final candidates = await scanner.scanDirectory(library.path);

      expect(
        candidates.single.contentPath,
        await library.resolveSymbolicLinks(),
      );
    },
  );

  group('multi-instrument libraries keep a single root NICNT', () {
    Future<Directory> tempRoot(String prefix) async {
      final root = await Directory.systemTemp.createTemp(prefix);
      addTearDown(() => root.delete(recursive: true));
      return root;
    }

    Future<void> instrumentFolder(String path, String patch) async {
      await Directory(path).create(recursive: true);
      await File('$path/$patch.nki').writeAsString('patch');
    }

    test(
      'bare libraries with Instruments + Samples in a vendor folder each get '
      'their own root NICNT, never one in the vendor folder',
      () async {
        final root = await tempRoot('klm-bare-vendor-');
        for (final lib in const ['Lib A', 'Lib B']) {
          await instrumentFolder('${root.path}/Vendor/$lib/Instruments', lib);
          await Directory(
            '${root.path}/Vendor/$lib/Samples',
          ).create(recursive: true);
        }
        for (final pick in [root.path, '${root.path}/Vendor']) {
          final result = await scanner.scanDirectories([pick]);
          expect(result.candidates.every((c) => c.synthesizedNicnt), isTrue);
          expect(result.candidates.map((c) => c.metadata.name).toSet(), {
            'Lib A',
            'Lib B',
          });
          for (final c in result.candidates) {
            expect(c.contentPath.split(RegExp(r'[\\/]')).last, c.metadata.name);
          }
        }
      },
    );

    test(
      'a root with only *_info.nkx gets a root NICNT from its metadata',
      () async {
        final root = await tempRoot('klm-info-only-');
        final library = '${root.path}/Info Lib';
        await instrumentFolder('$library/Instruments', 'Patch');
        await File('$library/Info Lib_info.nkx').writeAsString(
          _productHints(name: 'Info Lib', regKey: 'Info Lib', snpid: 'q7k'),
        );
        final candidates = await scanner.scanDirectory(library);
        expect(candidates, hasLength(1));
        final candidate = candidates.single;
        expect(candidate.createRootNicnt, isTrue);
        expect(candidate.synthesizedNicnt, isFalse);
        expect(candidate.metadata.snpid, 'q7k');
        expect(candidate.metadataPath, endsWith('Info Lib_info.nkx'));
      },
    );

    test(
      'a root NICNT next to _info.nkx never asks for another NICNT',
      () async {
        final root = await tempRoot('klm-info-and-nicnt-');
        final library = '${root.path}/Both';
        await instrumentFolder('$library/Instruments', 'Patch');
        final xml = _productHints(name: 'Both', regKey: 'Both', snpid: 'q7m');
        await File('$library/Both.nicnt').writeAsString(xml);
        await File('$library/Both_info.nkx').writeAsString(xml);
        final candidates = await scanner.scanDirectory(library);
        expect(candidates.single.createRootNicnt, isFalse);
      },
    );

    test(
      'a wallpaper root with a stray NICNT in one instrument folder gets the '
      'single root NICNT and no nested ones',
      () async {
        final root = await tempRoot('klm-stray-nested-');
        final library = '${root.path}/Kit Library';
        await File('$library/wallpaper.png').create(recursive: true);
        await instrumentFolder('$library/Kit 1/Instruments', 'Kit 1');
        await File('$library/Kit 1/Kit 1.nicnt').writeAsString(
          _productHints(name: 'Kit 1', regKey: 'Kit 1', snpid: 'q7n'),
        );
        await instrumentFolder('$library/Kit 2/Instruments', 'Kit 2');
        await Directory('$library/Kit 2/Samples').create(recursive: true);

        final result = await scanner.scanDirectories([library]);
        expect(result.candidates, hasLength(1));
        expect(result.candidates.single.synthesizedNicnt, isTrue);
        expect(result.candidates.single.metadata.name, 'Kit Library');
        expect(
          File(result.candidates.single.metadataPath).parent.path,
          result.candidates.single.contentPath,
        );
      },
    );

    // Vir2 (G:\\Lib_OK!\\Vir2): Kontakt 4-era roots carry a
    // <Name>_info.nkc + <Name>_info.nkx pair and no NICNT.
    Future<String> legacyRoot(
      Directory root,
      String folder,
      String stem,
    ) async {
      final library = '${root.path}/Vir2/$folder';
      await instrumentFolder('$library/Instruments/Core', stem);
      await Directory('$library/Samples').create(recursive: true);
      await Directory('$library/Documentation').create(recursive: true);
      return library;
    }

    test(
      'unreadable legacy _info.nkc/_info.nkx pairs still give one root NICNT '
      'per library named after the info file',
      () async {
        final root = await tempRoot('klm-vir2-binary-');
        final noise = List<int>.generate(4000, (i) => (i * 37) % 256);
        const libs = {
          'Mojo Horn Section': 'Mojo',
          'Vir2 Instruments - Acoustic Legends HD': 'Acoustic Legends HD',
          'Vir2 Instruments - VI.ONE': 'VI.ONE',
        };
        for (final entry in libs.entries) {
          final library = await legacyRoot(root, entry.key, entry.value);
          for (final ext in const ['nkc', 'nkx']) {
            await File('$library/${entry.value}_info.$ext').writeAsBytes(noise);
          }
        }
        final studio =
            '${root.path}/Vir2/Vir2 Instruments - Studio Kit Builder';
        await instrumentFolder('$studio/Instruments', 'Kit');
        await File('$studio/Studio Kit Builder.nicnt').writeAsString(
          _productHints(
            name: 'Studio Kit Builder',
            regKey: 'Studio Kit Builder',
            snpid: 'q8a',
          ),
        );

        final result = await scanner.scanDirectories(['${root.path}/Vir2']);
        expect(result.skipped, isEmpty);
        final byName = {for (final c in result.candidates) c.metadata.name: c};
        expect(byName.keys.toSet(), {
          'Mojo',
          'Acoustic Legends HD',
          'VI.ONE',
          'Studio Kit Builder',
        });
        for (final entry in libs.entries) {
          final candidate = byName[entry.value]!;
          expect(candidate.synthesizedNicnt, isTrue);
          expect(candidate.contentPath.split(RegExp(r'[\\/]')).last, entry.key);
          expect(
            File(candidate.metadataPath).parent.path,
            candidate.contentPath,
          );
        }
        expect(byName['Studio Kit Builder']!.synthesizedNicnt, isFalse);
      },
    );

    test('a readable legacy _info.nkc/_info.nkx pair is one library that gets '
        'its root NICNT', () async {
      final root = await tempRoot('klm-vir2-xml-');
      final library = await legacyRoot(root, 'Mojo Horn Section', 'Mojo');
      final xml = _productHints(name: 'Mojo', regKey: 'Mojo', snpid: 'q8b');
      await File('$library/Mojo_info.nkc').writeAsString(xml);
      await File('$library/Mojo_info.nkx').writeAsString(xml);

      final candidates = await scanner.scanDirectory(library);
      expect(candidates, hasLength(1));
      expect(candidates.single.createRootNicnt, isTrue);
      expect(candidates.single.metadata.snpid, 'q8b');
      expect(candidates.single.metadataPath, endsWith('Mojo_info.nkx'));
    });

    test('never descends into a library that has a root NICNT', () async {
      final root = await tempRoot('klm-multi-root-');
      final library = '${root.path}/Studio Kit Builder';
      await Directory(library).create();
      await File('$library/Studio Kit Builder.nicnt').writeAsString(
        _productHints(name: 'Studio Kit', regKey: 'Studio Kit', snpid: 'v01'),
      );
      await instrumentFolder('$library/Kit Rock', 'Rock');
      await instrumentFolder('$library/Kit Jazz', 'Jazz');

      final result = await scanner.scanDirectories([root.path]);

      expect(result.candidates, hasLength(1));
      expect(result.candidates.single.metadata.name, 'Studio Kit');
      expect(result.candidates.single.synthesizedNicnt, isFalse);
      expect(
        result.candidates.single.metadataPath,
        endsWith('Studio Kit Builder.nicnt'),
      );
    });

    test('an unreadable root NICNT still blocks nested NICNTs', () async {
      final root = await tempRoot('klm-multi-invalid-');
      final library = '${root.path}/Broken Lib';
      await Directory(library).create();
      await File('$library/Broken Lib.nicnt').writeAsString('not metadata');
      await instrumentFolder('$library/Kit A', 'A');
      await instrumentFolder('$library/Kit B', 'B');

      await expectLater(
        scanner.scanDirectories([root.path]),
        throwsA(isA<LibraryCandidateException>()),
      );
    });

    test(
      'selecting an instrument folder resolves to the library root',
      () async {
        final root = await tempRoot('klm-multi-pick-');
        await File('${root.path}/Root.nicnt').writeAsString(
          _productHints(name: 'Root Lib', regKey: 'Root Lib', snpid: 'v02'),
        );
        await instrumentFolder('${root.path}/Kit A', 'A');

        final batch = await scanner.scanDirectories(['${root.path}/Kit A']);
        expect(batch.candidates.single.metadata.name, 'Root Lib');
        expect(batch.candidates.single.synthesizedNicnt, isFalse);

        await expectLater(
          scanner.scanDirectory('${root.path}/Kit A'),
          throwsA(isA<LibraryInsideAnotherLibrary>()),
        );
      },
    );

    test(
      'a library without NICNT gets one root NICNT for all instruments',
      () async {
        final root = await tempRoot('klm-multi-synth-');
        final library = '${root.path}/Drum Kits';
        await Directory('$library/Samples').create(recursive: true);
        await instrumentFolder('$library/Kit A', 'A');
        await instrumentFolder('$library/Kit B', 'B');

        final result = await scanner.scanDirectories([root.path]);

        expect(result.candidates, hasLength(1));
        final candidate = result.candidates.single;
        expect(candidate.synthesizedNicnt, isTrue);
        expect(candidate.metadata.name, 'Drum Kits');
        expect(
          candidate.metadataPath,
          '${await Directory(library).resolveSymbolicLinks()}'
          '${Platform.pathSeparator}Drum Kits.nicnt',
        );
      },
    );

    test('groups bare instrument folders next to real libraries', () async {
      final root = await tempRoot('klm-multi-group-');
      final existing = '${root.path}/Existing';
      await Directory(existing).create();
      await File('$existing/Existing.nicnt').writeAsString(
        _productHints(name: 'Existing', regKey: 'Existing', snpid: 'v03'),
      );
      await instrumentFolder('${root.path}/Orchestra/Strings', 'Violins');
      await instrumentFolder('${root.path}/Orchestra/Brass', 'Horns');

      final result = await scanner.scanDirectories([root.path]);

      expect(result.candidates.map((c) => c.metadata.name).toSet(), {
        'Existing',
        'Orchestra',
      });
      expect(
        result.candidates.where((c) => c.synthesizedNicnt).single.contentPath,
        await Directory('${root.path}/Orchestra').resolveSymbolicLinks(),
      );
    });

    test(
      'scanDirectory on a NICNT-less library returns one root candidate',
      () async {
        final root = await tempRoot('klm-multi-single-');
        await instrumentFolder('${root.path}/Kit A', 'A');
        await instrumentFolder('${root.path}/Kit B', 'B');

        final candidates = await scanner.scanDirectory(root.path);

        expect(candidates, hasLength(1));
        expect(
          candidates.single.contentPath,
          await root.resolveSymbolicLinks(),
        );
      },
    );

    test(
      'separate standard libraries in a vendor folder stay separate',
      () async {
        final root = await tempRoot('klm-multi-vendor-');
        await instrumentFolder(
          '${root.path}/Vendor/Lib One/Instruments',
          'One',
        );
        await instrumentFolder(
          '${root.path}/Vendor/Lib Two/Instruments',
          'Two',
        );
        // Complete products carry root markers (wallpaper, Resources, docs).
        await File(
          '${root.path}/Vendor/Lib One/wallpaper.png',
        ).writeAsBytes([0]);
        await Directory('${root.path}/Vendor/Lib Two/Resources').create();

        final result = await scanner.scanDirectories([root.path]);

        expect(result.candidates.map((c) => c.metadata.name).toSet(), {
          'Lib One',
          'Lib Two',
        });
      },
    );

    // Sonart Audio: three libraries, each with several instrument folders
    // laid out in the ways vendors ship them. Exactly one NICNT per library.
    for (final layout in const ['shared', 'own', 'nested', 'bare']) {
      test('vendor with three multi-instrument libraries ($layout)', () async {
        final root = await tempRoot('klm-sonart-$layout-');
        final other = '${root.path}/Other';
        await Directory(other).create();
        await File('$other/Other.nicnt').writeAsString(
          _productHints(name: 'Other', regKey: 'Other', snpid: 'v09'),
        );
        for (final lib in const ['Lib 1', 'Lib 2', 'Lib 3']) {
          final library = '${root.path}/Sonart Audio/$lib';
          for (final inst in const ['Inst 1', 'Inst 2']) {
            final folder = '$library/$inst';
            switch (layout) {
              case 'shared':
                await instrumentFolder(folder, inst);
                await Directory('$library/Samples').create(recursive: true);
              case 'own':
                await instrumentFolder(folder, inst);
                await Directory('$folder/Samples').create();
              case 'nested':
                // Real Sonart layout: Inst/Instruments/{*.nki, Samples}.
                await instrumentFolder('$folder/Instruments', inst);
                await Directory(
                  '$folder/Instruments/Samples',
                ).create(recursive: true);
              case 'bare':
                await instrumentFolder(folder, inst);
            }
          }
        }

        for (final pick in [root.path, '${root.path}/Sonart Audio']) {
          final result = await scanner.scanDirectories([pick]);
          final synthesized = result.candidates
              .where((c) => c.synthesizedNicnt)
              .toList();
          expect(synthesized.map((c) => c.metadata.name).toSet(), {
            'Lib 1',
            'Lib 2',
            'Lib 3',
          });
          for (final candidate in synthesized) {
            expect(
              File(candidate.metadataPath).parent.path,
              candidate.contentPath,
            );
            expect(
              candidate.contentPath,
              endsWith(
                'Sonart Audio${Platform.pathSeparator}'
                '${candidate.metadata.name}',
              ),
            );
          }
        }

        final single = await scanner.scanDirectory(
          '${root.path}/Sonart Audio/Lib 2',
        );
        expect(single.single.metadata.name, 'Lib 2');
      });
    }
  });

  test('scanDirectories returns empty when the picker is cancelled', () async {
    final result = await scanner.scanDirectories(const []);
    expect(result.candidates, isEmpty);
    expect(result.skipped, isEmpty);
  });
}

String _productHints({
  required String name,
  required String regKey,
  required String snpid,
}) {
  return '''
<ProductHints><Product>
  <Name>$name</Name><RegKey>$regKey</RegKey><SNPID>$snpid</SNPID>
  <Type>Content</Type><PoweredBy>Kontakt</PoweredBy>
  <ProductSpecific><Visibility>3</Visibility></ProductSpecific>
</Product></ProductHints>
''';
}
