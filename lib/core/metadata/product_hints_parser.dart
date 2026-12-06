import 'dart:convert';
import 'dart:typed_data';

import 'package:kontakt_library_manager/core/models/kontakt_library.dart';
import 'package:xml/xml.dart';

class ProductHintsException implements Exception {
  const ProductHintsException(this.message);

  final String message;

  @override
  String toString() => message;
}

class ProductHintsParser {
  const ProductHintsParser();

  static final RegExp _bareAmpersandPattern = RegExp(
    r'&(?!(?:amp|lt|gt|quot|apos|#\d+|#x[0-9a-fA-F]+);)',
  );

  /// Makes a Name / RegKey safe as a Windows file and registry name. Only
  /// characters Windows forbids are replaced; inner spacing is kept exactly
  /// (vendor identities such as `EDM Drumstep  Vol. 1` contain double spaces
  /// and Kontakt matches them literally against Native Access).
  static String sanitizeSafeComponent(String raw) {
    var value = raw
        .replaceAll(RegExp(r'[\x00-\x1f\x7f]'), ' ')
        .replaceAll(':', ' - ')
        .replaceAll(RegExp(r'[<>"/\\|?*]'), ' ')
        .trim();
    while (value.endsWith('.') || value.endsWith(' ')) {
      value = value.substring(0, value.length - 1);
    }
    if (value == '.' || value == '..') return '';
    if (value.length > 240) value = value.substring(0, 240).trimRight();
    return value;
  }

  static String buildCanonicalXml({
    required String name,
    required String regKey,
    required String snpid,
    String? company,
    String? upid,
    String? hu,
    String? jdx,
    String authSystem = 'RAS2',
    int visibility = 3,
    String? minimumKontaktVersion,
  }) {
    final builder = XmlBuilder();
    builder.processing('xml', 'version="1.0" encoding="UTF-8" standalone="no"');
    builder.element(
      'ProductHints',
      attributes: const {'spec': '1.0.16'},
      nest: () {
        builder.element(
          'Product',
          attributes: const {'version': '1'},
          nest: () {
            if (upid != null && upid.trim().isNotEmpty) {
              builder.element('UPID', nest: upid.trim());
            }
            builder.element('Name', nest: name);
            builder.element('Type', nest: 'Content');
            builder.element(
              'Relevance',
              nest: () {
                builder.element(
                  'Application',
                  attributes: {
                    'nativeContent': 'true',
                    if (minimumKontaktVersion != null &&
                        minimumKontaktVersion.trim().isNotEmpty)
                      'minVersion': minimumKontaktVersion.trim(),
                  },
                  nest: 'kontakt',
                );
              },
            );
            builder.element('PoweredBy', nest: 'Kontakt');
            builder.element('Visibility', nest: '1');
            builder.element(
              'Company',
              nest: (company == null || company.trim().isEmpty)
                  ? name
                  : company.trim(),
            );
            builder.element('AuthSystem', nest: authSystem);
            builder.element('SNPID', nest: snpid);
            builder.element('RegKey', nest: regKey);
            builder.element('Icon', nest: 'kontakt');
            builder.element(
              'ProductSpecific',
              nest: () {
                if (hu != null && hu.trim().isNotEmpty) {
                  builder.element('HU', nest: hu.trim());
                }
                if (jdx != null && jdx.trim().isNotEmpty) {
                  builder.element('JDX', nest: jdx.trim());
                }
                builder.element(
                  'Visibility',
                  attributes: const {'type': 'Number'},
                  nest: '$visibility',
                );
              },
            );
          },
        );
      },
    );
    // Pretty printing normalizes text by default; keep leaf values (Name,
    // RegKey, …) byte-exact so identities like `EDM Drumstep  Vol. 1` survive.
    return builder.buildDocument().toXmlString(
      pretty: true,
      preserveWhitespace: (node) =>
          node is XmlElement &&
          node.children.every((child) => child is XmlText),
    );
  }

