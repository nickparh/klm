import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:kontakt_library_manager/core/models/kontakt_mutation.dart';

/// Reads, patches, and generates Native Instruments `.nicnt` monolith
/// containers (`NI FC MTD` / `NI FC TOC`) while preserving exact binary
/// partition offsets.
class NicntContainer {
  const NicntContainer._();

  static const String mtdMagic = r'/\ NI FC MTD  /\';
  static const String tocMagic = r'/\ NI FC TOC  /\';
  static const int versionOffset = 0x42;
  static const int xmlOffset = 0x100;
  static const int mtdPartitionSize = 0x7D100; // 512,256 bytes
  static const int tocHeaderOffset = 0x7D220; // 512,544 bytes
  static const int tocFirstRecordRelOffset = 0x268;
  static const int tocRecordSize = 0x280; // 640 bytes
  static const int payloadRelOffset = 0x260;

  static const String _defaultDbCacheXml =
      '<?xml version="1.0" encoding="UTF-8" standalone="no" ?>\n'
      '<soundinfos version="110">\n'
      '  <all/>\n'
      '</soundinfos>\n';

  /// Builds a compliant `NI FC MTD` + `NI FC TOC` `.nicnt` monolith container.
  static Uint8List buildMonolith({
    required String productHintsXml,
    Uint8List? wallpaperPngBytes,
    String version = '1.0',
  }) {
    final mtdBytes = ascii.encode(mtdMagic);
    final tocBytes = ascii.encode(tocMagic);
    final xmlBytes = utf8.encode(
      productHintsXml.trimLeft().startsWith('<?xml')
          ? productHintsXml
          : '<?xml version="1.0" encoding="UTF-8" standalone="no" ?>\n$productHintsXml',
    );
    if (xmlOffset + xmlBytes.length >= mtdPartitionSize) {
      throw ArgumentError('ProductHints XML exceeds NICNT MTD partition size.');
    }

    final resources = <({String name, Uint8List bytes})>[
      (
        name: '.db.cache',
        bytes: Uint8List.fromList(utf8.encode(_defaultDbCacheXml)),
      ),
      if (wallpaperPngBytes != null && wallpaperPngBytes.isNotEmpty)
        (name: '.LibBrowser.png', bytes: wallpaperPngBytes),
    ];

    final recordsBytesLength = resources.length * tocRecordSize;
    const endMarkerLength = 24;
    final toc2Offset =
        tocHeaderOffset +
        tocFirstRecordRelOffset +
        recordsBytesLength +
        endMarkerLength;
    final payloadStart = toc2Offset + payloadRelOffset;
    var totalPayloadLength = 0;
    for (final item in resources) {
      totalPayloadLength += item.bytes.length;
    }

    final buffer = Uint8List(payloadStart + totalPayloadLength);
    final view = ByteData.sublistView(buffer);

    // 1. Header 1: NI FC MTD + UTF-16LE version + UTF-8 ProductHints XML.
    buffer.setRange(0, mtdBytes.length, mtdBytes);
    _writeUtf16LeNullTerminated(buffer, versionOffset, version);
    buffer.setRange(xmlOffset, xmlOffset + xmlBytes.length, xmlBytes);

    // 2. Header 2: NI FC MTD at 0x7D100.
    buffer.setRange(
      mtdPartitionSize,
      mtdPartitionSize + mtdBytes.length,
      mtdBytes,
    );

    // 3. TOC 1: NI FC TOC at 0x7D220 + 640-byte entries.
    buffer.setRange(
      tocHeaderOffset,
      tocHeaderOffset + tocBytes.length,
      tocBytes,
    );
    var recordPos = tocHeaderOffset + tocFirstRecordRelOffset;
    var cumulativeEnd = 0;
    for (var i = 0; i < resources.length; i++) {
      final resource = resources[i];
      cumulativeEnd += resource.bytes.length;
      view.setInt64(recordPos, i + 1, Endian.little);
      _writeUtf16LeNullTerminated(
        buffer,
        recordPos + 24,
        resource.name,
        maxBytes: tocRecordSize - 24 - 8,
      );
      view.setInt64(
        recordPos + tocRecordSize - 8,
        cumulativeEnd,
        Endian.little,
      );
      recordPos += tocRecordSize;
    }

    // End-of-records marker: 8x 0xF1 + 16x 0x00.
    for (var i = 0; i < 8; i++) {
      buffer[recordPos + i] = 0xF1;
    }

    // 4. TOC 2: NI FC TOC + payload header padding + concatenated payloads.
    buffer.setRange(toc2Offset, toc2Offset + tocBytes.length, tocBytes);
    var writeOffset = payloadStart;
    for (final resource in resources) {
      buffer.setRange(
        writeOffset,
        writeOffset + resource.bytes.length,
        resource.bytes,
      );
      writeOffset += resource.bytes.length;
    }
    return buffer;
  }

