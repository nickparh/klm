import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kontakt_library_manager/core/metadata/nicnt_container.dart';

void main() {
  test(
    'replaceFileAtomically replaces an existing file without residue',
    () async {
      final dir = await Directory.systemTemp.createTemp('klm-atomic-');
      addTearDown(() => dir.delete(recursive: true));
      final target = File('${dir.path}/Library.nicnt');
      await target.writeAsBytes([1, 2, 3]);

      await NicntContainer.replaceFileAtomically(
        target,
        Uint8List.fromList([9, 8, 7, 6]),
      );

      expect(await target.readAsBytes(), [9, 8, 7, 6]);
      final leftovers = await dir
          .list()
          .where((e) => e.path.endsWith('.tmp'))
          .toList();
      expect(leftovers, isEmpty);
    },
  );

  test(
    'replaceFileAtomically reports an actionable error and keeps original',
    () async {
      final dir = await Directory.systemTemp.createTemp('klm-atomic-fail-');
      addTearDown(() => dir.delete(recursive: true));
      // The target is a directory: the rename cannot replace it, which stands
      // in for a locked or protected NICNT on Windows.
      final blocker = Directory('${dir.path}/Library.nicnt');
      await blocker.create();
      await File('${blocker.path}/keep.txt').writeAsString('x');

      await expectLater(
        NicntContainer.replaceFileAtomically(
          File(blocker.path),
          Uint8List.fromList([1]),
        ),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            allOf(contains('Library.nicnt'), contains('read-only')),
          ),
        ),
      );
      expect(await File('${blocker.path}/keep.txt').exists(), isTrue);
      final leftovers = await dir
          .list()
          .where((e) => e.path.endsWith('.tmp'))
          .toList();
      expect(leftovers, isEmpty);
    },
  );
}