  String rewriteXmlIdentity(
    String sourceXml, {
    required String name,
    required String regKey,
    required String snpid,
    String? company,
    String? upid,
    String? hu,
    String? jdx,
    String? authSystem,
    String? minimumKontaktVersion,
  }) {
    try {
      final extracted = _extractProductHints(sourceXml);
      final root = extracted.document.rootElement;
      final directProducts = root.childElements
          .where((element) => element.name.local == 'Product')
          .toList();
      if (directProducts.length != 1) {
        return buildCanonicalXml(
          name: name,
          regKey: regKey,
          snpid: snpid,
          company: company,
          upid: upid,
          hu: hu,
          jdx: jdx,
          authSystem: authSystem ?? 'RAS2',
          minimumKontaktVersion: minimumKontaktVersion,
        );
      }
      final product = directProducts.single;
      // Remove any nested <Product> nodes outside the primary Product so
      // MSXML6's /ProductHints/Product XPath sees a single product node.
      _setOrInsertChildText(product, 'Name', name);
      _setOrInsertChildText(product, 'RegKey', regKey);
      _setOrInsertChildText(product, 'SNPID', snpid);
      if (company != null &&
          company.trim().isNotEmpty &&
          _value(product, 'Company').isEmpty) {
        _setOrInsertChildText(product, 'Company', company.trim());
      }
      if (upid != null && upid.trim().isNotEmpty) {
        _setOrInsertChildText(product, 'UPID', upid.trim());
      }
      if (authSystem != null && authSystem.trim().isNotEmpty) {
        _setOrInsertChildText(product, 'AuthSystem', authSystem.trim());
      }
      if ((hu?.isNotEmpty ?? false) || (jdx?.isNotEmpty ?? false)) {
        var specific = product.childElements
            .where((e) => e.name.local == 'ProductSpecific')
            .firstOrNull;
        if (specific == null) {
          specific = XmlElement(XmlName('ProductSpecific'));
          product.children.add(specific);
        }
        if (hu != null && hu.isNotEmpty) {
          _setOrInsertChildText(specific, 'HU', hu);
        }
        if (jdx != null && jdx.isNotEmpty) {
          _setOrInsertChildText(specific, 'JDX', jdx);
        }
        _setOrInsertChildText(specific, 'Visibility', '3');
        specific.childElements
            .firstWhere((e) => e.name.local == 'Visibility')
            .setAttribute('type', 'Number');
      }
      final serialized = root.toXmlString();
      final declaration =
          extracted.declaration ??
          '<?xml version="1.0" encoding="UTF-8" standalone="no" ?>';
      return '$declaration\n$serialized';
    } on ProductHintsException {
      return buildCanonicalXml(
        name: name,
        regKey: regKey,
        snpid: snpid,
        company: company,
        upid: upid,
        hu: hu,
        jdx: jdx,
        authSystem: authSystem ?? 'RAS2',
        minimumKontaktVersion: minimumKontaktVersion,
      );
    }
  }

  void _setOrInsertChildText(XmlElement parent, String tagName, String value) {
    for (final child in parent.childElements) {
      if (child.name.local == tagName) {
        child.children
          ..clear()
          ..add(XmlText(value));
        return;
      }
    }
    parent.children.add(
      XmlElement(XmlName(tagName), const [], [XmlText(value)]),
    );
  }

  ProductMetadata parseBytes(Uint8List bytes) {
    return parseDocumentBytes(bytes).metadata;
  }

  ProductMetadata parseText(String source) {
    return parseDocumentText(source).metadata;
  }

  ProductHintsDocument parseDocumentBytes(Uint8List bytes) {
    return parseDocumentText(_decodeBytes(bytes));
  }

