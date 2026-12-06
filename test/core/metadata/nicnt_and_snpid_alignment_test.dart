import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kontakt_library_manager/core/metadata/native_access_catalog.dart';
import 'package:kontakt_library_manager/core/metadata/nicnt_container.dart';
import 'package:kontakt_library_manager/core/metadata/product_hints_parser.dart';
import 'package:kontakt_library_manager/core/models/kontakt_library.dart';
import 'package:kontakt_library_manager/features/libraries/library_inventory_controller.dart';
import 'package:kontakt_library_manager/features/mutations/library_candidate_scanner.dart';
import 'package:kontakt_library_manager/platform/kontakt_platform.dart';
import 'package:kontakt_library_manager/core/models/kontakt_mutation.dart';

void main() {
  const catalogXml = '''
<ProductHints>
  <Product>
    <Name>Sultan Drums</Name>
    <RegKey>Sultan Drums</RegKey>
    <SNPID>P65</SNPID>
    <Type>Content</Type>
    <Company>Sonokinetic BV</Company>
    <Relevance><Application>Kontakt</Application></Relevance>
  </Product>
  <Product>
    <Name>Sultan Strings</Name>
    <RegKey>Sultan Strings</RegKey>
    <SNPID>P66</SNPID>
    <Type>Content</Type>
    <Company>Sonokinetic BV</Company>
    <Relevance><Application>Kontakt</Application></Relevance>
  </Product>
  <Product>
    <Name>Kemence</Name>
    <RegKey>Kemence</RegKey>
    <SNPID>P67</SNPID>
    <Type>Content</Type>
    <Company>Sonokinetic</Company>
    <Relevance><Application>Kontakt</Application></Relevance>
  </Product>
  <Product>
    <Name>Noire</Name>
    <RegKey>Noire</RegKey>
    <SNPID>K07</SNPID>
    <Type>Content</Type>
    <Company>Native Instruments GmbH</Company>
    <Relevance><Application>Kontakt</Application></Relevance>
  </Product>
  <Product>
    <Name>Guitar Rig 3</Name>
    <RegKey>Guitar Rig 3</RegKey>
    <SNPID>174175</SNPID>
    <Type>App</Type>
  </Product>
</ProductHints>
''';

  test(
    'discovers all 7 heterogeneous Kontakt libraries and aligns SNPIDs with NativeAccess.xml',
    () async {
      final root = await Directory.systemTemp.createTemp('klm-seven-libs-');
      addTearDown(() => root.delete(recursive: true));
      final catalog = NativeAccessCatalog.parse(catalogXml);
      const scanner = LibraryCandidateScanner();

      // 1. Official library with wrong custom SNPID (175 -> P65) inside a binary NICNT monolith.
      final lib1 = await Directory('${root.path}/01 Sultan Drums').create();
      final lib1OriginalNicnt = NicntContainer.buildMonolith(
        productHintsXml: ProductHintsParser.buildCanonicalXml(
          name: 'Sultan Drums',
          regKey: 'Sultan Drums',
          snpid: '175',
        ),
        wallpaperPngBytes: Uint8List.fromList(<int>[137, 80, 78, 71, 1, 2, 3]),
      );
      await File(
        '${lib1.path}/Sultan Drums.nicnt',
      ).writeAsBytes(lib1OriginalNicnt);

      // 2. Official library with wrong custom SNPID (174 -> P66).
      final lib2 = await Directory('${root.path}/02 Sultan Strings').create();
      await File('${lib2.path}/Sultan Strings.nicnt').writeAsString('''
<ProductHints><Product>
  <Name>Sultan Strings</Name><RegKey>Sultan Strings</RegKey><SNPID>174</SNPID>
  <Type>Content</Type><PoweredBy>Kontakt</PoweredBy>
</Product></ProductHints>
''');

      // 3. Minimal custom .nicnt omitting <Type>, <PoweredBy>, and <Application>,
      //    and colliding with another NativeAccess.xml library SNPID (K07 = Noire).
      final lib3 = await Directory('${root.path}/03 Custom Minimal').create();
      await File('${lib3.path}/Custom Minimal.nicnt').writeAsString('''
<ProductHints><Product>
  <Name>Custom Minimal</Name><RegKey>Custom Minimal</RegKey><SNPID>K07</SNPID>
</Product></ProductHints>
''');

      // 4. Custom .nicnt with unescaped '&' in Name and duplicate SNPID '111'.
      final lib4 = await Directory(
        '${root.path}/04 Tigris & Euphrates',
      ).create();
      await File('${lib4.path}/Tigris.nicnt').writeAsString('''
<ProductHints><Product>
  <Name>Tigris & Euphrates</Name><RegKey>Tigris & Euphrates</RegKey><SNPID>111</SNPID>
  <Type>3rdparty</Type>
</Product></ProductHints>
''');

      // 5. Legacy *_info.nkc container with UTF-16LE XML and colliding SNPID '111'.
      final lib5 = await Directory('${root.path}/05 Legacy Info NKC').create();
      const lib5Xml = '''
<ProductHints><Product>
  <Name>Legacy Info NKC</Name><RegKey>Legacy Info NKC</RegKey><SNPID>111</SNPID>
  <Type>Content</Type>
</Product></ProductHints>
''';
      final utf16Bytes = Uint8List(lib5Xml.length * 2);
      for (var i = 0; i < lib5Xml.length; i++) {
        final unit = lib5Xml.codeUnitAt(i);
        utf16Bytes[i * 2] = unit & 0xff;
        utf16Bytes[i * 2 + 1] = (unit >> 8) & 0xff;
      }
      await File('${lib5.path}/Legacy_info.nkc').writeAsBytes(utf16Bytes);

      // 6. Open-Kontakt ("KONTAKT ONLY") folder WITHOUT .nicnt that matches
      //    Vendor + Name in NativeAccess.xml (Sonokinetic - Kemence -> Kemence / P67).
      final lib6 = await Directory(
        '${root.path}/06 Sonokinetic - Kemence KONTAKT ONLY',
      ).create();
      final lib6Inst = await Directory('${lib6.path}/Instruments').create();
      await File('${lib6Inst.path}/Kemence.nki').writeAsString('patch');
      await File(
        '${lib6.path}/Wallpaper.png',
      ).writeAsBytes(const <int>[137, 80, 78, 71, 9, 9]);

      // 7. Pure custom Open-Kontakt folder WITHOUT .nicnt and not in NativeAccess.xml.
      final lib7 = await Directory(
        '${root.path}/07 Hurdy Gurdy KONTAKT',
      ).create();
      await File('${lib7.path}/Hurdy Gurdy.nki').writeAsString('patch');

      final scan = await scanner.scanDirectories(<String>[
        root.path,
      ], catalog: catalog);

      expect(scan.candidates, hasLength(7));
      expect(scan.skipped, isEmpty);

      final byName = {
        for (final candidate in scan.candidates)
          candidate.metadata.name: candidate,
      };
      expect(
        byName.keys,
        containsAll(<String>[
          'Sultan Drums',
          'Sultan Strings',
          'Custom Minimal',
          'Tigris & Euphrates',
          'Legacy Info NKC',
          'Kemence',
          'Hurdy Gurdy',
        ]),
      );

      expect(byName['Sultan Drums']!.metadata.snpid, 'P65');
      expect(byName['Sultan Drums']!.patchExistingNicnt, isTrue);
      expect(byName['Sultan Strings']!.metadata.snpid, 'P66');
      expect(byName['Kemence']!.metadata.snpid, 'P67');
      expect(byName['Kemence']!.synthesizedNicnt, isTrue);
      // Vendor SNPIDs are what the instruments refer to: they are never
      // reassigned silently, even when they collide with the catalog or with
      // each other. The inventory reports such conflicts; only the explicit
      // "Align SNPID" action changes them.
      expect(byName['Custom Minimal']!.metadata.snpid, 'K07');
      expect(byName['Custom Minimal']!.patchExistingNicnt, isFalse);
      expect(byName['Tigris & Euphrates']!.metadata.snpid, '111');
      expect(byName['Legacy Info NKC']!.metadata.snpid, '111');

      // Generated SNPIDs (synthesized NICNTs) stay distinct and free.
      expect(
        catalog.isSnpidReserved(byName['Hurdy Gurdy']!.metadata.snpid),
        isFalse,
      );
      final snpids = scan.candidates
          .map((c) => c.metadata.snpid.toLowerCase())
          .toSet();
      expect(snpids, hasLength(6));

      // Materializing on disk patches binary NICNT in-place (preserving exact
      // byte size & TOC trailer) and generates real NICNT monoliths for #6 & #7.
      for (final candidate in scan.candidates) {
        await NicntContainer.materializeCandidateOnDisk(candidate);
      }

      final patchedLib1Bytes = await File(
        '${lib1.path}/Sultan Drums.nicnt',
      ).readAsBytes();
      expect(patchedLib1Bytes.length, lib1OriginalNicnt.length);
      expect(
        patchedLib1Bytes.sublist(NicntContainer.mtdPartitionSize),
        equals(lib1OriginalNicnt.sublist(NicntContainer.mtdPartitionSize)),
      );
      expect(
        const ProductHintsParser().parseBytes(patchedLib1Bytes).snpid,
        'P65',
      );
      // The vendor original is kept before any identity patch.
      final backup = File('${lib1.path}/Sultan Drums.nicnt.klm-backup');
      expect(await backup.readAsBytes(), equals(lib1OriginalNicnt));
      // Synthesized NICNTs have no original, so no backup is written.
      expect(
        await File('${lib6.path}/Kemence.nicnt.klm-backup').exists(),
        isFalse,
      );

      // A repeated patch never overwrites the original backup.
      final sultanDrums = scan.candidates.firstWhere(
        (c) => c.metadata.name == 'Sultan Drums',
      );
      await NicntContainer.materializeCandidateOnDisk(sultanDrums);
      expect(await backup.readAsBytes(), equals(lib1OriginalNicnt));

      final generatedKemence = File('${lib6.path}/Kemence.nicnt');
      expect(await generatedKemence.exists(), isTrue);
      final kemenceBytes = await generatedKemence.readAsBytes();
      expect(
        ascii.decode(kemenceBytes.sublist(0, 16)),
        NicntContainer.mtdMagic,
      );
      final kemenceMeta = const ProductHintsParser().parseBytes(kemenceBytes);
      expect(kemenceMeta.name, 'Kemence');
      expect(kemenceMeta.snpid, 'P67');
    },
  );

  test('EDM Drumstep  Vol. 1: adding keeps the vendor name and SNPID 301 even '
      'when 301 is reserved elsewhere, and never patches the NICNT', () async {
    final dir = await Directory.systemTemp.createTemp('klm-edm-');
    addTearDown(() => dir.delete(recursive: true));
    final original = NicntContainer.buildMonolith(
      productHintsXml: ProductHintsParser.buildCanonicalXml(
        name: 'EDM Drumstep  Vol. 1',
        regKey: 'EDM Drumstep  Vol. 1',
        snpid: '301',
      ),
      wallpaperPngBytes: Uint8List.fromList(<int>[137, 80, 78, 71, 5]),
    );
    final nicnt = File('${dir.path}/EDM Drumstep  Vol. 1.nicnt');
    await nicnt.writeAsBytes(original);
    await Directory('${dir.path}/Instruments').create();
    await File('${dir.path}/Instruments/Kit.nki').writeAsString('patch');

    final catalog = NativeAccessCatalog.parse('''
<ProductHints>
  <Product>
    <Name>Other Product</Name><RegKey>Other Product</RegKey>
    <SNPID>301</SNPID><Type>Content</Type>
    <Relevance><Application>Kontakt</Application></Relevance>
  </Product>
</ProductHints>
''');
    final candidates = await const LibraryCandidateScanner().scanDirectory(
      dir.path,
      catalog: catalog,
      existingLibraries: const <KontaktLibrary>[
        KontaktLibrary(id: 'x', name: 'Another Lib', snpid: '301'),
      ],
    );

    final candidate = candidates.single;
    expect(candidate.metadata.name, 'EDM Drumstep  Vol. 1');
    expect(candidate.metadata.regKey, 'EDM Drumstep  Vol. 1');
    expect(candidate.metadata.snpid, '301');
    expect(candidate.patchExistingNicnt, isFalse);
    expect(candidate.toUpsertRequest()['snpid'], '301');

    await NicntContainer.materializeCandidateOnDisk(candidate);
    expect(await nicnt.readAsBytes(), equals(original));
    expect(await File('${nicnt.path}.klm-backup').exists(), isFalse);
  });

  test(
    'alignLibrarySnpids fixes installed libraries conflicting with NativeAccess.xml',
    () async {
      final dir = await Directory.systemTemp.createTemp('klm-align-installed-');
      addTearDown(() => dir.delete(recursive: true));
      await File('${dir.path}/Sultan Strings.nicnt').writeAsString('''
<ProductHints><Product>
  <Name>Sultan Strings</Name><RegKey>Sultan Strings</RegKey><SNPID>174</SNPID>
  <Type>Content</Type><PoweredBy>Kontakt</PoweredBy>
</Product></ProductHints>
''');

      final platform = _AlignTestPlatform(
        catalog: NativeAccessCatalog.parse(catalogXml),
        libraries: <KontaktLibrary>[
          KontaktLibrary(
            id: 'sultan-strings',
            name: 'Sultan Strings',
            regKey: 'Sultan Strings',
            snpid: '174',
            catalogSnpid: 'P66',
            contentPath: dir.path,
            sources: const {
              RegistrationSource.serviceCenter,
              RegistrationSource.windowsRegistry,
            },
            issues: const [
              LibraryIssue(
                code: 'catalog_snpid_mismatch',
                message: 'SNPID mismatch',
                severity: IssueSeverity.warning,
              ),
            ],
          ),
        ],
      );
      final controller = LibraryInventoryController(platform);
      addTearDown(controller.dispose);
      await controller.refresh();

      await controller.alignLibrarySnpids(controller.visibleLibraries);

      expect(platform.upserted, hasLength(1));
      expect(platform.upserted.single.metadata.snpid, 'P66');
    },
  );
}

