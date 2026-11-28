import 'package:cupertino_ui/cupertino_ui.dart';

import '../../core/model/vault_card.dart';
import '../../l10n/app_localizations.dart';
import '../shared/theme/pak_colors.dart';
import '../shared/theme/pak_radius.dart';
import '../shared/theme/pak_spacing.dart';
import '../shared/theme/pak_text_styles.dart';

/// Chiều cao hàng tiêu đề của credential-card.
const double cardTitleRowHeight = 48;

/// Chiều cao tối thiểu của một hàng field trên credential-card.
const double cardFieldRowMinHeight = 56;

/// Đệm dọc của hàng field trên credential-card.
const double cardFieldRowPadding = PakSpacing.s2;

/// Số dòng Ghi chú tối đa khi thu gọn (FR-17).
const int cardNoteMaxLines = 3;

/// Cỡ icon trong card (UX-DR6).
const double cardIconSize = 22;

/// Mật khẩu ẩn: 8 chấm cố định, không lộ độ dài (FR-17).
const String cardHiddenPassword = '••••••••';

/// credential-card của S7 (FR-17, DESIGN.md › credential-card): ô
/// `surface-raised` bo [PakRadius.md]; hàng tiêu đề cao [cardTitleRowHeight]
/// (body-emphasis, nút ⋯ `ink-secondary` ở góc phải, UX-DR12), rồi Tên đăng nhập, Mật khẩu (luôn
/// [cardHiddenPassword]), Ghi chú (subhead, tối đa [cardNoteMaxLines] dòng +
/// "…", ẩn khi rỗng). Hairline `separator` thụt [PakSpacing.cellInset] giữa
/// các hàng.
///
/// Chữ là `Text` thường: không chọn được, bấm giữ không mở menu (FR-64).
/// Story này chưa có mắt/Copy (3.2, 3.3) và nút ⋯ chưa mở S8 (3.5).
class CardTile extends StatelessWidget {
  const CardTile({super.key, required this.card});

  final VaultCard card;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final inkPrimary = CupertinoDynamicColor.resolve(
      PakColors.inkPrimary,
      context,
    );
    final valueStyle = PakTextStyles.body.copyWith(color: inkPrimary);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: CupertinoDynamicColor.resolve(PakColors.surfaceRaised, context),
        borderRadius: BorderRadius.circular(PakRadius.md),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: cardTitleRowHeight,
            child: Row(
              children: [
                const SizedBox(width: PakSpacing.cellInset),
                Expanded(
                  child: Text(
                    card.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: PakTextStyles.bodyEmphasis.copyWith(
                      color: inkPrimary,
                    ),
                  ),
                ),
                // Chưa có menu nên ẩn khỏi trình đọc màn hình (không để lộ
                // một nút không tên, không làm gì); story 3.5 thêm nhãn khi
                // có menu S8 (Sửa/Xóa).
                ExcludeSemantics(
                  child: CupertinoButton(
                    key: const ValueKey('card.more'),
                    padding: EdgeInsets.zero,
                    minimumSize: const Size.square(PakSpacing.touchIcon),
                    onPressed: _openMenu,
                    child: Icon(
                      CupertinoIcons.ellipsis,
                      size: cardIconSize,
                      color: CupertinoDynamicColor.resolve(
                        PakColors.inkSecondary,
                        context,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const _Hairline(),
          _FieldRow(
            label: l10n.cardFieldUsername,
            child: Text(card.username, style: valueStyle),
          ),
          const _Hairline(),
          _FieldRow(
            label: l10n.cardFieldPassword,
            child: Text(cardHiddenPassword, style: valueStyle),
          ),
          if (card.note.isNotEmpty) ...[
            const _Hairline(),
            _FieldRow(
              label: l10n.cardFieldNote,
              child: Text(
                card.note,
                maxLines: cardNoteMaxLines,
                overflow: TextOverflow.ellipsis,
                style: PakTextStyles.subhead.copyWith(color: inkPrimary),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Chưa làm gì cho tới story 3.5.
  static void _openMenu() {}
}

/// Hàng field: nhãn footnote `ink-secondary` trên, giá trị dưới.
class _FieldRow extends StatelessWidget {
  const _FieldRow({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: cardFieldRowMinHeight),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: PakSpacing.cellInset,
          vertical: cardFieldRowPadding,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: PakTextStyles.footnote.copyWith(
                color: CupertinoDynamicColor.resolve(
                  PakColors.inkSecondary,
                  context,
                ),
              ),
            ),
            child,
          ],
        ),
      ),
    );
  }
}

/// Hairline `separator` thụt [PakSpacing.cellInset] bên trái.
class _Hairline extends StatelessWidget {
  const _Hairline();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: PakSpacing.cellInset),
      child: ColoredBox(
        color: CupertinoDynamicColor.resolve(PakColors.separator, context),
        child: SizedBox(height: 1 / MediaQuery.devicePixelRatioOf(context)),
      ),
    );
  }
}
