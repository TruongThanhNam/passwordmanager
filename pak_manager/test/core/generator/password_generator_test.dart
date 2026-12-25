import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pak_manager/core/crypto/random_source.dart';
import 'package:pak_manager/core/generator/password_generator.dart';
import 'package:pak_manager/core/model/generator_model.dart';
import 'package:pak_manager/core/model/settings.dart';

import '../vault_fixture.dart';

/// Nguồn giả tái lập được; giữ lại mọi buffer đã trả để kiểm việc xóa.
final class _SeededRandomSource implements RandomSource {
  _SeededRandomSource(int seed) : _random = Random(seed);

  final Random _random;
  final buffers = <Uint8List>[];

  @override
  Uint8List bytes(int length) {
    // Byte ≥ 1 để buffer chưa xóa không trông giống buffer đã xóa.
    final out = Uint8List.fromList([
      for (var i = 0; i < length; i++) 1 + _random.nextInt(255),
    ]);
    buffers.add(out);
    return out;
  }
}

/// Cỡ khối mà bộ sinh lấy từ [RandomSource].
const _blockBytes = 256;

/// Nguồn chỉ có một khối, bắt đầu bằng [bytes]; phần còn lại là 255.
QueueRandomSource _script(List<int> bytes) => QueueRandomSource([
  Uint8List(_blockBytes)
    ..fillRange(0, _blockBytes, 255)
    ..setAll(0, bytes),
]);

/// Trả đúng các khối đã cho, không sao chép, để kiểm việc xóa.
final class _BlockRandomSource implements RandomSource {
  _BlockRandomSource(this.blocks);

  final List<Uint8List> blocks;
  int served = 0;

  @override
  Uint8List bytes(int length) {
    final block = blocks[served++];
    expect(block, hasLength(length));
    return block;
  }
}

/// Mọi tổ hợp bật/tắt của 4 loại, ở độ dài [length].
List<GenSettings> _allTypeCombinations(int length) => [
  for (var mask = 0; mask < 16; mask++)
    GenSettings(
      length: length,
      lower: mask & 1 != 0,
      upper: mask & 2 != 0,
      digits: mask & 4 != 0,
      special: mask & 8 != 0,
    ),
];

bool _hasAny(String password, String set) =>
    password.split('').any(set.contains);