  ProductHintsDocument parseContainerDocumentBytes(
    Uint8List bytes, {
    String? fallbackName,
  }) {
    final decoded = _decodeBytes(bytes);
    try {
      final strictDoc = parseDocumentText(decoded);
      final safeName = sanitizeSafeComponent(strictDoc.metadata.name);
      final safeRegKey = sanitizeSafeComponent(strictDoc.metadata.regKey);
      if (safeName.isNotEmpty &&
          safeRegKey.isNotEmpty &&
          (safeName != strictDoc.metadata.name ||
              safeRegKey != strictDoc.metadata.regKey)) {
        final updatedMetadata = strictDoc.metadata.copyWith(
          name: safeName,
          regKey: safeRegKey,
        );
        return ProductHintsDocument(
          metadata: updatedMetadata,
          xml: rewriteXmlIdentity(
            strictDoc.xml,
            name: safeName,
            regKey: safeRegKey,
            snpid: strictDoc.metadata.snpid,
          ),
        );
      }
      return strictDoc;
    } on ProductHintsException {
      return _parseLenientContainerDocument(
        decoded,
        fallbackName: fallbackName,
      );
    }
  }

  ProductHintsDocument _parseLenientContainerDocument(
    String source, {
    String? fallbackName,
  }) {
    final extracted = _extractProductHints(source);
    final root = extracted.document.rootElement;
    final directProducts = root.childElements
        .where((element) => element.name.local == 'Product')
        .toList();
    final products = directProducts.isNotEmpty
        ? directProducts
        : extracted.document.findAllElements('Product').toList();
    if (products.isEmpty) {
      throw const ProductHintsException(
        'No se encontró Product en ProductHints.',
      );
    }
    final product = products.first;
    final rawName = _value(product, 'Name');
    final rawRegKey = _value(product, 'RegKey');
    final rawSnpid = _value(product, 'SNPID');

    final effectiveRawName = rawName.isNotEmpty
        ? rawName
        : (fallbackName?.trim() ?? '');
    if (effectiveRawName.isEmpty) {
      throw const ProductHintsException('La metadata no contiene Name válido.');
    }
    _validateFilenameValue(effectiveRawName, 'Name');
    if (rawRegKey.isNotEmpty) {
      _validateFilenameValue(rawRegKey, 'RegKey');
    }

    final cleanName = sanitizeSafeComponent(effectiveRawName);
    final cleanRegKey = sanitizeSafeComponent(
      rawRegKey.isNotEmpty ? rawRegKey : cleanName,
    );
    if (cleanName.isEmpty || cleanRegKey.isEmpty) {
      throw const ProductHintsException(
        'La metadata no contiene Name y RegKey válidos.',
      );
    }
    final cleanSnpid = sanitizeSafeComponent(rawSnpid);
    final effectiveSnpid = cleanSnpid.isNotEmpty ? cleanSnpid : '000';

    String? minimumVersion;
    final applications = <String>{};
    for (final application in product.findAllElements('Application')) {
      if (_isInsideNestedProductBlock(application, stopAt: product)) continue;
      final applicationName = application.innerText.trim().toLowerCase();
      if (applicationName.isNotEmpty) applications.add(applicationName);
      if (applicationName == 'kontakt') {
        minimumVersion = _nullable(application.getAttribute('minVersion'));
      }
    }

    final metadata = ProductMetadata(
      name: cleanName,
      regKey: cleanRegKey,
      snpid: effectiveSnpid,
      visibility: int.tryParse(_productSpecificValue(product, 'Visibility')),
      hu: _nullable(_value(product, 'HU')),
      jdx: _nullable(_value(product, 'JDX')),
      upid: _nullable(_value(product, 'UPID')),
      authSystem: _nullable(_value(product, 'AuthSystem')),
      minimumKontaktVersion: minimumVersion,
      productType: _nullable(_value(product, 'Type')),
      company: _nullable(_value(product, 'Company')),
      poweredBy: _nullable(_value(product, 'PoweredBy')),
      icon: _nullable(_value(product, 'Icon')),
      applications: Set<String>.unmodifiable(applications),
    );

    final xml = rewriteXmlIdentity(
      extracted.declaration == null
          ? extracted.fragment
          : '${extracted.declaration}\n${extracted.fragment}',
      name: cleanName,
      regKey: cleanRegKey,
      snpid: effectiveSnpid,
      company: metadata.company,
      upid: metadata.upid,
    );

    return ProductHintsDocument(metadata: metadata, xml: xml);
  }

