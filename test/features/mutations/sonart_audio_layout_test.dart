import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kontakt_library_manager/features/mutations/library_candidate_scanner.dart';

/// Real layout of `G:\Lib_OK!\Sonart Audio` supplied by the user
/// (`dir /s /b`): three libraries, each with a root NICNT and instrument
/// folders below. Jazz Subscription additionally carries three nested NICNTs
/// that must never become libraries of their own.
void main() {
  const scanner = LibraryCandidateScanner();
  final tree = File(
    'test/fixtures/sonart_audio_tree.txt',
  ).readAsLinesSync().where((line) => line.length > 2).toList();

  String productHints(String name) =>
      '''
<ProductHints><Product>
  <Name>$name</Name><RegKey>$name</RegKey><SNPID>${name.hashCode.abs() % 900 + 100}</SNPID>
  <Type>Content</Type><PoweredBy>Kontakt</PoweredBy>
  <ProductSpecific><Visibility>3</Visibility></ProductSpecific>
</Product></ProductHints>
''';

  Future<Directory> build({
    required bool withMetadata,
    bool brokenRootNicnt = false,
  }) async {
    final temp = await Directory.systemTemp.createTemp('klm-sonart-real-');
    addTearDown(() => temp.delete(recursive: true));
    final vendor = Directory('${temp.path}/Sonart Audio');
    for (final line in tree) {
      final kind = line[0];
      final relative = line.substring(2);
      final path = '${vendor.path}/$relative';
      if (kind == 'D') {
        await Directory(path).create(recursive: true);
        continue;
      }
      final lower = relative.toLowerCase();
      final isMetadata =
          lower.endsWith('.nicnt') || lower.endsWith('_info.nkx');
      if (isMetadata && !withMetadata) continue;
      await File(path).parent.create(recursive: true);
      final stem = relative.split('/').last.split('.nicnt').first;
      final isRootNicnt =
          lower.endsWith('.nicnt') &&
          !relative.contains('/', relative.indexOf('/') + 1);
      if (lower.endsWith('.nicnt')) {
        await File(path).writeAsString(
          brokenRootNicnt && isRootNicnt ? 'unreadable' : productHints(stem),
        );
      } else if (lower.endsWith('_info.nkx')) {
        final library = relative.split('/').first;
        await File(path).writeAsString(productHints(library));
      } else {
        await File(path).writeAsString('x');
      }
    }
    return temp;
  }

  const roots = {'Sonart Jazz Subscription', 'Venice.Instruments', 'Virus'};

  Future<void> expectThreeRootLibraries(
    Directory temp, {
    required bool synthesized,
  }) async {
    for (final pick in [temp.path, '${temp.path}/Sonart Audio']) {
      final result = await scanner.scanDirectories([pick]);
      expect(result.candidates, hasLength(3), reason: 'pick=$pick');
      for (final candidate in result.candidates) {
        expect(candidate.synthesizedNicnt, synthesized);
        final libraryFolder = File(candidate.metadataPath).parent;
        expect(libraryFolder.parent.path, endsWith('Sonart Audio'));
        final folderName = libraryFolder.path.split(RegExp(r'[\\/]')).last;
        expect(roots, contains(folderName));
        expect(candidate.contentPath, libraryFolder.resolveSymbolicLinksSync());
      }
    }
  }

  test('three root NICNTs are used; nested Jazz NICNTs are ignored', () async {
    final temp = await build(withMetadata: true);
    await expectThreeRootLibraries(temp, synthesized: false);
    final names = (await scanner.scanDirectories([
      temp.path,
    ])).candidates.map((c) => c.metadata.name).toSet();
    expect(names, isNot(contains('Jazz Kit')));
    expect(names, isNot(contains('Vintage Kit')));
    expect(names, isNot(contains('Vibraphon')));
  });

  test('an unreadable root NICNT falls back to its _info.nkx', () async {
    final temp = await build(withMetadata: true, brokenRootNicnt: true);
    await expectThreeRootLibraries(temp, synthesized: false);
    final result = await scanner.scanDirectories([temp.path]);
    for (final candidate in result.candidates) {
      expect(candidate.metadataPath, endsWith('_info.nkx'));
    }
  });

  test(
    'without metadata, wallpaper roots get one NICNT and none nested',
    () async {
      // Jazz Subscription and Venice carry wallpaper.png at their root, so their
      // instrument folders (even those with Docs/Instruments/Samples) belong to
      // them. Virus has no root marker at all once its NICNT is gone; that case
      // is ambiguous by layout alone and is covered by its real NICNT above.
      final temp = await build(withMetadata: false);
      final result = await scanner.scanDirectories([
        '${temp.path}/Sonart Audio',
      ]);
      final vendor = Directory(
        '${temp.path}/Sonart Audio',
      ).resolveSymbolicLinksSync();
      final paths = result.candidates.map((c) => c.contentPath).toList();
      for (final root in ['Sonart Jazz Subscription', 'Venice.Instruments']) {
        final rootPath = '$vendor${Platform.pathSeparator}$root';
        expect(paths.where((p) => p == rootPath), hasLength(1));
        expect(
          paths.where(
            (p) => p.startsWith('$rootPath${Platform.pathSeparator}'),
          ),
          isEmpty,
        );
      }
    },
  );

  test('picking an instrument folder resolves to its library root', () async {
    final temp = await build(withMetadata: true);
    final vendor = '${temp.path}/Sonart Audio';

    // Adding: any folder inside a library — even one holding a stray nested
    // NICNT — resolves to the outermost root NICNT.
    for (final picked in [
      '$vendor/Virus/Brass/3 French Horn',
      '$vendor/Sonart Jazz Subscription/Vibraphon/Instruments',
      '$vendor/Sonart Jazz Subscription/Drums/Jazz Kit',
    ]) {
      final result = await scanner.scanDirectories([picked]);
      expect(result.candidates, hasLength(1), reason: picked);
      expect(result.candidates.single.synthesizedNicnt, isFalse);
      expect(
        File(result.candidates.single.metadataPath).parent.parent.path,
        endsWith('Sonart Audio'),
        reason: picked,
      );
    }

    // Repair path: an instrument folder is reported as belonging to its
    // root, never handed the root identity and never given its own NICNT.
    await expectLater(
      scanner.scanDirectory('$vendor/Virus/Brass/3 French Horn'),
      throwsA(
        isA<LibraryInsideAnotherLibrary>().having(
          (e) => e.ownerPath,
          'ownerPath',
          endsWith('Virus'),
        ),
      ),
    );
  });
}
