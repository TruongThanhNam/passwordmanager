import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pak_manager/core/crypto/random_source.dart';
import 'package:pak_manager/core/io/atomic_file_writer.dart';
import 'package:pak_manager/core/model/generator_model.dart';
import 'package:pak_manager/core/model/settings.dart';
import 'package:pak_manager/services/generator_service.dart';
import 'package:pak_manager/services/settings_store.dart';

import '../support/port_fakes.dart';
import '../support/sandbox.dart';

/// Nguồn giả trả byte tăng dần.
final class _CountingRandomSource implements RandomSource {
  int _next = 0;

  @override
  Uint8List bytes(int length) =>
      Uint8List.fromList([for (var i = 0; i < length; i++) _next++ & 0xff]);
}

void main() {
  late SettingsStore settings;
  late GeneratorService service;

  setUp(() {
    settings = SettingsStore.inMemory();
    addTearDown(settings.dispose);
    service = GeneratorService(_CountingRandomSource(), settings);
  });

  test('fr35_first_use_has_all_types_on_and_length_16', () {
    const expected = GenSettings(
      length: 16,
      upper: true,
      lower: true,
      digits: true,
      special: true,
    );

    expect(service.screenCriteria, expected);
    expect(service.sheetCriteria, expected);
  });

  test('fr35_criteria_survive_app_restart', () async {
    final sandbox = Directory.systemTemp.createTempSync('pak_generator_');
    addTearDown(() => deleteSandbox(sandbox));
    final path = '${sandbox.path}${Platform.pathSeparator}settings';
    final writer = AtomicFileWriter(RecordingFileSync());
    final before = await SettingsStore.load(path, writer);
    addTearDown(before.dispose);

    final updated = GeneratorService(
      _CountingRandomSource(),
      before,
    ).updateScreen(length: 24, lower: false, special: false);
    await before.flush();

    expect(updated, isTrue);
    final after = await SettingsStore.load(path, writer);
    addTearDown(after.dispose);
    expect(
      GeneratorService(_CountingRandomSource(), after).screenCriteria,
      const GenSettings(
        length: 24,
        upper: true,
        lower: false,
        digits: true,
        special: false,
      ),
    );
  });

  test('fr35_screen_updates_each_field_alone', () {
    const d = GenSettings.defaults;
    final cases = <(bool Function(), GenSettings)>[
      (() => service.updateScreen(length: 30), d.copyWith(length: 30)),
      (() => service.updateScreen(upper: false), d.copyWith(upper: false)),
      (() => service.updateScreen(lower: false), d.copyWith(lower: false)),
      (() => service.updateScreen(digits: false), d.copyWith(digits: false)),
      (() => service.updateScreen(special: false), d.copyWith(special: false)),
    ];
    for (final (update, expected) in cases) {
      settings.update((s) => s.copyWith(gen: d));

      expect(update(), isTrue);
      expect(settings.current, Settings.defaults.copyWith(gen: expected));
    }
  });

  test('fr35_ad20_sheet_chips_map_and_never_touch_lower', () {
    for (final lower in [true, false]) {
      final base = GenSettings.defaults.copyWith(lower: lower);
      final cases = <(bool Function(), GenSettings)>[
        (() => service.updateSheet(length: 40), base.copyWith(length: 40)),
        (
          () => service.updateSheet(digits: false),
          base.copyWith(digits: false),
        ),
        (() => service.updateSheet(upper: false), base.copyWith(upper: false)),
        (
          () => service.updateSheet(special: false),
          base.copyWith(special: false),
        ),
      ];
      for (final (update, expected) in cases) {
        settings.update((s) => s.copyWith(gen: base));

        expect(update(), isTrue);
        expect(service.screenCriteria, expected);
        expect(service.sheetCriteria, expected.copyWith(lower: true));
      }
    }
  });

  test('fr30_sheet_always_generates_lowercase', () {
    service.updateScreen(lower: false, special: false);

    expect(
      service.generate(service.screenCriteria),
      matches(RegExp(r'^[A-Z0-9]{16}$')),
    );
    expect(
      service.generate(service.sheetCriteria),
      matches(RegExp(r'^(?=.*[a-z])[A-Za-z0-9]{16}$')),
    );

    // Bỏ cả 3 chip: chỉ chữ thường.
    service.updateSheet(upper: false, digits: false);
    expect(
      service.generate(service.sheetCriteria),
      matches(RegExp(r'^[a-z]{16}$')),
    );
  });

  test('fr29_length_outside_4_99_is_rejected_without_change', () {
    for (final length in [genLengthMin - 1, genLengthMax + 1]) {
      expect(service.updateScreen(length: length), isFalse);
      expect(service.updateSheet(length: length), isFalse);
    }

    expect(settings.current, Settings.defaults);
  });

  test('fr35_same_value_is_accepted_without_notifying', () {
    var notified = 0;
    settings.addListener(() => notified++);

    expect(service.updateScreen(length: 16, upper: true), isTrue);
    expect(service.updateSheet(digits: true), isTrue);
    expect(notified, 0);
  });

  test('fr34_strength_uses_the_given_criteria', () {
    // Màn hình chỉ bật chữ số, dài 15: 49,8 bit. Sheet cộng thêm chữ thường
    // (36 ký tự): 77,5 bit.
    service.updateScreen(
      length: 15,
      upper: false,
      lower: false,
      special: false,
    );

    expect(service.strengthOf(service.screenCriteria), GeneratorStrength.low);
    expect(service.strengthOf(service.sheetCriteria), GeneratorStrength.medium);
  });
}
