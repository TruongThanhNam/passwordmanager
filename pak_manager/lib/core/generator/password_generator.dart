import 'dart:math' as math show ln2, log;
import 'dart:typed_data';

import '../crypto/random_source.dart';
import '../crypto/wipe.dart';
import '../model/generator_model.dart';
import '../model/settings.dart';

/// Ngưỡng entropy (bit) của FR-34: dưới [mediumStrengthBits] là Low, từ
/// [highStrengthBits] là High.
const double mediumStrengthBits = 50;
const double highStrengthBits = 80;

/// Số byte lấy mỗi lần từ [RandomSource]; thường một khối đủ cho một mật khẩu.
const int _randomBlockBytes = 256;

/// Sinh mật khẩu theo [criteria] (FR-29, FR-30, FR-32, AD-16): mỗi loại đang
/// bật góp một ký tự, phần còn lại lấy đều từ hợp các loại, rồi xáo
/// Fisher–Yates. Mọi lựa chọn lấy từ [random] qua [randomBelow].
///
/// Từng lựa chọn không thiên lệch, nhưng vì mỗi loại góp sẵn một ký tự nên
/// loại ít ký tự (chữ số) xuất hiện nhiều hơn so với bốc đều từ hợp các loại.
///
/// Ném [RangeError] khi độ dài ngoài [genLengthMin]–[genLengthMax] (lỗi lập
/// trình: `SettingsStore` không bao giờ giữ giá trị đó).
String generatePassword(GenSettings criteria, RandomSource random) {
  final length = RangeError.checkValueInInterval(
    criteria.length,
    genLengthMin,
    genLengthMax,
    'criteria.length',
  );
  final sets = _activeSets(criteria);
  final all = sets.join();
  final chars = Uint8List(length);
  final bytes = _RandomBytes(random);
  try {
    for (var i = 0; i < length; i++) {
      final set = i < sets.length ? sets[i] : all;
      chars[i] = set.codeUnitAt(randomBelow(bytes.next, set.length));
    }
    for (var i = length - 1; i > 0; i--) {
      final j = randomBelow(bytes.next, i + 1);
      final swapped = chars[i];
      chars[i] = chars[j];
      chars[j] = swapped;
    }
    return String.fromCharCodes(chars);
  } finally {
    wipe(chars);
    bytes.dispose();
  }
}

/// Phát từng byte của [RandomSource], lấy theo khối [_randomBlockBytes].
///
/// Mỗi lần gọi libsodium cấp phát một vùng nhớ có trang bảo vệ, chỉ được giải
/// phóng khi GC chạy, nên không gọi cho từng byte. Mỗi byte chỉ phát một lần;
/// khối đã dùng được ghi đè bằng 0 (AD-22).
final class _RandomBytes {
  _RandomBytes(this._random);

  final RandomSource _random;
  Uint8List _block = Uint8List(0);
  int _used = 0;

  int next() {
    if (_used == _block.length) {
      wipe(_block);
      _block = _random.bytes(_randomBlockBytes);
      _used = 0;
    }
    return _block[_used++];
  }

  void dispose() => wipe(_block);
}

/// Số nguyên phân bố đều trong `[0, max)`, với `1 ≤ max ≤ 256`; [nextByte] trả
/// một byte ngẫu nhiên mới ở mỗi lần gọi.
///
/// Rejection sampling: bỏ các byte từ bội số lớn nhất của [max] không vượt
/// quá 256 trở lên, nên phép chia lấy dư sau đó không thiên lệch.
int randomBelow(int Function() nextByte, int max) {
  RangeError.checkValueInInterval(max, 1, 256, 'max');
  final limit = 256 - 256 % max;
  while (true) {
    final byte = nextByte();
    if (byte < limit) {
      return byte % max;
    }
  }
}

/// Entropy FR-34 của [criteria] (bit): độ dài × log₂(tổng số ký tự thuộc các
/// loại đang bật). Tắt hết thì tính theo chữ thường, đúng bộ ký tự được dùng.
/// Đây là cận trên: ký tự bắt buộc của từng loại làm entropy thật thấp hơn,
/// rõ nhất ở mật khẩu rất ngắn.
double generatorEntropyBits(GenSettings criteria) {
  final size = _activeSets(criteria).fold(0, (sum, set) => sum + set.length);
  return criteria.length * math.log(size) / math.ln2;
}

/// Xếp mức FR-34 theo số bit entropy.
GeneratorStrength strengthForBits(double bits) {
  if (bits >= highStrengthBits) {
    return GeneratorStrength.high;
  }
  if (bits >= mediumStrengthBits) {
    return GeneratorStrength.medium;
  }
  return GeneratorStrength.low;
}

/// Các bộ ký tự đang dùng; tắt hết thì chỉ chữ thường (FR-30).
List<String> _activeSets(GenSettings criteria) {
  final sets = [
    if (criteria.lower) genLowerChars,
    if (criteria.upper) genUpperChars,
    if (criteria.digits) genDigitChars,
    if (criteria.special) genSpecialChars,
  ];
  return sets.isEmpty ? const [genLowerChars] : sets;
}