  ProductHintsDocument parseDocumentText(String source) {
    final extracted = _extractProductHints(source);
    final products = extracted.document.findAllElements('Product').toList();
    if (products.length != 1) {
      throw ProductHintsException(
        'Se esperaba exactamente un producto y se encontraron ${products.length}.',
      );
    }

    final metadata = _metadataFromProduct(products.single, strict: true);
    if (metadata == null) {
      throw const ProductHintsException(
        'La metadata no contiene Name, RegKey y SNPID válidos.',
      );
    }
    // Keep the original ProductHints bytes intact. Reformatting can drop
    // attributes, ordering, or whitespace that Kontakt uses when resolving
    // library files from Service Center XML.
    return ProductHintsDocument(
      metadata: metadata,
      xml: extracted.declaration == null
          ? extracted.fragment
          : '${extracted.declaration}\n${extracted.fragment}',
    );
  }

  List<ProductMetadata> parseCatalogText(String source) {
    final extracted = _extractProductHints(source);
    final products = <ProductMetadata>[];
    for (final product in extracted.document.findAllElements('Product')) {
      final metadata = _metadataFromProduct(product, strict: false);
      if (metadata == null) continue;
      products.add(metadata);
    }
    return products;
  }

  List<ProductMetadata> parseCatalogBytes(Uint8List bytes) {
    return parseCatalogText(_decodeBytes(bytes));
  }

  String _decodeBytes(Uint8List bytes) {
    final utf8Text = utf8.decode(bytes, allowMalformed: true);
    if (utf8Text.contains('<ProductHints')) return utf8Text;

    final utf16Le = _tryDecodeUtf16(bytes, littleEndian: true);
    if (utf16Le != null && utf16Le.contains('<ProductHints')) return utf16Le;

    final utf16Be = _tryDecodeUtf16(bytes, littleEndian: false);
    if (utf16Be != null && utf16Be.contains('<ProductHints')) return utf16Be;

    return utf8Text;
  }

  String? _tryDecodeUtf16(Uint8List bytes, {required bool littleEndian}) {
    if (bytes.length < 28) return null;
    // Scan both even and odd alignments in case a binary header has an odd
    // byte count before an embedded UTF-16 XML section.
    for (final parity in const [0, 1]) {
      if (bytes.length - parity < 2) continue;
      final codeUnits = Uint16List((bytes.length - parity) ~/ 2);
      var out = 0;
      for (var i = parity; i + 1 < bytes.length; i += 2) {
        final lo = bytes[i];
        final hi = bytes[i + 1];
        codeUnits[out++] = littleEndian ? (lo | (hi << 8)) : ((lo << 8) | hi);
      }
      final text = String.fromCharCodes(codeUnits);
      if (text.contains('<ProductHints') && text.contains('</ProductHints>')) {
        return text;
      }
    }
    return null;
  }

  _ExtractedProductHints _extractProductHints(String source) {
    final start = source.indexOf('<ProductHints');
    final endMarker = '</ProductHints>';
    final end = source.indexOf(endMarker, start < 0 ? 0 : start);
    if (start < 0 || end < 0) {
      throw const ProductHintsException('No se encontró ProductHints.');
    }

    var fragment = source
        .substring(start, end + endMarker.length)
        .replaceAll(RegExp(r'[\x00-\x08\x0b\x0c\x0e-\x1f]'), '');
    final declaration = RegExp(
      r'''<\?xml[^>]*\?>''',
    ).firstMatch(source.substring(0, start))?.group(0);

    late final XmlDocument document;
    try {
      document = XmlDocument.parse(fragment);
    } on XmlParserException catch (error) {
      final sanitized = fragment.replaceAll(_bareAmpersandPattern, '&amp;');
      if (sanitized != fragment) {
        try {
          final repaired = XmlDocument.parse(sanitized);
          return _ExtractedProductHints(
            document: repaired,
            fragment: sanitized,
            declaration: declaration,
          );
        } on XmlParserException {
          // Fall through to report the original XML parse failure.
        }
      }
      throw ProductHintsException('ProductHints contiene XML inválido: $error');
    }
    return _ExtractedProductHints(
      document: document,
      fragment: fragment,
      declaration: declaration,
    );
  }

