import 'package:cupertino_ui/cupertino_ui.dart';

import '../../l10n/app_localizations.dart';
import '../shared/content_column.dart';
import '../shared/theme/pak_colors.dart';
import '../shared/theme/pak_radius.dart';
import '../shared/theme/pak_spacing.dart';
import '../shared/theme/pak_text_styles.dart';

/// Chiều cao ô tìm kiếm (UX-DR27).
const double cardSearchHeight = 36;

/// Cỡ icon kính lúp.
const double cardSearchGlyph = 18;

/// Cỡ icon nút xóa (x).
const double cardSearchClearGlyph = 17;

/// Khoảng giữa kính lúp và chữ.
const double cardSearchGlyphGap = 6;

/// search-bar của S7 (UX-DR27, UX-DR33): dải nền `surface-base` nối liền
/// nav-bar, đệm dưới 8; ô cao [cardSearchHeight] bo [PakRadius.md] nền
/// `fill-search`, kính lúp, placeholder `search.placeholder`, nút x khi có
/// chữ.
///
/// Từ khóa là bản rõ (AD-22): tắt autofill, gợi ý và học từ của bàn phím.
class CardSearchBar extends StatelessWidget {
  const CardSearchBar({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.onChanged,
  });

  /// Do màn S7 giữ, để từ khóa sống cùng cây phiên.
  final TextEditingController controller;

  /// Do màn S7 giữ, để bỏ focus khi rời màn.
  final FocusNode focusNode;

  /// Gọi ở mỗi thay đổi, kể cả khi bấm nút x (với chuỗi rỗng).
  final ValueChanged<String> onChanged;

  void _clear() {
    controller.clear();
    onChanged('');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    Color resolve(Color color) => CupertinoDynamicColor.resolve(color, context);
    final secondary = resolve(PakColors.inkSecondary);
    final field = CupertinoTextField(
      key: const ValueKey('cards.search'),
      controller: controller,
      focusNode: focusNode,
      autocorrect: false,
      enableSuggestions: false,
      enableIMEPersonalizedLearning: false,
      autofillHints: null,
      smartDashesType: SmartDashesType.disabled,
      smartQuotesType: SmartQuotesType.disabled,
      textInputAction: TextInputAction.search,
      onChanged: onChanged,
      maxLines: 1,
      placeholder: l10n.searchPlaceholder,
      placeholderStyle: PakTextStyles.body.copyWith(color: secondary),
      style: PakTextStyles.body.copyWith(color: resolve(PakColors.inkPrimary)),
      cursorColor: resolve(PakColors.accent),
      padding: const EdgeInsets.symmetric(horizontal: cardSearchGlyphGap),
      decoration: BoxDecoration(
        color: resolve(PakColors.fillSearch),
        borderRadius: BorderRadius.circular(PakRadius.md),
      ),
      prefix: Padding(
        padding: const EdgeInsets.only(left: PakSpacing.s2),
        child: Icon(
          CupertinoIcons.search,
          size: cardSearchGlyph,
          color: secondary,
        ),
      ),
      suffixMode: OverlayVisibilityMode.editing,
      // Node riêng để trình đọc màn hình chọn được nút, không gộp vào ô.
      suffix: Semantics(
        key: const ValueKey('cards.search.clear'),
        container: true,
        button: true,
        label: l10n.searchClear,
        onTap: _clear,
        excludeSemantics: true,
        child: CupertinoButton(
          padding: const EdgeInsets.only(right: PakSpacing.s2),
          alignment: Alignment.centerRight,
          minimumSize: const Size(PakSpacing.touchIcon, cardSearchHeight),
          onPressed: _clear,
          child: Icon(
            CupertinoIcons.xmark_circle_fill,
            size: cardSearchClearGlyph,
            color: secondary,
          ),
        ),
      ),
    );
    return ColoredBox(
      color: resolve(PakColors.surfaceBase),
      // Dải nằm trên cùng: vùng an toàn dưới thuộc về danh sách.
      child: MediaQuery.removePadding(
        context: context,
        removeBottom: true,
        child: ContentColumn(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              PakSpacing.margin,
              0,
              PakSpacing.margin,
              PakSpacing.s2,
            ),
            child: SizedBox(height: cardSearchHeight, child: field),
          ),
        ),
      ),
    );
  }
}
