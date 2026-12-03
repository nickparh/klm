import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kontakt_library_manager/core/metadata/native_access_catalog.dart';
import 'package:kontakt_library_manager/core/metadata/nicnt_container.dart';
import 'package:kontakt_library_manager/core/metadata/product_hints_parser.dart';
import 'package:kontakt_library_manager/core/metadata/snpid_aligner.dart';
import 'package:kontakt_library_manager/core/models/kontakt_library.dart';
import 'package:kontakt_library_manager/core/models/kontakt_mutation.dart';
import 'package:kontakt_library_manager/features/mutations/library_candidate_scanner.dart';

void main() {
  const parser = ProductHintsParser();
  const xml =
      '''<ProductHints><Product><Name>Sultan Drums</Name><RegKey>Sultan Drums</RegKey><SNPID>P65</SNPID><Type>Content</Type><PoweredBy>Kontakt</PoweredBy><UPID>vendor-upid</UPID><AuthSystem>RAS3</AuthSystem><ProductSpecific><HU>vendor-hu</HU><JDX>vendor-jdx</JDX></ProductSpecific></Product></ProductHints>''';
  final catalog = NativeAccessCatalog.parse(xml);
  test('incomplete registration is an error and can be repaired', () {
    final lib = catalog.applyTo([
      const KontaktLibrary(
        id: 'sultan',
        name: 'Sultan Drums',
        snpid: 'P65',
        contentPath: 'x',
        sources: {
          RegistrationSource.serviceCenter,
          RegistrationSource.windowsRegistry,
        },
      ),
    ]).single;
    expect(lib.health, LibraryHealth.warning);
    expect(lib.canAlignSnpid, isFalse);
    expect(lib.issues.map((i) => i.code), contains('catalog_auth_incomplete'));
  });
  test('alignment writes all catalog authorization fields, not only SNPID', () {
    final old = ProductHintsParser.buildCanonicalXml(
      name: 'Sultan Drums',
      regKey: 'Sultan Drums',
      snpid: 'P65',
    );
    final candidate = KontaktLibraryCandidate(
      contentPath: 'x',
      metadataPath: 'x/a.nicnt',
      metadata: parser.parseText(old),
      productHintsXml: old,
    );
    final aligned = SnpidAligner.alignCandidates([
      candidate,
    ], catalog: catalog).single;
    final parsed = parser.parseText(aligned.productHintsXml);
    expect(aligned.patchExistingNicnt, isTrue);
    expect(
      [parsed.hu, parsed.jdx, parsed.upid, parsed.authSystem],
      ['vendor-hu', 'vendor-jdx', 'vendor-upid', 'RAS3'],
    );
    expect(aligned.productHintsXml, contains('<ProductSpecific>'));
  });
  test(
    'missing Service Center XML is not misreported as catalog authorization mismatch',
    () {
      final withoutXml = const KontaktLibrary(
        id: 'sultan',
        name: 'Sultan Drums',
        snpid: 'P65',
        contentPath: 'x',
        sources: {RegistrationSource.windowsRegistry},
      );
      final result = catalog.applyTo([withoutXml]).single;
      expect(
        result.issues.map((issue) => issue.code),
        isNot(contains('catalog_auth_incomplete')),
      );
    },
  );
  test('relaxed HurdyGurdy catalog match never rewrites the working SNPID', () {
    final otherCatalog = NativeAccessCatalog.parse(
      '<ProductHints><Product><Name>Hurdy Gurdy</Name><RegKey>Hurdy Gurdy</RegKey><SNPID>P54</SNPID><Type>Content</Type></Product></ProductHints>',
    );
    final result = otherCatalog.applyTo([
      const KontaktLibrary(
        id: 'hurdy',
        name: 'HurdyGurdy',
        snpid: '555',
        contentPath: 'x',
        sources: {RegistrationSource.windowsRegistry},
      ),
    ]).single;
    expect(result.snpid, '555');
    expect(result.hasNativeAccessCatalog, isTrue);
    expect(result.canAlignSnpid, isFalse);
  });
  test('NI container headers and table of contents use vendor offsets', () {
    final bytes = NicntContainer.buildMonolith(
      productHintsXml: xml,
      wallpaperPngBytes: Uint8List.fromList([1, 2, 3]),
    );
    final view = ByteData.sublistView(bytes);
    expect(NicntContainer.validateContainerBytes(bytes), isTrue);
    expect(view.getUint32(0x84, Endian.little), 1);
    expect(view.getUint32(0x90, Endian.little), 512000);
    expect(view.getUint32(0x7d100 + 0x84, Endian.little), 2);
    expect(view.getUint64(0x7d100 + 0x110, Endian.little), 2);
    expect(view.getUint64(0x7d220 + 0x260 + 8, Endian.little), 1);
    expect(
      utf8.decode(bytes.sublist(0x7d220, 0x7d220 + 16)),
      NicntContainer.tocMagic,
    );
    final broken = Uint8List.fromList(bytes.sublist(0, 400));
    expect(NicntContainer.validateContainerBytes(broken), isFalse);
  });
  test(
    'patching a shorter ProductHints into a padded container leaves no stale bytes',
    () {
      const declaration =
          '<?xml version="1.0" encoding="UTF-8" standalone="no" ?>\n';
      final longXml = '$declaration${xml.replaceFirst(
        '<SNPID>P65</SNPID>',
        '<SNPID>P65</SNPID><Visibility>1</Visibility>'
            '<ProductSpecific><Relevance><Application>Kontakt</Application>'
            '</Relevance></ProductSpecific>',
      )}';
      final original = NicntContainer.buildMonolith(productHintsXml: longXml);
      expect(NicntContainer.validateContainerBytes(original), isTrue);

      final updatedXml = '$declaration$xml';
      final patched = NicntContainer.patchProductHintsXml(
        original,
        updatedXml,
        newSnpid: 'P65',
      );
      expect(patched, isNotNull);
      final out = patched!;
      // Container length and trailer offsets must stay identical.
      expect(out.length, original.length);
      expect(utf8.decode(out.sublist(0x7d100, 0x7d110)), contains('NI FC MTD'));
      expect(utf8.decode(out.sublist(0x7d220, 0x7d230)), contains('NI FC TOC'));
      expect(NicntContainer.validateContainerBytes(out), isTrue);

      // The space vacated by the shorter XML must be zeroed, never hold
      // stale metadata of the previous registration.
      final newXmlEnd = 0x100 + utf8.encode(updatedXml).length;
      for (var i = newXmlEnd; i < 0x7d100; i++) {
        if (out[i] != 0) {
          fail(
            'Stale byte 0x${out[i].toRadixString(16)} found at offset 0x${i.toRadixString(16)}',
          );
        }
      }
      expect(utf8.decode(out.sublist(0x100, newXmlEnd)), contains('<SNPID>P65'));
    },
  );
  test(
    'a declared XML extent larger than the actual metadata survives patching',
    () {
      const declaration =
          '<?xml version="1.0" encoding="UTF-8" standalone="no" ?>\n';
      // The real-world Sultan files declare 474,880 XML bytes while the
      // metadata itself is tiny; patching must never shrink or move that
      // declared extent.
      final original = NicntContainer.buildMonolith(
        productHintsXml: '$declaration$xml',
      );
      final view = ByteData.sublistView(original);
      view.setUint32(0x90, 474880, Endian.little);
      view.setUint32(0x94, 474880, Endian.little);

      final updatedXml =
          '$declaration${xml.replaceFirst('<SNPID>P65</SNPID>', '<SNPID>175</SNPID>')}';
      final patched = NicntContainer.patchProductHintsXml(
        original,
        updatedXml,
        newSnpid: '175',
      );
      expect(patched, isNotNull);
      final patchedView = ByteData.sublistView(patched!);
      expect(patched.length, original.length);
      expect(patchedView.getUint32(0x90, Endian.little), 474880);
      expect(patchedView.getUint32(0x94, Endian.little), 474880);
      expect(NicntContainer.validateContainerBytes(patched), isTrue);
      final xmlText = utf8.decode(
        patched.sublist(0x100, patched.lengthInBytes),
        allowMalformed: true,
      );
      expect(xmlText, contains('<SNPID>175</SNPID>'));
      expect(xmlText, isNot(contains('P65')));
    },
  );
  test(
    'space collapsed folder and snapshot libraries can be discovered',
    () async {
      final matchCatalog = NativeAccessCatalog.parse(
        '''<ProductHints><Product><Name>Hurdy Gurdy</Name><RegKey>Hurdy Gurdy</RegKey><SNPID>P54</SNPID><Type>Content</Type></Product></ProductHints>''',
      );
      expect(matchCatalog.findLibraryByFolderHint('HurdyGurdy')?.snpid, 'P54');
      final root = await Directory.systemTemp.createTemp('klm-snapshots-');
      addTearDown(() => root.delete(recursive: true));
      final lib = await Directory('${root.path}/HurdyGurdy').create();
      final snapshots = await Directory('${lib.path}/Snapshots').create();
      await File('${snapshots.path}/Preset.nksn').writeAsString('fixture');
      final result = await const LibraryCandidateScanner().scanDirectories([
        root.path,
      ], catalog: matchCatalog);
      expect(result.candidates.single.metadata.snpid, 'P54');
    },
  );
  test('Kontakt markers take precedence over supplementary applications', () {
    expect(
      parser.parseText(
        '''<ProductHints><Product><Name>Carousel</Name><RegKey>Carousel</RegKey><SNPID>P10</SNPID><Type>Content</Type><Relevance><Application>Maschine</Application></Relevance><PoweredBy>Kontakt</PoweredBy></Product></ProductHints>''',
      ).isKontaktLibraryMetadata,
      isTrue,
    );
  });
}