  ProductMetadata? _metadataFromProduct(
    XmlElement product, {
    required bool strict,
  }) {
    final name = _value(product, 'Name');
    final regKey = _value(product, 'RegKey');
    final snpid = _value(product, 'SNPID');
    if (name.isEmpty || regKey.isEmpty || snpid.isEmpty) {
      if (strict) {
        throw const ProductHintsException(
          'La metadata no contiene Name, RegKey y SNPID válidos.',
        );
      }
      return null;
    }
    try {
      _validateFilenameValue(name, 'Name');
      _validateFilenameValue(regKey, 'RegKey');
    } on ProductHintsException {
      if (strict) rethrow;
      return null;
    }
    String? minimumVersion;
    final applications = <String>{};
    for (final application in product.findAllElements('Application')) {
      if (_isInsideNestedProductBlock(application, stopAt: product)) continue;
      final applicationName = application.innerText.trim().toLowerCase();
      if (applicationName.isNotEmpty) applications.add(applicationName);
      if (applicationName == 'kontakt') {
        minimumVersion = _nullable(application.getAttribute('minVersion'));
      }
    }

    return ProductMetadata(
      name: name,
      regKey: regKey,
      snpid: snpid,
      visibility: int.tryParse(_productSpecificValue(product, 'Visibility')),
      hu: _nullable(_value(product, 'HU')),
      jdx: _nullable(_value(product, 'JDX')),
      upid: _nullable(_value(product, 'UPID')),
      authSystem: _nullable(_value(product, 'AuthSystem')),
      minimumKontaktVersion: minimumVersion,
      productType: _nullable(_value(product, 'Type')),
      company: _nullable(_value(product, 'Company')),
      poweredBy: _nullable(_value(product, 'PoweredBy')),
      icon: _nullable(_value(product, 'Icon')),
      applications: Set<String>.unmodifiable(applications),
    );
  }

  String _value(XmlElement parent, String name) {
    for (final child in parent.childElements) {
      if (child.name.local == name) return child.innerText.trim();
    }
    for (final element in parent.findAllElements(name)) {
      if (_isInsideNestedProductBlock(element, stopAt: parent)) continue;
      return element.innerText.trim();
    }
    return '';
  }

  bool _isInsideNestedProductBlock(
    XmlElement element, {
    required XmlElement stopAt,
  }) {
    XmlNode? cursor = element.parent;
    while (cursor != null && !identical(cursor, stopAt)) {
      if (cursor is XmlElement) {
        final tag = cursor.name.local.toLowerCase();
        if (tag == 'factorylibrary' ||
            tag == 'flavour' ||
            tag == 'productfamily' ||
            tag == 'upgrades') {
          return true;
        }
      }
      cursor = cursor.parent;
    }
    return false;
  }

  String _productSpecificValue(XmlElement product, String name) {
    for (final element in product.childElements) {
      if (element.name.local != 'ProductSpecific') continue;
      for (final value in element.childElements) {
        if (value.name.local == name) return value.innerText.trim();
      }
    }
    return '';
  }

  String? _nullable(String? value) {
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  void _validateFilenameValue(String value, String field) {
    if (value == '.' ||
        value == '..' ||
        value.contains('/') ||
        value.contains('\\') ||
        value.contains('\n') ||
        value.contains('\r')) {
      throw ProductHintsException(
        '$field contiene caracteres de ruta no seguros.',
      );
    }
  }
}

class ProductHintsDocument {
  const ProductHintsDocument({required this.metadata, required this.xml});

  final ProductMetadata metadata;
  final String xml;
}

class _ExtractedProductHints {
  const _ExtractedProductHints({
    required this.document,
    required this.fragment,
    required this.declaration,
  });

  final XmlDocument document;
  final String fragment;
  final String? declaration;
}