  /// Patches `<ProductHints>` inside [originalBytes] while keeping any binary
  /// `NI FC MTD` / `NI FC TOC` trailer at its exact original byte offset.
  static Uint8List? patchProductHintsXml(
    Uint8List originalBytes,
    String updatedXml, {
    required String newSnpid,
  }) {
    final openTag = ascii.encode('<ProductHints');
    final closeTag = ascii.encode('</ProductHints>');
    final hintsStart = _indexOfBytes(originalBytes, openTag, 0);
    if (hintsStart < 0) return null;
    final closePos = _indexOfBytes(originalBytes, closeTag, hintsStart);
    if (closePos < 0) return null;

    var xmlStart = hintsStart;
    final declTag = ascii.encode('<?xml');
    final searchFrom = hintsStart > 256 ? hintsStart - 256 : 0;
    final declPos = _indexOfBytes(
      originalBytes,
      declTag,
      searchFrom,
      maxStart: hintsStart,
    );
    if (declPos >= 0) {
      xmlStart = declPos;
    }

    var xmlEnd = closePos + closeTag.length;
    while (xmlEnd < originalBytes.length &&
        (originalBytes[xmlEnd] == 0x0d || originalBytes[xmlEnd] == 0x0a)) {
      xmlEnd++;
    }

    var zeroPadCount = 0;
    while (xmlEnd + zeroPadCount < originalBytes.length &&
        originalBytes[xmlEnd + zeroPadCount] == 0) {
      zeroPadCount++;
    }

    final hasBinaryTrailer = xmlEnd + zeroPadCount < originalBytes.length;
    final newXmlBytes = utf8.encode(updatedXml);
    final availableSlot = (xmlEnd - xmlStart) + zeroPadCount;

    if (!hasBinaryTrailer) {
      if (zeroPadCount > 0 && newXmlBytes.length < availableSlot) {
        final out = Uint8List(originalBytes.length);
        out.setRange(0, xmlStart, originalBytes);
        out.setRange(xmlStart, xmlStart + newXmlBytes.length, newXmlBytes);
        return out;
      }
      final out = Uint8List(xmlStart + newXmlBytes.length);
      out.setRange(0, xmlStart, originalBytes);
      out.setRange(xmlStart, xmlStart + newXmlBytes.length, newXmlBytes);
      return out;
    }

    // Binary trailer present: keep total length and trailer offset identical.
    if (newXmlBytes.length < availableSlot) {
      final out = Uint8List(originalBytes.length);
      out.setRange(0, xmlStart, originalBytes);
      out.setRange(xmlStart, xmlStart + newXmlBytes.length, newXmlBytes);
      out.setRange(
        xmlStart + availableSlot,
        originalBytes.length,
        originalBytes,
        xmlEnd + zeroPadCount,
      );
      return out;
    }

    // Tight container with zero padding: fall back to exact-length `<SNPID>`
    // in-place byte replacement when old and new SNPID have equal UTF-8 length.
    final snpidOpen = ascii.encode('<SNPID>');
    final snpidClose = ascii.encode('</SNPID>');
    final sOpen = _indexOfBytes(
      originalBytes,
      snpidOpen,
      hintsStart,
      maxStart: xmlEnd,
    );
    if (sOpen >= 0) {
      final valStart = sOpen + snpidOpen.length;
      final sClose = _indexOfBytes(
        originalBytes,
        snpidClose,
        valStart,
        maxStart: xmlEnd,
      );
      final replacement = utf8.encode(newSnpid);
      if (sClose >= 0 && (sClose - valStart) == replacement.length) {
        final out = Uint8List.fromList(originalBytes);
        out.setRange(valStart, sClose, replacement);
        return out;
      }
    }
    return null;
  }

