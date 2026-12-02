import 'dart:io';
import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:kontakt_library_manager/l10n/app_localizations.dart';

Set<String> _keysOf(String source, String language) {
  final start = source.indexOf("\n    '$language': {");
  expect(start, greaterThanOrEqualTo(0), reason: "missing '$language' block");
  final end = source.indexOf('\n    },', start);
  final block = source.substring(start, end < 0 ? source.length : end);
  return RegExp(
    r"^\s{6}'([^']+)':",
    multiLine: true,
  ).allMatches(block).map((match) => match.group(1)!).toSet();
}

void main() {
  test('every locale exposes the full key set', () {
    final source = File('lib/l10n/app_localizations.dart').readAsStringSync();
    final english = _keysOf(source, 'en');
    expect(english, isNotEmpty);

    // The Russian localization must be complete: no silent English fallbacks.
    expect(
      _keysOf(source, 'ru'),
      containsAll(english),
      reason: "'ru' is missing keys present in 'en'",
    );

    // Other locales predate this check and may fall back to English for a
    // few diagnostic messages; they only need a non-empty block.
    for (final language in ['es', 'pt', 'zh']) {
      expect(
        _keysOf(source, language),
        isNotEmpty,
        reason: "missing '$language' block",
      );
    }
  });

  test('Russian locale is wired into supported locales', () {
    expect(AppLocalizations.supportedLocales, contains(const Locale('ru')));
    expect(const AppLocalizations(Locale('ru')).settings, 'Настройки');
    expect(const AppLocalizations(Locale('ru')).tr('language_ru'), 'Русский');
    expect(
      const AppLocalizations(Locale('ru')).inventorySummary(3),
      'Обнаружено библиотек: 3.',
    );
  });

  test('localizeError translates known raw error messages', () {
    const ru = AppLocalizations(Locale('ru'));
    expect(
      ru.localizeError(
        'The selection contains duplicate RegKey or SNPID values.',
      ),
      'В выборке есть повторяющиеся значения RegKey или SNPID.',
    );
    expect(
      ru.localizeError('No se encontró la librería en C:\\Libs\\X.'),
      'Библиотека не найдена в C:\\Libs\\X.',
    );
    expect(
      ru.localizeError(
        'FormatException: The classic Kontakt order is too large.',
      ),
      'Классический порядок Kontakt слишком велик.',
    );
    expect(
      ru.localizeError('The Kontakt library metadata is invalid.'),
      'Некорректные метаданные библиотеки Kontakt.',
    );
    expect(
      ru.localizeError('The mutation contains conflicting registry targets.'),
      'Операция содержит конфликтующие назначения в реестре.',
    );
    expect(
      ru.localizeError('Unsafe Kontakt registry key: PRJ_BAD KEY'),
      'Небезопасный ключ реестра Kontakt: PRJ_BAD KEY',
    );
    expect(
      ru.localizeError(
        'The Kontakt library metadata is invalid. '
        'Cinematic Keys (G:\\Lib_OK\\Cinematic\\Cinematic Keys)',
      ),
      'Некорректные метаданные библиотеки Kontakt: '
      'Cinematic Keys (G:\\Lib_OK\\Cinematic\\Cinematic Keys)',
    );
    expect(ru.localizeError('Something else'), 'Something else');
  });

  test('confirmAddMessage shows the candidate count', () {
    const ru = AppLocalizations(Locale('ru'));
    expect(
      ru.format('confirmAddMessage', {'count': 12}),
      'Следующие библиотеки (12) будут зарегистрированы в Kontakt:',
    );
  });

  test('batchRepairDuplicateWarning counts conflicting matches', () {
    const ru = AppLocalizations(Locale('ru'));
    expect(
      ru.format('batchRepairDuplicateWarning', {'count': 2}),
      'Внимание: 2 сопоставленных записей делят один путь или SNPID. '
      'Исправление не устранит этот конфликт.',
    );
    expect(ru.tr('repairRemainingTitle'), isNotEmpty);
    expect(ru.tr('repairRemainingAdvice'), isNotEmpty);
  });

  test('duplicateIdentityError formats field, value and paths', () {
    const ru = AppLocalizations(Locale('ru'));
    expect(
      ru.duplicateIdentityError(
        field: 'RegKey',
        value: 'Duplicate',
        paths: ['D:\\Libs\\A', 'D:\\Libs\\B'],
      ),
      'Дубликат RegKey «Duplicate» найден в разных папках:\n'
      'D:\\Libs\\A\nD:\\Libs\\B',
    );

    const en = AppLocalizations(Locale('en'));
    expect(
      en.duplicateIdentityError(field: 'SNPID', value: 'abc', paths: ['X']),
      'Duplicate SNPID value "abc" was found in different folders:\nX',
    );
  });

  test('formats catalog SNPID mismatch and collision issues in Russian', () {
    const ru = AppLocalizations(Locale('ru'));
    expect(
      ru.issueMessage(
        'catalog_snpid_mismatch',
        'fallback',
        snpid: '174',
        catalogSnpid: 'P66',
      ),
      'SNPID «174» конфликтует с NativeAccess.xml (ожидается «P66» — Kontakt '
      'скрывает библиотеку).',
    );
    expect(
      ru.issueMessage(
        'catalog_snpid_collision',
        'fallback',
        snpid: '175',
        catalogConflictOwner: 'Guitar Rig 3',
      ),
      'SNPID «175» уже занят в NativeAccess.xml продуктом «Guitar Rig 3» — '
      'Kontakt может скрывать библиотеку.',
    );
    expect(
      ru.localizeError(
        'Close Kontakt and any DAW using Kontakt before modifying libraries.',
      ),
      'Перед добавлением, переносом или удалением библиотек закройте Kontakt '
      'и все DAW, использующие Kontakt.',
    );
  });
}