class _AlignTestPlatform implements KontaktPlatform {
  _AlignTestPlatform({required this.catalog, required this.libraries});

  final NativeAccessCatalog catalog;
  List<KontaktLibrary> libraries;
  final List<KontaktLibraryCandidate> upserted = <KontaktLibraryCandidate>[];

  @override
  PlatformCapabilities get capabilities => const PlatformCapabilities(
    platformName: 'Windows',
    canReadInventory: true,
    privilegedMutationsAvailable: true,
    registryLayoutVerified: true,
    canManageClassicOrder: true,
  );

  @override
  Future<NativeAccessCatalog?> loadNativeAccessCatalog() async => catalog;

  @override
  Future<InventorySnapshot> scanLibraries() async => InventorySnapshot(
    libraries: libraries,
    diagnostics: const [],
    scannedAt: DateTime(2026),
  );

  @override
  Future<PrivilegedHelperStatus> privilegedHelperStatus() async =>
      PrivilegedHelperStatus.enabled;

  @override
  Future<PrivilegedHelperStatus> enablePrivilegedHelper() async =>
      PrivilegedHelperStatus.enabled;

  @override
  Future<void> revealInFileManager(String path) async {}

  @override
  Future<void> saveClassicLibraryOrder(List<KontaktLibrary> values) async {}