  /// Creates `<Name>.nicnt` for `.nicnt`-less Open-Kontakt folders or patches
  /// `<SNPID>` inside an existing `.nicnt` when `NativeAccess.xml` alignment
  /// changed the candidate's SNPID.
  static Future<void> materializeCandidateOnDisk(
    KontaktLibraryCandidate candidate,
  ) async {
    if (candidate.synthesizedNicnt) {
      final targetFile = File(candidate.metadataPath);
      if (await targetFile.exists()) return;
      final wallpaper = await _findWallpaperPng(
        Directory(candidate.contentPath),
      );
      final monolith = buildMonolith(
        productHintsXml: candidate.productHintsXml,
        wallpaperPngBytes: wallpaper,
      );
      await _writeAtomicIgnoreReadOnly(targetFile, monolith);
      return;
    }

    if (candidate.patchExistingNicnt &&
        candidate.metadataPath.toLowerCase().endsWith('.nicnt')) {
      final nicntFile = File(candidate.metadataPath);
      if (!await nicntFile.exists()) return;
      try {
        final original = await nicntFile.readAsBytes();
        final patched = patchProductHintsXml(
          original,
          candidate.productHintsXml,
          newSnpid: candidate.metadata.snpid,
        );
        if (patched != null) {
          await _writeAtomicIgnoreReadOnly(nicntFile, patched);
        }
      } on FileSystemException {
        // Read-only media still registers via Service Center XML and Registry.
      }
    }
  }

  static Future<Uint8List?> _findWallpaperPng(Directory directory) async {
    try {
      await for (final entity in directory.list(followLinks: false)) {
        if (entity is! File) continue;
        final name = entity.path
            .replaceAll('\\', '/')
            .split('/')
            .last
            .toLowerCase();
        if (name == 'wallpaper.png') {
          final length = await entity.length();
          if (length > 0 && length <= 4 * 1024 * 1024) {
            return await entity.readAsBytes();
          }
        }
      }
    } on FileSystemException {
      return null;
    }
    return null;
  }

  static Future<void> _writeAtomicIgnoreReadOnly(
    File target,
    Uint8List bytes,
  ) async {
    final parent = target.parent;
    final temp = File(
      '${parent.path}${Platform.pathSeparator}'
      '.klm-${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    try {
      await temp.writeAsBytes(bytes, flush: true);
      await temp.rename(target.path);
    } on FileSystemException {
      try {
        if (await temp.exists()) await temp.delete();
      } on FileSystemException {
        // Best-effort cleanup.
      }
    }
  }

  static void _writeUtf16LeNullTerminated(
    Uint8List target,
    int offset,
    String text, {
    int? maxBytes,
  }) {
    final units = text.codeUnits;
    final limit = maxBytes == null
        ? units.length
        : ((maxBytes - 2) ~/ 2).clamp(0, units.length);
    var pos = offset;
    for (var i = 0; i < limit; i++) {
      final u = units[i];
      target[pos++] = u & 0xff;
      target[pos++] = (u >> 8) & 0xff;
    }
    if (pos + 1 < target.length) {
      target[pos] = 0;
      target[pos + 1] = 0;
    }
  }

  static int _indexOfBytes(
    Uint8List haystack,
    List<int> needle,
    int start, {
    int? maxStart,
  }) {
    if (needle.isEmpty || haystack.length < needle.length) return -1;
    final last = (maxStart ?? haystack.length) - needle.length;
    final clampedLast = last < haystack.length - needle.length
        ? last
        : haystack.length - needle.length;
    for (var i = start; i <= clampedLast; i++) {
      var matched = true;
      for (var j = 0; j < needle.length; j++) {
        if (haystack[i + j] != needle[j]) {
          matched = false;
          break;
        }
      }
      if (matched) return i;
    }
    return -1;
  }
}
