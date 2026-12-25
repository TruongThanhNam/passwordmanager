import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';

import '../../core/model/settings.dart';
import '../../l10n/app_localizations.dart';
import '../shared/pak_buttons.dart';
import '../shared/theme/pak_colors.dart';
import '../shared/theme/pak_radius.dart';
import '../shared/theme/pak_spacing.dart';
import '../shared/theme/pak_text_styles.dart';

/// Chiều cao một giá trị trên bánh xe, cũng là chiều cao dải chọn.
const double lengthPickerItemExtent = 32;

/// Số giá trị thấy được cùng lúc.
const int lengthPickerVisibleItems = 7;

/// Khoảng đáy tối thiểu của panel (vùng home indicator trong mock); vùng an
/// toàn của máy cao hơn thì theo máy.
const double lengthPickerBottomInset = 34;

/// Độ cong bánh xe; `squeeze` 1 để đúng [lengthPickerVisibleItems] giá trị.
const double _diameterRatio = 1.5;

/// S15 — nội dung panel chọn độ dài mật khẩu (UX-DR18): thanh trên chỉ có
/// "Xong" bên phải, bánh xe [genLengthMin]–[genLengthMax], dải chọn
/// `surface-muted`. Nền, bo góc và cử chỉ đóng do `ModalPresenter.showPanel`.
///
/// [onChanged] báo số đang nằm ở dải chọn mỗi khi nó đổi, kể cả lúc bánh xe
/// còn quay; nơi mở panel giữ số cuối và áp dụng khi panel đóng.
class LengthPicker extends StatefulWidget {
  const LengthPicker({
    super.key,
    required this.initial,
    required this.onChanged,
    required this.onDone,
  });

  /// Độ dài hiện tại, trong [genLengthMin]–[genLengthMax].
  final int initial;
  final ValueChanged<int> onChanged;

  /// Bấm "Xong".
  final VoidCallback onDone;

  @override
  State<LengthPicker> createState() => _LengthPickerState();
}

class _LengthPickerState extends State<LengthPicker> {
  late final FixedExtentScrollController _wheel = FixedExtentScrollController(
    initialItem: widget.initial - genLengthMin,
  );

  @override
  void dispose() {
    _wheel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Semantics(
      container: true,
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: l10n.generatorLength,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: PakSpacing.margin),
            child: Align(
              alignment: Alignment.centerRight,
              heightFactor: 1,
              child: PakTextButton(
                key: const ValueKey('lengthPicker.done'),
                label: l10n.commonDone,
                alignment: Alignment.centerRight,
                onPressed: widget.onDone,
              ),
            ),
          ),
          // Màn quá thấp thì bánh xe co lại, panel không tràn.
          Flexible(
            child: SizedBox(
              height: lengthPickerItemExtent * lengthPickerVisibleItems,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: PakSpacing.margin,
                    ),
                    child: Container(
                      key: const ValueKey('lengthPicker.band'),
                      height: lengthPickerItemExtent,
                      decoration: BoxDecoration(
                        color: CupertinoDynamicColor.resolve(
                          PakColors.surfaceMuted,
                          context,
                        ),
                        borderRadius: BorderRadius.circular(PakRadius.sm),
                      ),
                    ),
                  ),
                  Positioned.fill(child: _fade(_picker(context))),
                ],
              ),
            ),
          ),
          SizedBox(
            height: math.max(
              lengthPickerBottomInset,
              MediaQuery.paddingOf(context).bottom,
            ),
          ),
        ],
      ),
    );
  }

  Widget _picker(BuildContext context) {
    final style = PakTextStyles.body.copyWith(
      color: CupertinoDynamicColor.resolve(PakColors.inkPrimary, context),
    );
    return CupertinoPicker.builder(
      scrollController: _wheel,
      itemExtent: lengthPickerItemExtent,
      diameterRatio: _diameterRatio,
      squeeze: 1,
      // Dải chọn nằm dưới chữ (màu đục), nên vẽ riêng ở trên.
      selectionOverlay: null,
      childCount: genLengthMax - genLengthMin + 1,
      onSelectedItemChanged: (index) => widget.onChanged(genLengthMin + index),
      itemBuilder: (context, index) =>
          Center(child: Text('${genLengthMin + index}', style: style)),
    );
  }

  /// Mờ dần theo khoảng cách tới dải chọn. `CupertinoPicker` đã làm mờ đều
  /// mọi giá trị ngoài dải còn ~0,45; lớp này giảm tiếp hai giá trị ngoài
  /// còn ~0,34 và ~0,21 (mock: 0,3 và 0,14).
  static Widget _fade(Widget child) => ShaderMask(
    blendMode: BlendMode.dstIn,
    shaderCallback: (bounds) => const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        Color(0x33000000),
        Color(0xFF000000),
        Color(0xFF000000),
        Color(0x33000000),
      ],
      stops: [0, 2.2 / 7, 4.8 / 7, 1],
    ).createShader(bounds),
    child: child,
  );
}
