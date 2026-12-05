import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart' as pffi;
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
  static const int tocFirstRecordRelOffset = 0x260;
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
    const endMarkerLength = 32;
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
    view.setUint32(0x84, 1, Endian.little);
    view.setUint32(0x90, 512000, Endian.little);
    view.setUint32(0x94, 512000, Endian.little);
    buffer.setRange(xmlOffset, xmlOffset + xmlBytes.length, xmlBytes);

    // 2. Header 2: NI FC MTD at 0x7D100.
    buffer.setRange(
      mtdPartitionSize,
      mtdPartitionSize + mtdBytes.length,
      mtdBytes,
    );

    view.setUint32(mtdPartitionSize + 0x84, 2, Endian.little);
    view.setUint32(mtdPartitionSize + 0x90, 1, Endian.little);
    view.setUint64(mtdPartitionSize + 0x100, 1, Endian.little);
    for (var i = 0; i < 8; i++) {
      buffer[mtdPartitionSize + 0x108 + i] = 0xf0;
    }
    view.setUint64(mtdPartitionSize + 0x110, resources.length, Endian.little);
    view.setUint64(mtdPartitionSize + 0x118, totalPayloadLength, Endian.little);

    // 3. TOC 1: NI FC TOC at 0x7D220 + 640-byte entries.
    buffer.setRange(
      tocHeaderOffset,
      tocHeaderOffset + tocBytes.length,
      tocBytes,
    );
    var recordPos = tocHeaderOffset + tocFirstRecordRelOffset;
    var offset = 0;
    for (var i = 0; i < resources.length; i++) {
      final resource = resources[i];
      view.setUint64(recordPos, offset, Endian.little);
      view.setUint64(recordPos + 8, i + 1, Endian.little);
      _writeUtf16LeNullTerminated(
        buffer,
        recordPos + 0x20,
        resource.name,
        maxBytes: tocRecordSize - 0x20,
      );
      offset += resource.bytes.length;
      recordPos += tocRecordSize;
    }
    view.setUint64(recordPos, totalPayloadLength, Endian.little);
    for (var i = 0; i < 8; i++) {
      buffer[recordPos + 8 + i] = 0xf1;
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

  /// Checks the XML extent declared by an NI container header. Plain XML is
  /// not treated as a binary container and should be diagnosed separately.
  static bool validateContainerBytes(Uint8List data) {
    if (data.length < xmlOffset || !_startsWithMagic(data)) return false;
    final size = ByteData.sublistView(data).getUint32(0x90, Endian.little);
    if (size == 0 || size > data.length - xmlOffset) return false;
    final start = _indexOfBytes(
      data,
      ascii.encode('<ProductHints'),
      xmlOffset,
      maxStart: xmlOffset + size,
    );
    if (start < 0) return false;
    return _indexOfBytes(
          data,
          ascii.encode('</ProductHints>'),
          start,
          maxStart: xmlOffset + size,
        ) >=
        0;
  }

  /// Byte offset just past the closing `</ProductHints>` tag, or -1 when the
  /// container has no readable metadata extent.
  static int productHintsEnd(Uint8List data) {
    final close = _indexOfBytes(data, ascii.encode('</ProductHints>'), 0);
    return close < 0 ? -1 : close + '</ProductHints>'.length;
  }

  /// Structural inspection of the binary trailer that follows the metadata
  /// region. Healthy containers either carry no trailer at all or place the
  /// second `NI FC MTD` and the first `NI FC TOC` exactly at the canonical
  /// offsets for the declared XML extent (declared + 0x100 and + 0x220).
  /// Anything else — shifted markers, TOC entries without payloads, or
  /// generator leftovers — is reported as anomalous, because Kontakt has been
  /// observed refusing to load such containers.
  static NicntTrailerInspection inspectTrailer(Uint8List data) {
    const notContainer = NicntTrailerInspection(
      isContainer: false,
      anomalous: false,
      markerOffsets: <int>[],
      expectedMtd2Offset: 0,
      expectedToc1Offset: 0,
    );
    if (data.length < xmlOffset || !_startsWithMagic(data)) return notContainer;
    final declared = ByteData.sublistView(data).getUint32(0x90, Endian.little);
    final expectedMtd2 = declared + 0x100;
    final expectedToc1 = declared + 0x220;
    final mtd = ascii.encode(mtdMagic);
    final toc = ascii.encode(tocMagic);
    final markers = <int>[];
    var search = xmlOffset;
    while (search <= data.length) {
      final mtdAt = _indexOfBytes(data, mtd, search);
      final tocAt = _indexOfBytes(data, toc, search);
      if (mtdAt < 0 && tocAt < 0) break;
      if (tocAt < 0 || (mtdAt >= 0 && mtdAt < tocAt)) {
        markers.add(mtdAt);
        search = mtdAt + mtd.length;
      } else {
        markers.add(tocAt);
        search = tocAt + toc.length;
      }
    }
    final canonicalStart =
        markers.length >= 2 &&
        markers[0] == expectedMtd2 &&
        _bytesMatch(data, markers[0], mtd) &&
        markers[1] == expectedToc1 &&
        _bytesMatch(data, markers[1], toc);
    // Some vendor containers ship a consistent alternative layout: the MTD2
    // body carries the 0xf0 run, a resource count, and a payload length, the
    // TOC1 sits exactly at MTD2+0x120, and the TOC chain ends with an 0xf1
    // run before the next marker. These load in Kontakt and must never be
    // flagged (observed in working Carousel/HurdyGurdy containers).
    final alternativeConsistent = _hasConsistentTrailerChain(data, markers);
    final anomalous =
        markers.isNotEmpty && !canonicalStart && !alternativeConsistent;
    return NicntTrailerInspection(
      isContainer: true,
      anomalous: anomalous,
      markerOffsets: markers,
      expectedMtd2Offset: expectedMtd2,
      expectedToc1Offset: expectedToc1,
    );
  }

  /// Zeros every byte between the ProductHints metadata and the first trailing
  /// payload XML (typically `.db.cache` soundinfos), keeping the file length,
  /// header, and metadata byte-identical. Intended only for containers whose
  /// trailer was flagged anomalous by [inspectTrailer]; canonical trailers are
  /// preserved untouched. Throws when the metadata extent is unreadable.
  static Uint8List sanitizeTrailer(Uint8List data) {
    final xmlEnd = productHintsEnd(data);
    if (xmlEnd < 0) {
      throw const FormatException(
        'The NICNT has no readable ProductHints extent; nothing was changed.',
      );
    }
    final soundStart = _indexOfBytes(data, ascii.encode('<?xml'), xmlEnd);
    final zeroEnd = soundStart < 0 ? data.length : soundStart;
    final out = Uint8List.fromList(data);
    _zeroRange(out, xmlEnd, zeroEnd);
    return out;
  }

  static bool _startsWithMagic(Uint8List data) {
    final magic = ascii.encode(mtdMagic);
    return data.length >= magic.length &&
        List.generate(magic.length, (i) => i).every((i) => data[i] == magic[i]);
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
        // Keep the file length and zero the space vacated by the shorter XML
        // so stale bytes of the previous metadata never remain in the slot.
        _zeroRange(out, xmlStart + newXmlBytes.length, xmlEnd + zeroPadCount);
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
      _zeroRange(out, xmlStart + newXmlBytes.length, xmlEnd + zeroPadCount);
      out.setRange(
        xmlStart + availableSlot,
        originalBytes.length,
        originalBytes,
        xmlEnd + zeroPadCount,
      );
      if (_startsWithMagic(out) && xmlStart >= xmlOffset) {
        final header = ByteData.sublistView(out);
        final declared = header.getUint32(0x90, Endian.little);
        final needed = xmlStart - xmlOffset + newXmlBytes.length;
        if (declared < needed) {
          header.setUint32(0x90, needed, Endian.little);
          header.setUint32(0x94, needed, Endian.little);
        }
      }
      return out;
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
      await replaceFileAtomically(targetFile, monolith);
      return;
    }

    if (candidate.createRootNicnt) {
      await _writeMissingRootNicnt(candidate);
      return;
    }

    if (candidate.patchExistingNicnt &&
        candidate.metadataPath.toLowerCase().endsWith('.nicnt')) {
      final nicntFile = File(candidate.metadataPath);
      if (!await nicntFile.exists()) return;
      try {
        final original = await nicntFile.readAsBytes();
        final wasContainer = validateContainerBytes(original);
        final patched = patchProductHintsXml(
          original,
          candidate.productHintsXml,
          newSnpid: candidate.metadata.snpid,
        );
        if (patched == null) {
          throw const FormatException(
            'The NICNT has insufficient space for the complete updated metadata; the file was not changed.',
          );
        }
        if (wasContainer && !validateContainerBytes(patched)) {
          throw const FormatException(
            'The patched NICNT no longer contains a readable ProductHints extent; the file was not changed.',
          );
        }
        // Keep the vendor's original next to the library before KLM changes
        // its identity fields. An existing backup is never overwritten so the
        // oldest (original) bytes survive repeated runs.
        final backup = File('${nicntFile.path}.klm-backup');
        if (!await backup.exists()) {
          await backup.writeAsBytes(original, flush: true);
        }
        await replaceFileAtomically(nicntFile, patched);
      } on FileSystemException {
        rethrow;
      }
    }
  }

  /// Writes `<Name>.nicnt` into the library root when the root holds no
  /// `.nicnt` at all. Never overwrites or patches anything that exists.
  static Future<void> _writeMissingRootNicnt(
    KontaktLibraryCandidate candidate,
  ) async {
    final root = Directory(candidate.contentPath);
    if (!await root.exists()) {
      throw FileSystemException(
        'The library folder does not exist.',
        candidate.contentPath,
      );
    }
    await for (final entity in root.list(followLinks: false)) {
      if (entity is File && entity.path.toLowerCase().endsWith('.nicnt')) {
        return;
      }
    }
    final stem = rootNicntFileStem(candidate.metadata.name);
    final target = File('${root.path}${Platform.pathSeparator}$stem.nicnt');
    if (await target.exists()) return;
    final monolith = buildMonolith(
      productHintsXml: candidate.productHintsXml,
      wallpaperPngBytes: await _findWallpaperPng(root),
    );
    if (!validateContainerBytes(monolith)) {
      throw const FormatException(
        'The generated NICNT failed verification; nothing was written.',
      );
    }
    await replaceFileAtomically(target, monolith);
  }

  /// File-name-safe stem for a generated root NICNT.
  static String rootNicntFileStem(String name) {
    final cleaned = name
        .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim()
        .replaceAll(RegExp(r'[. ]+$'), '');
    return cleaned.isEmpty ? 'Library' : cleaned;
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

  /// Writes [bytes] to [target] atomically: temp file + rename, with
  /// the Windows read-only attribute cleared on the target first so
  /// replacing an existing protected file never fails with errno 5.
  static Future<void> replaceFileAtomically(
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
      // Renaming over an existing file fails with ERROR_ACCESS_DENIED (errno
      // 5) when the target carries the DOS read-only attribute, which is
      // common for library folders copied from archives or disc images. The
      // content is being replaced anyway, so the stale protection is cleared
      // instead of failing the whole operation.
      if (Platform.isWindows && await target.exists()) {
        _clearWindowsReadOnlyAttribute(target.path);
      }
      await temp.rename(target.path);
    } on FileSystemException catch (error) {
      try {
        if (await temp.exists()) await temp.delete();
      } on FileSystemException {
        // Best-effort cleanup.
      }
      throw FormatException(
        'The NICNT could not be written: ${target.path}. Close Kontakt and '
        'any DAW, make sure the file is not open in another program, and '
        'check that it is not read-only. Nothing else was changed. '
        '(${error.osError?.errorCode ?? '?'})',
      );
    }
  }

  /// Clears the FILE_ATTRIBUTE_READONLY bit so the atomic rename can replace
  /// the file. Best effort: if the attribute cannot be changed the rename's
  /// own error surfaces with the full context.
  static void _clearWindowsReadOnlyAttribute(String path) {
    ffi.DynamicLibrary? kernel32;
    ffi.Pointer<ffi.Uint16>? buffer;
    try {
      kernel32 = ffi.DynamicLibrary.open('kernel32.dll');
      const invalidAttributes = 0xFFFFFFFF;
      const readOnly = 0x0001;
      final getAttributes = kernel32
          .lookupFunction<
            ffi.Int32 Function(ffi.Pointer<ffi.Uint16>),
            int Function(ffi.Pointer<ffi.Uint16>)
          >('GetFileAttributesW');
      final setAttributes = kernel32
          .lookupFunction<
            ffi.Int32 Function(ffi.Pointer<ffi.Uint16>, ffi.Uint32),
            int Function(ffi.Pointer<ffi.Uint16>, int)
          >('SetFileAttributesW');
      buffer = pffi.calloc<ffi.Uint16>(path.length + 1);
      final units = path.codeUnits;
      final view = buffer.asTypedList(units.length + 1);
      for (var i = 0; i < units.length; i++) {
        view[i] = units[i];
      }
      view[units.length] = 0;
      final attributes = getAttributes(buffer);
      if (attributes == invalidAttributes || attributes & readOnly == 0) {
        return;
      }
      setAttributes(buffer, attributes & ~readOnly);
    } catch (_) {
      // Best effort only; the rename reports the real error if it still
      // cannot replace the target.
    } finally {
      if (buffer != null) pffi.calloc.free(buffer);
      // kernel32 is never unloaded; the OS keeps it alive for the process.
    }
  }

  /// True when the region between the metadata and the trailing payload XML
  /// carries real resources rather than watermark debris: binary signatures
  /// (PNG/JPEG/RIFF), oversized or abundant nonzero clusters, or TOC entries
  /// with filename-like UTF-16 names. Rebuilding such a trailer would destroy
  /// resource data, so the rebuild action refuses these containers.
  static bool trailerLooksLikeRealPayload(Uint8List data) {
    final xmlEnd = productHintsEnd(data);
    if (xmlEnd < 0) return false;
    final soundStart = _indexOfBytes(data, ascii.encode('<?xml'), xmlEnd);
    final zeroEnd = soundStart < 0 ? data.length : soundStart;
    const signatures = <List<int>>[
      [0x89, 0x50, 0x4e, 0x47], // PNG
      [0xff, 0xd8, 0xff], // JPEG
      [0x52, 0x49, 0x46, 0x46], // RIFF
    ];
    for (final signature in signatures) {
      if (_indexOfBytes(data, signature, xmlEnd, maxStart: zeroEnd) >= 0) {
        return true;
      }
    }
    var total = 0;
    var run = 0;
    var longest = 0;
    for (var i = xmlEnd; i < zeroEnd; i++) {
      if (data[i] != 0) {
        total++;
        run++;
        if (run > longest) longest = run;
      } else {
        run = 0;
      }
    }
    if (longest > 512 || total > 8192) return true;
    // TOC records name real resources as UTF-16 strings whose last
    // dot-segment is a short alphanumeric extension. Watermark debris never
    // matches (e.g. `.\TRACER\` has a path separator after the dot).
    return _tailHasFilenameEntry(data, xmlEnd, zeroEnd);
  }

  static bool _tailHasFilenameEntry(Uint8List data, int start, int end) {
    final pattern = RegExp(r'\.[A-Za-z0-9]');
    for (var i = start; i + 1 < end; i++) {
      // Candidate UTF-16LE run: every other byte zero, printable wide chars.
      if (data[i + 1] != 0) continue;
      final units = <int>[];
      var pos = i;
      while (pos + 1 < end &&
          data[pos + 1] == 0 &&
          data[pos] >= 0x20 &&
          data[pos] < 0x7f &&
          units.length < 64) {
        units.add(data[pos]);
        pos += 2;
      }
      if (units.length >= 6) {
        final text = String.fromCharCodes(units);
        if (pattern.hasMatch(text)) return true;
        // Skip past this run to avoid quadratic rescans.
        i = pos - 2;
      }
    }
    return false;
  }

  static void _zeroRange(Uint8List target, int start, int end) {
    final last = end < target.length ? end : target.length;
    for (var i = start < 0 ? 0 : start; i < last; i++) {
      target[i] = 0;
    }
  }

  static bool _bytesMatch(Uint8List data, int offset, List<int> needle) {
    if (offset < 0 || offset + needle.length > data.length) return false;
    for (var i = 0; i < needle.length; i++) {
      if (data[offset + i] != needle[i]) return false;
    }
    return true;
  }

  static bool _hasConsistentTrailerChain(Uint8List data, List<int> markers) {
    if (markers.length < 3) return false;
    final mtd = ascii.encode(mtdMagic);
    final toc = ascii.encode(tocMagic);
    final mtd2 = markers[0];
    if (!_bytesMatch(data, mtd2, mtd)) return false;
    if (markers[1] != mtd2 + 0x120 || !_bytesMatch(data, markers[1], toc)) {
      return false;
    }
    // MTD2 body: 0xf0 run at +0x108, resource count >= 1 at +0x110, and a
    // plausible payload length at +0x118.
    for (var i = 0; i < 8; i++) {
      if (data[mtd2 + 0x108 + i] != 0xf0) return false;
    }
    final view = ByteData.sublistView(data);
    final resourceCount = view.getUint64(mtd2 + 0x110, Endian.little);
    final payloadLength = view.getUint64(mtd2 + 0x118, Endian.little);
    if (resourceCount < 1 || resourceCount > 4096) return false;
    if (payloadLength == 0 || payloadLength > data.length) return false;
    // The TOC chain must end with an 0xf1 run before the next marker.
    const f1Run = [0xf1, 0xf1, 0xf1, 0xf1, 0xf1, 0xf1, 0xf1, 0xf1];
    return _indexOfBytes(data, f1Run, markers[1], maxStart: markers[2]) >= 0;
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

/// Result of [NicntContainer.inspectTrailer]: which binary trailer markers a
/// container carries and whether their layout is consistent with the declared
/// XML extent.
class NicntTrailerInspection {
  const NicntTrailerInspection({
    required this.isContainer,
    required this.anomalous,
    required this.markerOffsets,
    required this.expectedMtd2Offset,
    required this.expectedToc1Offset,
  });

  final bool isContainer;
  final bool anomalous;
  final List<int> markerOffsets;
  final int expectedMtd2Offset;
  final int expectedToc1Offset;

  String get detail {
    if (!isContainer) return 'Not an NI FC MTD container.';
    if (!anomalous) {
      return markerOffsets.isEmpty
          ? 'No binary trailer markers; header-only container.'
          : 'Trailer markers match the canonical layout: '
                '${markerOffsets.map((o) => '0x${o.toRadixString(16)}').join(', ')}.';
    }
    return 'Trailer markers at '
        '${markerOffsets.map((o) => '0x${o.toRadixString(16)}').join(', ')} '
        'do not match the canonical layout (expected 0x'
        '${expectedMtd2Offset.toRadixString(16)} and 0x'
        '${expectedToc1Offset.toRadixString(16)} for the declared XML extent).';
  }
}
