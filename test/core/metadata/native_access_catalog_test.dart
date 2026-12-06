import 'package:flutter_test/flutter_test.dart';
import 'package:kontakt_library_manager/core/metadata/native_access_catalog.dart';
import 'package:kontakt_library_manager/core/models/kontakt_library.dart';

void main() {
  test('indexes Kontakt catalog products and ignores plugins', () {
    const catalog = '''
<ProductHints>
  <Product>
    <Name>Session Guitarist - Electric Mint</Name>
    <RegKey>Session Guitarist - Electric Mint</RegKey>
    <SNPID>K54</SNPID>
    <Type>Content</Type>
    <Relevance><Application>Kontakt</Application></Relevance>
  </Product>
  <Product>
    <Name>Arturia Plugin</Name>
    <RegKey>Arturia Plugin</RegKey>
    <SNPID>A01</SNPID>
    <Type>Plugin</Type>
    <Relevance><Application>Kontakt</Application></Relevance>
  </Product>
</ProductHints>
''';

    final index = NativeAccessCatalog.parse(catalog);

    expect(
      index
          .find(name: 'Session Guitarist - Electric Mint')
          ?.isKontaktLibraryMetadata,
      isTrue,
    );
    expect(index.find(name: 'Arturia Plugin'), isNull);
    expect(index.find(name: 'Missing Library'), isNull);
  });

  test('does not override libraries that already have individual XML', () {
    final catalog = NativeAccessCatalog.parse('''
<ProductHints>
  <Product>
    <Name>FANTHASY</Name>
    <RegKey>FANTHASY</RegKey>
    <SNPID>za8</SNPID>
    <Type>Content</Type>
    <Relevance><Application>Kontakt</Application></Relevance>
  </Product>
</ProductHints>
''');
    const library = KontaktLibrary(
      id: 'fanthasy',
      name: 'FANTHASY',
      regKey: 'FANTHASY',
      snpid: 'za8',
      sources: {RegistrationSource.serviceCenter},
    );

    final applied = catalog.applyTo(const [library]).single;

    expect(applied.sources, equals({RegistrationSource.serviceCenter}));
    expect(applied.hasNativeAccessCatalog, isFalse);
  });

  test('covers discovered libraries that match the catalog', () {
    final catalog = NativeAccessCatalog.parse('''
<ProductHints>
  <Product>
    <Name>Session Guitarist - Electric Mint</Name>
    <RegKey>Session Guitarist - Electric Mint</RegKey>
    <SNPID>K54</SNPID>
    <Type>Content</Type>
    <Relevance><Application minVersion="6.7.0">Kontakt</Application></Relevance>
  </Product>
</ProductHints>
''');
    const library = KontaktLibrary(
      id: 'mint',
      name: 'Session Guitarist - Electric Mint',
      sources: {RegistrationSource.installedProducts},
    );

    final applied = catalog.applyTo(const [library]).single;

    expect(applied.hasNativeAccessCatalog, isTrue);
    expect(applied.snpid, 'K54');
    expect(applied.minimumKontaktVersion, '6.7.0');
  });

  test('flags custom SNPID mismatch against NativeAccess.xml catalog', () {
    final catalog = NativeAccessCatalog.parse('''
<ProductHints>
  <Product>
    <Name>Sultan Strings</Name>
    <RegKey>Sultan Strings</RegKey>
    <SNPID>P66</SNPID>
    <Type>Content</Type>
    <Relevance><Application>Kontakt</Application></Relevance>
  </Product>
  <Product>
    <Name>Guitar Rig 3</Name>
    <RegKey>Guitar Rig 3</RegKey>
    <SNPID>175176177</SNPID>
    <Type>App</Type>
  </Product>
</ProductHints>
''');
    const mismatched = KontaktLibrary(
      id: 'sultan-strings',
      name: 'Sultan Strings',
      regKey: 'Sultan Strings',
      snpid: '174',
      sources: {
        RegistrationSource.serviceCenter,
        RegistrationSource.windowsRegistry,
      },
    );
    const colliding = KontaktLibrary(
      id: 'custom-drums',
      name: 'Custom Open Drums',
      regKey: 'Custom Open Drums',
      snpid: '175',
      sources: {
        RegistrationSource.serviceCenter,
        RegistrationSource.windowsRegistry,
      },
    );
    const openKontakt = KontaktLibrary(
      id: 'elements-kepler',
      name: 'Elements Kepler',
      regKey: 'Elements Kepler',
      snpid: '111',
      sources: {
        RegistrationSource.serviceCenter,
        RegistrationSource.windowsRegistry,
      },
    );

    final results = catalog.applyTo(const [mismatched, colliding, openKontakt]);

    expect(results[0].catalogSnpid, 'P66');
    expect(
      results[0].issues.map((issue) => issue.code),
      contains('catalog_snpid_mismatch'),
    );
    expect(results[1].catalogConflictOwner, 'Guitar Rig 3');
    expect(
      results[1].issues.map((issue) => issue.code),
      contains('catalog_snpid_collision'),
    );
    expect(results[2].issues, isEmpty);
  });

  test('a registration that differs from Native Access only in spacing is '
      'reported precisely (EDM Drumstep  Vol. 1)', () {
    final catalog = NativeAccessCatalog.parse('''
<ProductHints>
  <Product>
    <Name>EDM Drumstep  Vol. 1</Name>
    <RegKey>EDM Drumstep  Vol. 1</RegKey>
    <SNPID>2d3</SNPID>
    <Type>Content</Type>
    <Relevance><Application>Kontakt</Application></Relevance>
  </Product>
</ProductHints>
''');
    const collapsed = KontaktLibrary(
      id: 'edm',
      name: 'EDM Drumstep Vol. 1',
      regKey: 'EDM Drumstep Vol. 1',
      snpid: '2d3',
      sources: {
        RegistrationSource.serviceCenter,
        RegistrationSource.windowsRegistry,
      },
    );
    const exact = KontaktLibrary(
      id: 'edm2',
      name: 'EDM Drumstep  Vol. 1',
      regKey: 'EDM Drumstep  Vol. 1',
      snpid: '2d3',
      sources: {
        RegistrationSource.serviceCenter,
        RegistrationSource.windowsRegistry,
      },
    );

    final results = catalog.applyTo(const [collapsed, exact]);

    expect(results[0].issues.map((issue) => issue.code), [
      'identity_spacing_mismatch',
    ]);
    expect(results[0].catalogConflictOwner, 'EDM Drumstep  Vol. 1');
    expect(results[1].issues, isEmpty);
  });
}