  @override
  Future<LibraryCandidateScanResult> chooseLibraryCandidates({
    required bool allowMultiple,
  }) async => LibraryCandidateScanResult.empty;

  @override
  Future<List<KontaktLibraryCandidate>> scanLibraryCandidatesAt(
    String directoryPath,
  ) async => const LibraryCandidateScanner().scanDirectory(
    directoryPath,
    catalog: catalog,
  );

  @override
  Future<String?> chooseContentDirectory() async => null;

  @override
  Future<KontaktMutationResult> upsertLibrary(
    KontaktLibraryCandidate candidate,
  ) async {
    upserted.add(candidate);
    return KontaktMutationResult(
      operation: KontaktMutationType.upsert,
      libraryName: candidate.metadata.name,
      changedPaths: const [],
    );
  }

  @override
  Future<List<KontaktMutationResult>> upsertLibraries(
    List<KontaktLibraryCandidate> candidates,
  ) async {
    upserted.addAll(candidates);
    return [
      for (final candidate in candidates)
        KontaktMutationResult(
          operation: KontaktMutationType.upsert,
          libraryName: candidate.metadata.name,
          changedPaths: const [],
        ),
    ];
  }

  @override
  Future<KontaktMutationResult> relocateLibrary(
    KontaktLibrary library,
    String contentPath,
  ) async => KontaktMutationResult(
    operation: KontaktMutationType.relocate,
    libraryName: library.name,
    changedPaths: const [],
  );

  @override
  Future<KontaktMutationResult> removeLibrary(KontaktLibrary library) async =>
      KontaktMutationResult(
        operation: KontaktMutationType.remove,
        libraryName: library.name,
        changedPaths: const [],
      );

  @override
  Future<List<KontaktMutationResult>> removeLibraries(
    List<KontaktLibrary> values,
  ) async => const [];
}
