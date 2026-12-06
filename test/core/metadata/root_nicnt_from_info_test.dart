import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kontakt_library_manager/core/metadata/nicnt_container.dart';
import 'package:kontakt_library_manager/core/metadata/product_hints_parser.dart';
import 'package:kontakt_library_manager/core/models/kontakt_library.dart';
import 'package:kontakt_library_manager/core/models/kontakt_mutation.dart';

KontaktLibraryCandidate _candidate(String root, {String name = 'Info Lib'}) {
  final xml = ProductHintsParser.buildCanonicalXml(
    name: name,
    regKey: name,
    snpid: 'q7k',
  );
  return KontaktLibraryCandidate(
    contentPath: root,
    metadataPath: '$root/${name}_info.nkx',
    metadata: ProductMetadata(
      name: name,
      regKey: name,
      snpid: 'q7k',
      visibility: 3,
      productType: 'Content',
      poweredBy: 'Kontakt',
      applications: const <String>{'kontakt'},
    ),
    productHintsXml: xml,
    createRootNicnt: true,
  );
}

void main() {
  test('writes a readable root NICNT with the same identity', () async {
    final dir = await Directory.systemTemp.createTemp('klm-root-nicnt-');
    addTearDown(() => dir.delete(recursive: true));
    final info = File('${dir.path}/Info Lib_info.nkx');
    await info.writeAsString('original info');

    await NicntContainer.materializeCandidateOnDisk(_candidate(dir.path));

    final nicnt = File('${dir.path}/Info Lib.nicnt');
    expect(await nicnt.exists(), isTrue);
    final bytes = await nicnt.readAsBytes();
    expect(NicntContainer.validateContainerBytes(bytes), isTrue);
    final doc = const ProductHintsParser().parseContainerDocumentBytes(
      bytes,
      fallbackName: 'Info Lib',
    );
    expect(doc.metadata.name, 'Info Lib');
    expect(doc.metadata.regKey, 'Info Lib');
    expect(doc.metadata.snpid, 'q7k');
    // The info container itself is never modified.
    expect(await info.readAsString(), 'original info');
  });

  test('never touches a folder that already has any NICNT', () async {
    final dir = await Directory.systemTemp.createTemp('klm-root-nicnt-');
    addTearDown(() => dir.delete(recursive: true));
    final existing = File('${dir.path}/Vendor Name.nicnt');
    await existing.writeAsBytes([1, 2, 3]);

    await NicntContainer.materializeCandidateOnDisk(_candidate(dir.path));

    expect(await existing.readAsBytes(), [1, 2, 3]);
    final nicnts = await dir
        .list()
        .where((e) => e.path.toLowerCase().endsWith('.nicnt'))
        .toList();
    expect(nicnts, hasLength(1));
  });

  test('file name is sanitized for Windows', () {
    expect(NicntContainer.rootNicntFileStem('A:B/C?'), 'A B C');
    expect(
      NicntContainer.rootNicntFileStem('EDM Drumstep  Vol. 1'),
      'EDM Drumstep  Vol. 1',
    );
    expect(NicntContainer.rootNicntFileStem('Lib. '), 'Lib');
    expect(NicntContainer.rootNicntFileStem('  '), 'Library');
  });
}
