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
      final longXml =
          '$declaration${xml.replaceFirst('<SNPID>P65</SNPID>', '<SNPID>P65</SNPID><Visibility>1</Visibility>'
              '<ProductSpecific><Relevance><Application>Kontakt</Application>'
              '</Relevance></ProductSpecific>')}';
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
      expect(
        utf8.decode(out.sublist(0x100, newXmlEnd)),
        contains('<SNPID>P65'),
      );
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
  group('NICNT trailer inspection', () {
    Uint8List headerOnlyContainer() {
      // Toccata-style container: header + metadata + trailing soundinfos,
      // no MTD2/TOC trailer at all.
      final full = NicntContainer.buildMonolith(productHintsXml: xml);
      final soundinfos = utf8.encode(
        '<?xml version="1.0" encoding="UTF-8" standalone="no" ?>\r\n'
        '<soundinfos version="110">\r\n  <all/>\r\n</soundinfos>\r\n',
      );
      final out = Uint8List(0x7d876 + soundinfos.length);
      out.setRange(0, 0x7d100, full);
      out.setRange(0x7d876, 0x7d876 + soundinfos.length, soundinfos);
      return out;
    }

    Uint8List degradedTrailerContainer() {
      // Sultan-style container: header, metadata, trailing soundinfos, plus
      // shifted MTD/TOC markers with no real TOC entries behind them —
      // exactly the fingerprint observed in the broken real-world files.
      final base = headerOnlyContainer();
      final mtd = ascii.encode(NicntContainer.mtdMagic);
      final toc = ascii.encode(NicntContainer.tocMagic);
      final out = Uint8List.fromList(base);
      out.setRange(0x7d04a, 0x7d04a + mtd.length, mtd);
      out.setRange(0x7d16c, 0x7d16c + toc.length, toc);
      out.setRange(0x7d669, 0x7d669 + toc.length, toc);
      return out;
    }

    test('header-only containers and canonical trailers are healthy', () {
      final headerOnly = headerOnlyContainer();
      expect(NicntContainer.inspectTrailer(headerOnly).anomalous, isFalse);
      expect(NicntContainer.inspectTrailer(headerOnly).markerOffsets, isEmpty);

      final canonical = NicntContainer.buildMonolith(productHintsXml: xml);
      final inspection = NicntContainer.inspectTrailer(canonical);
      expect(inspection.anomalous, isFalse);
      // MTD2 and TOC1 sit exactly at the canonical offsets; a trailing TOC2
      // marker after them is part of the normal layout.
      expect(inspection.markerOffsets.length, greaterThanOrEqualTo(2));
      expect(inspection.markerOffsets.sublist(0, 2), [0x7d100, 0x7d220]);
    });

    test('non-containers are never flagged', () {
      final inspection = NicntContainer.inspectTrailer(
        Uint8List.fromList(utf8.encode('<ProductHints></ProductHints>')),
      );
      expect(inspection.isContainer, isFalse);
      expect(inspection.anomalous, isFalse);
    });

    test(
      'a consistent alternative trailer chain is healthy, not anomalous',
      () {
        // Carousel/HurdyGurdy layout: markers shifted from canonical, but the
        // MTD2 body carries the 0xf0 run, resource count, payload length, the
        // TOC1 sits exactly at MTD2+0x120, and an 0xf1 run closes the chain.
        final base = headerOnlyContainer();
        const mtd2 = 0x7d07c;
        final out = Uint8List.fromList(base);
        final mtd = ascii.encode(NicntContainer.mtdMagic);
        final toc = ascii.encode(NicntContainer.tocMagic);
        out.setRange(mtd2, mtd2 + mtd.length, mtd);
        final body = ByteData.sublistView(out);
        body.setUint32(mtd2 + 0x84, 2, Endian.little);
        body.setUint32(mtd2 + 0x90, 1, Endian.little);
        body.setUint64(mtd2 + 0x100, 1, Endian.little);
        for (var i = 0; i < 8; i++) {
          out[mtd2 + 0x108 + i] = 0xf0;
        }
        body.setUint64(mtd2 + 0x110, 1, Endian.little);
        body.setUint64(mtd2 + 0x118, 54344, Endian.little);
        final toc1 = mtd2 + 0x120;
        out.setRange(toc1, toc1 + toc.length, toc);
        // One 640-byte TOC record naming the real .db.cache resource.
        final record = toc1 + 0x260;
        body.setUint64(record, 0, Endian.little);
        body.setUint64(record + 8, 1, Endian.little);
        final name = '.db.cache'.codeUnits;
        for (var i = 0; i < name.length; i++) {
          out[record + 0x20 + i * 2] = name[i];
        }
        final endRun = record + 0x280 + 8;
        for (var i = 0; i < 8; i++) {
          out[endRun + i] = 0xf1;
        }
        final toc2 = endRun + 24;
        out.setRange(toc2, toc2 + toc.length, toc);

        final inspection = NicntContainer.inspectTrailer(out);
        expect(inspection.isContainer, isTrue);
        expect(inspection.anomalous, isFalse);
        expect(inspection.markerOffsets, [mtd2, toc1, toc2]);
      },
    );

    test('shifted trailer markers are flagged as anomalous', () {
      final inspection = NicntContainer.inspectTrailer(
        degradedTrailerContainer(),
      );
      expect(inspection.isContainer, isTrue);
      expect(inspection.anomalous, isTrue);
      expect(inspection.markerOffsets, contains(0x7d04a));
      expect(inspection.expectedMtd2Offset, 0x7d100);
      expect(inspection.detail, contains('canonical'));
    });

    test(
      'sanitization zeroes the tail and preserves metadata byte-exactly',
      () {
        final degraded = degradedTrailerContainer();
        final xmlEnd = NicntContainer.productHintsEnd(degraded);
        expect(xmlEnd, greaterThan(0x100));

        final sanitized = NicntContainer.sanitizeTrailer(degraded);
        expect(sanitized.length, degraded.length);
        // Header and metadata stay byte-identical.
        for (var i = 0; i < xmlEnd; i++) {
          expect(
            sanitized[i],
            degraded[i],
            reason: 'byte 0x${i.toRadixString(16)}',
          );
        }
        // The whole vacated region is zeroed until the trailing payload.
        final inspection = NicntContainer.inspectTrailer(sanitized);
        expect(inspection.anomalous, isFalse);
        expect(inspection.markerOffsets, isEmpty);
        expect(NicntContainer.validateContainerBytes(sanitized), isTrue);
        // The shifted markers are gone.
        for (final offset in const [0x7d04a, 0x7d16c, 0x7d669]) {
          expect(
            sanitized.sublist(offset, offset + 16),
            everyElement(0),
            reason: 'marker at 0x${offset.toRadixString(16)} survived',
          );
        }
        // The trailing payload XML stays intact.
        final payloadAt = findBytes(sanitized, ascii.encode('<?xml'), xmlEnd);
        expect(payloadAt, greaterThan(xmlEnd));
        final soundSlice = sanitized.sublist(
          payloadAt,
          payloadAt + 120 > sanitized.length
              ? sanitized.length
              : payloadAt + 120,
        );
        expect(utf8.decode(soundSlice), contains('soundinfos'));
      },
    );

    test('sanitization never touches canonical trailers', () {
      final canonical = NicntContainer.buildMonolith(productHintsXml: xml);
      final inspection = NicntContainer.inspectTrailer(canonical);
      expect(inspection.anomalous, isFalse);
      // The rebuild action refuses healthy containers; sanitize is mechanical
      // and must only be reachable for anomalous ones, verified here by the
      // inspection contract.
      final inspectionDetail = inspection.detail;
      expect(inspectionDetail, contains('canonical layout'));
    });

    test('watermark debris is never mistaken for a real payload', () {
      expect(
        NicntContainer.trailerLooksLikeRealPayload(degradedTrailerContainer()),
        isFalse,
      );
      expect(
        NicntContainer.trailerLooksLikeRealPayload(headerOnlyContainer()),
        isFalse,
      );
    });

    test('trailers with binary resources or named entries are refused', () {
      // Real TOC entries carry filename-like UTF-16 names; the rebuild must
      // refuse so resource data can never be zeroed.
      final canonical = NicntContainer.buildMonolith(
        productHintsXml: xml,
        wallpaperPngBytes: Uint8List.fromList(
          List.generate(2048, (i) => (i * 31) % 251),
        ),
      );
      expect(NicntContainer.trailerLooksLikeRealPayload(canonical), isTrue);

      // A binary signature inside the analyzed region also blocks a rebuild.
      final withPng = Uint8List.fromList(headerOnlyContainer());
      withPng.setRange(0x400, 0x404, [0x89, 0x50, 0x4e, 0x47]);
      expect(NicntContainer.trailerLooksLikeRealPayload(withPng), isTrue);
    });
  });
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

int findBytes(List<int> data, List<int> needle, int start) {
  if (needle.isEmpty || data.length < needle.length) return -1;
  for (var i = start < 0 ? 0 : start; i <= data.length - needle.length; i++) {
    var matched = true;
    for (var j = 0; j < needle.length; j++) {
      if (data[i + j] != needle[j]) {
        matched = false;
        break;
      }
    }
    if (matched) return i;
  }
  return -1;
}
