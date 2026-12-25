import '../core/crypto/random_source.dart';
import '../core/generator/password_generator.dart';
import '../core/model/generator_model.dart';
import '../core/model/settings.dart';
import 'settings_store.dart';

/// Sinh mật khẩu và giữ bộ tiêu chí dùng chung cho màn hình Tạo mật khẩu và
/// sheet trong form card (FR-35).
///
/// - Tiêu chí nằm ở trường `gen` của `settings`; [SettingsStore] là nguồn sự
///   thật và là lối ghi duy nhất (AD-13).
/// - Chip của sheet ánh xạ 123 ↔ `digits`, ABC ↔ `upper`, !@# ↔ `special`.
///   Sheet luôn dùng chữ thường và không đọc/ghi `lower` (AD-20):
///   [sheetCriteria] luôn bật `lower`, [updateSheet] không nhận `lower`.
/// - Service sống lâu hơn phiên nên không giữ mật khẩu đã sinh (AD-22).
final class GeneratorService {
  GeneratorService(this._random, this._settings);

  final RandomSource _random;
  final SettingsStore _settings;

  /// Tiêu chí ở màn hình Tạo mật khẩu.
  GenSettings get screenCriteria => _settings.current.gen;

  /// Tiêu chí ở sheet: như màn hình nhưng luôn có chữ thường (FR-30).
  GenSettings get sheetCriteria => screenCriteria.copyWith(lower: true);

  /// Đổi tiêu chí từ màn hình; tham số bỏ trống giữ nguyên. Trả `false` và
  /// không đổi gì khi [length] ngoài 4–99; `true` cả khi giá trị mới trùng
  /// giá trị cũ.
  bool updateScreen({
    int? length,
    bool? upper,
    bool? lower,
    bool? digits,
    bool? special,
  }) => _update(
    (gen) => gen.copyWith(
      length: length,
      upper: upper,
      lower: lower,
      digits: digits,
      special: special,
    ),
  );

  /// Đổi tiêu chí từ sheet; `lower` của màn hình giữ nguyên. Kết quả như
  /// [updateScreen].
  bool updateSheet({int? length, bool? upper, bool? digits, bool? special}) =>
      _update(
        (gen) => gen.copyWith(
          length: length,
          upper: upper,
          digits: digits,
          special: special,
        ),
      );

  /// Mật khẩu mới theo [criteria] ([screenCriteria] hoặc [sheetCriteria]).
  String generate(GenSettings criteria) => generatePassword(criteria, _random);

  /// Độ mạnh FR-34 của mật khẩu sinh theo [criteria].
  GeneratorStrength strengthOf(GenSettings criteria) =>
      strengthForBits(generatorEntropyBits(criteria));

  bool _update(GenSettings Function(GenSettings gen) change) =>
      _settings.update((s) => s.copyWith(gen: change(s.gen)));
}