void main() {
  group('randomBelow', () {
    test('ad16_random_below_is_exactly_uniform_over_accepted_bytes', () {
      // Mọi kích thước dùng thật: bộ ký tự (10–91) và bước xáo (2–99).
      for (var max = 1; max <= 99; max++) {
        final counts = List.filled(max, 0);
        var rejected = 0;
        for (var byte = 0; byte < 256; byte++) {
          // Byte bị loại thì phải đọc thêm; byte 0 luôn được nhận.
          final bytes = [byte, 0];
          final value = randomBelow(() => bytes.removeAt(0), max);
          if (bytes.isEmpty) {
            rejected++;
          } else {
            counts[value]++;
          }
        }
        expect(counts.toSet(), {256 ~/ max}, reason: 'max $max');
        expect(rejected, 256 % max, reason: 'max $max');
      }
    });

    test('ad16_random_below_rejects_max_outside_1_256', () {
      expect(() => randomBelow(() => 0, 0), throwsRangeError);
      expect(() => randomBelow(() => 0, 257), throwsRangeError);
      expect(randomBelow(() => 255, 256), 255);
    });
  });

  group('generatePassword', () {
    test('fr30_special_set_is_exact', () {
      expect(genSpecialChars, '~!@#\$%^&*+-/.,\\{}[]();:?<>"\'_');
      expect(genSpecialChars.split('').toSet(), hasLength(29));
      expect(genLowerChars.split('').toSet(), hasLength(26));
      expect(genUpperChars, genLowerChars.toUpperCase());
      expect(genDigitChars, '0123456789');
    });

    test('fr29_fr32_every_length_and_type_combination', () {
      final random = _SeededRandomSource(41);
      for (var length = genLengthMin; length <= genLengthMax; length++) {
        for (final criteria in _allTypeCombinations(length)) {
          final password = generatePassword(criteria, random);
          final reason = '$criteria';

          expect(password, hasLength(length), reason: reason);
          final noneOn =
              !criteria.lower &&
              !criteria.upper &&
              !criteria.digits &&
              !criteria.special;
          for (final (set, on) in [
            (genLowerChars, criteria.lower || noneOn),
            (genUpperChars, criteria.upper),
            (genDigitChars, criteria.digits),
            (genSpecialChars, criteria.special),
          ]) {
            // Đang bật thì có ít nhất một, đang tắt thì không có ký tự nào.
            expect(_hasAny(password, set), on, reason: reason);
          }
        }
      }
    });

    test('fr30_all_types_off_uses_lowercase_only', () {
      const off = GenSettings(
        length: 99,
        upper: false,
        lower: false,
        digits: false,
        special: false,
      );

      expect(
        generatePassword(off, _SeededRandomSource(7)),
        matches(RegExp(r'^[a-z]{99}$')),
      );
    });

    test('fr32_ad16_required_characters_reach_every_order', () {
      // Độ dài 4 bật cả 4 loại: chỉ còn 4 ký tự bắt buộc a A 0 ~. Mọi bộ
      // lựa chọn của Fisher–Yates (4 × 3 × 2) phải cho một hoán vị riêng.
      final criteria = GenSettings.defaults.copyWith(length: 4);
      final seen = <String>{};
      for (var i = 0; i < 4; i++) {
        for (var j = 0; j < 3; j++) {
          for (var k = 0; k < 2; k++) {
            final random = _script([0, 0, 0, 0, i, j, k]);
            seen.add(generatePassword(criteria, random));
            expect(random.requested, [_blockBytes]);
          }
        }
      }

      expect(seen, hasLength(24));
      expect(seen.map((p) => (p.split('')..sort()).join()).toSet(), {
        (['a', 'A', '0', '~']..sort()).join(),
      });
    });

    test('fr32_ad16_shuffle_covers_whole_password_within_bounds', () {
      const criteria = GenSettings(
        length: 6,
        upper: false,
        lower: true,
        digits: true,
        special: false,
      );
      // Trước khi xáo: a0bcde. Các byte xáo 5, 5, 4, 2 bằng hoặc vượt giới hạn
      // i + 1 của bước đó, nên kết quả đổi nếu bốc j từ cả chuỗi (thiên lệch)
      // hoặc chỉ xáo các ký tự bắt buộc.
      final random = _script([0, 0, 1, 2, 3, 4, 0, 5, 5, 4, 2]);

      expect(generatePassword(criteria, random), 'bdc0ea');
    });

    test('ad16_remaining_characters_come_from_union_of_types', () {
      const criteria = GenSettings(
        length: 4,
        upper: false,
        lower: true,
        digits: true,
        special: false,
      );
      // Bắt buộc a, 0; phần còn lại lấy từ 36 ký tự: chỉ số 25 = z, 35 = 9.
      // Byte 252 bị loại (256 − 256 % 36 = 252). Xáo giữ nguyên vị trí.
      final random = _script([0, 0, 25, 252, 35, 3, 2, 1]);

      expect(generatePassword(criteria, random), 'a0z9');
    });

    test('ad22_random_buffers_are_wiped', () {
      final random = _SeededRandomSource(3);

      generatePassword(GenSettings.defaults, random);

      expect(random.buffers, isNotEmpty);
      expect(random.buffers.expand((b) => b), everyElement(0));
    });

    test('ad16_ad22_used_up_block_is_wiped_and_replaced', () {
      const criteria = GenSettings(
        length: 4,
        upper: false,
        lower: true,
        digits: false,
        special: false,
      );
      // Khối đầu toàn byte bị loại (255 ≥ 256 − 256 % 26), nên phải lấy khối
      // thứ hai: a b c d, xáo giữ nguyên vị trí.
      final random = _BlockRandomSource([
        Uint8List(_blockBytes)..fillRange(0, _blockBytes, 255),
        Uint8List(_blockBytes)
          ..fillRange(0, _blockBytes, 255)
          ..setAll(0, [0, 1, 2, 3, 3, 2, 1]),
      ]);

      expect(generatePassword(criteria, random), 'abcd');
      expect(random.served, 2);
      expect(random.blocks.expand((b) => b), everyElement(0));
    });

    test('fr29_length_outside_4_99_throws', () {
      for (final length in [0, genLengthMin - 1, genLengthMax + 1]) {
        expect(
          () => generatePassword(
            GenSettings.defaults.copyWith(length: length),
            _SeededRandomSource(1),
          ),
          throwsRangeError,
          reason: '$length',
        );
      }
    });
  });

  group('độ mạnh', () {
    GeneratorStrength strength(GenSettings criteria) =>
        strengthForBits(generatorEntropyBits(criteria));

    const lowerOnly = GenSettings(
      length: 16,
      upper: false,
      lower: true,
      digits: false,
      special: false,
    );

    test('fr34_thresholds_at_50_and_80_bits', () {
      // Không tổ hợp loại × độ dài nào cho đúng 50 hay 80 bit, nên ca biên
      // kiểm thẳng phép xếp mức.
      expect(strengthForBits(49.999), GeneratorStrength.low);
      expect(strengthForBits(50), GeneratorStrength.medium);
      expect(strengthForBits(79.999), GeneratorStrength.medium);
      expect(strengthForBits(80), GeneratorStrength.high);
    });

    test('fr34_entropy_is_length_times_log2_of_enabled_characters', () {
      // 91 = 26 + 26 + 10 + 29.
      expect(
        generatorEntropyBits(GenSettings.defaults),
        closeTo(16 * log(91) / ln2, 1e-9),
      );
      expect(generatorEntropyBits(lowerOnly), closeTo(75.207, 0.001));
      expect(
        generatorEntropyBits(
          lowerOnly.copyWith(lower: false, digits: true, length: 10),
        ),
        closeTo(33.219, 0.001),
      );
    });

    test('fr34_criteria_nearest_to_thresholds', () {
      // Các tổ hợp sát ngưỡng nhất trong mọi loại × độ dài 4–99.
      final cases = [
        // Chữ số, dài 15: 49,83 bit.
        (
          lowerOnly.copyWith(lower: false, digits: true, length: 15),
          GeneratorStrength.low,
        ),
        // Chữ thường + hoa + đặc biệt (81), dài 8: 50,72 bit.
        (
          lowerOnly.copyWith(upper: true, special: true, length: 8),
          GeneratorStrength.medium,
        ),
        // Chữ thường, dài 17: 79,91 bit.
        (lowerOnly.copyWith(length: 17), GeneratorStrength.medium),
        // Chữ thường + đặc biệt (55), dài 14: 80,94 bit.
        (lowerOnly.copyWith(special: true, length: 14), GeneratorStrength.high),
      ];
      for (final (criteria, expected) in cases) {
        expect(strength(criteria), expected, reason: '$criteria');
      }
      expect(strength(GenSettings.defaults), GeneratorStrength.high);
    });

    test('fr30_fr34_all_types_off_counts_as_lowercase', () {
      expect(
        generatorEntropyBits(lowerOnly.copyWith(lower: false)),
        generatorEntropyBits(lowerOnly),
      );
    });
  });

  group('libsodium', () {
    late RandomSource random;
    setUpAll(() async => random = SodiumRandomSource(await initSodium()));

    test('nfr06_generates_from_libsodium_randombytes', () {
      final first = generatePassword(GenSettings.defaults, random);

      expect(first, hasLength(16));
      expect(generatePassword(GenSettings.defaults, random), isNot(first));
    });
  });
}
