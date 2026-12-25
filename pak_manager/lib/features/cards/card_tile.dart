import 'package:cupertino_ui/cupertino_ui.dart';

import '../../core/model/vault_card.dart';
import '../../l10n/app_localizations.dart';
import '../shared/secret_text.dart';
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

/// Các dòng chỉ có khoảng trắng ở đầu chuỗi.
final RegExp _leadingBlankLines = RegExp(r'^(?:[^\S\n]*\n)+');

/// Ghi chú như hiện trên card: bỏ dòng trống ở đầu và khoảng trắng ở cuối.
/// Dòng trống cuối không được làm Ghi chú "vượt 3 dòng" mà mở ra chẳng thêm
/// gì; dòng trống đầu không được đẩy nội dung thật ra khỏi 3 dòng thu gọn.
/// Rỗng (kể cả Ghi chú chỉ có khoảng trắng) thì ẩn cả hàng Ghi chú.
String _shownNote(String note) =>
    note.trimRight().replaceFirst(_leadingBlankLines, '');

/// credential-card của S7 (FR-17, DESIGN.md › credential-card): ô
/// `surface-raised` bo [PakRadius.md]; hàng tiêu đề cao [cardTitleRowHeight]
/// (body-emphasis, nút ⋯ `ink-secondary` ở góc phải, UX-DR12), rồi Tên đăng
/// nhập, Mật khẩu, Ghi chú (ẩn khi rỗng). Hairline `separator` thụt
/// [PakSpacing.cellInset] giữa các hàng.
///
/// - Mật khẩu: [revealed] `false` → [cardHiddenPassword] với nhãn trợ năng
///   `card.passwordHidden`; `true` → password-inline tô màu theo loại ký tự,
///   xuống dòng theo ký tự. Nút mắt `accent` ở mép phải hàng, icon là hành
///   động kế tiếp (ẩn → mắt, hiện → mắt gạch chéo), gọi [onToggleReveal].
/// - Ghi chú: subhead, thu gọn tối đa [cardNoteMaxLines] dòng + "…". Chỉ khi
///   thật sự vượt [cardNoteMaxLines] dòng ở bề rộng hiện tại thì bấm được
///   ([onToggleNote], mở hết/thu gọn theo [noteExpanded]); ngắn hơn thì không
///   nhận bấm.
///
/// - Copy (FR-64): nút `doc_on_doc` `accent` ở mép phải hàng Tên đăng nhập
///   ([onCopyUsername]) và hàng Mật khẩu, bên phải nút mắt
///   ([onCopyPassword], chạy cả khi mật khẩu đang ẩn). Nhãn trợ năng `copy`.
///
/// Mật khẩu và Ghi chú hiển thị qua [SecretText] (AD-14, FR-64): không chọn,
/// không kéo, bấm giữ không mở menu; lấy mật khẩu ra chỉ bằng Copy. Trạng
/// thái hiện/mở rộng do nơi dùng giữ (`CardsScreen`), tile không có state.
/// Nút ⋯ (nhãn trợ năng `card.more`) gọi [onMore] để mở S8 (FR-23).
class CardTile extends StatelessWidget {
  const CardTile({
    super.key,
    required this.card,
    required this.revealed,
    required this.noteExpanded,
    required this.onToggleReveal,
    required this.onToggleNote,
    required this.onCopyUsername,
    required this.onCopyPassword,
    required this.onMore,
  });

  final VaultCard card;

  /// Mật khẩu đang hiện.
  final bool revealed;

  /// Ghi chú đang mở rộng (chỉ có tác dụng khi Ghi chú vượt
  /// [cardNoteMaxLines] dòng).
  final bool noteExpanded;

  final VoidCallback onToggleReveal;
  final VoidCallback onToggleNote;

  /// Copy Tên đăng nhập.
  final VoidCallback onCopyUsername;

  /// Copy Mật khẩu gốc (kể cả khi đang ẩn).
  final VoidCallback onCopyPassword;

  /// Bấm ⋯; tham số là context của nút, để đặt menu sát nút.
  final ValueChanged<BuildContext> onMore;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final inkPrimary = CupertinoDynamicColor.resolve(
      PakColors.inkPrimary,
      context,
    );
    final valueStyle = PakTextStyles.body.copyWith(color: inkPrimary);
    final note = _shownNote(card.note);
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
                _MoreButton(label: l10n.cardMore, onPressed: onMore),
              ],
            ),
          ),
          const _Hairline(),
          _FieldRow(
            label: l10n.cardFieldUsername,
            trailing: _CopyButton(
              key: const ValueKey('card.copyUsername'),
              label: l10n.copy,
              onPressed: onCopyUsername,
            ),
            child: Text(card.username, style: valueStyle),
          ),
          const _Hairline(),
          _FieldRow(
            label: l10n.cardFieldPassword,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _RevealButton(
                  revealed: revealed,
                  revealLabel: l10n.pwReveal,
                  hideLabel: l10n.pwHide,
                  onPressed: onToggleReveal,
                ),
                _CopyButton(
                  key: const ValueKey('card.copyPassword'),
                  label: l10n.copy,
                  onPressed: onCopyPassword,
                ),
              ],
            ),
            child: revealed
                ? SecretText.password(card.password)
                : SecretText(
                    cardHiddenPassword,
                    style: valueStyle,
                    semanticsLabel: l10n.cardPasswordHidden,
                  ),
          ),
          if (note.isNotEmpty) ...[
            const _Hairline(),
            _FieldRow(
              label: l10n.cardFieldNote,
              child: _NoteText(
                note: note,
                expanded: noteExpanded,
                style: PakTextStyles.subhead.copyWith(color: inkPrimary),
                onToggle: onToggleNote,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Nút ⋯ của hàng tiêu đề: icon [cardIconSize] `ink-secondary`, vùng chạm
/// [PakSpacing.touchIcon]. Node trợ năng riêng (nút, nhãn `card.more`).
class _MoreButton extends StatelessWidget {
  const _MoreButton({required this.label, required this.onPressed});

  final String label;

  /// Nhận context của chính nút này.
  final ValueChanged<BuildContext> onPressed;

  @override
  Widget build(BuildContext context) {
    void press() => onPressed(context);
    return Semantics(
      container: true,
      button: true,
      label: label,
      onTap: press,
      excludeSemantics: true,
      child: CupertinoButton(
        key: const ValueKey('card.more'),
        padding: EdgeInsets.zero,
        minimumSize: const Size.square(PakSpacing.touchIcon),
        onPressed: press,
        child: Icon(
          CupertinoIcons.ellipsis,
          size: cardIconSize,
          color: CupertinoDynamicColor.resolve(PakColors.inkSecondary, context),
        ),
      ),
    );
  }
}

/// Hàng field: nhãn footnote `ink-secondary` trên, giá trị dưới. Có
/// [trailing] (nút icon [PakSpacing.touchIcon]) thì nút đứng ở mép phải,
/// căn giữa dọc, và hàng bỏ đệm phải (vùng chạm của nút đã là lề).
class _FieldRow extends StatelessWidget {
  const _FieldRow({required this.label, required this.child, this.trailing});

  final String label;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final text = Column(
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
    );
    final trailing = this.trailing;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: cardFieldRowMinHeight),
      child: Padding(
        padding: EdgeInsets.only(
          left: PakSpacing.cellInset,
          right: trailing == null ? PakSpacing.cellInset : 0,
          top: cardFieldRowPadding,
          bottom: cardFieldRowPadding,
        ),
        child: trailing == null
            ? text
            : Row(
                children: [
                  Expanded(child: text),
                  trailing,
                ],
              ),
      ),
    );
  }
}

/// Nút mắt của hàng Mật khẩu: icon [cardIconSize] `accent`, vùng chạm
/// [PakSpacing.touchIcon]. Node trợ năng riêng (nút, nhãn `pw.reveal` /
/// `pw.hide` theo hành động kế tiếp), như nút mắt của `SecretField`.
class _RevealButton extends StatelessWidget {
  const _RevealButton({
    required this.revealed,
    required this.revealLabel,
    required this.hideLabel,
    required this.onPressed,
  });

  final bool revealed;
  final String revealLabel;
  final String hideLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      label: revealed ? hideLabel : revealLabel,
      onTap: onPressed,
      excludeSemantics: true,
      child: CupertinoButton(
        key: const ValueKey('card.reveal'),
        padding: EdgeInsets.zero,
        minimumSize: const Size.square(PakSpacing.touchIcon),
        onPressed: onPressed,
        child: Icon(
          revealed ? CupertinoIcons.eye_slash : CupertinoIcons.eye,
          size: cardIconSize,
          color: CupertinoDynamicColor.resolve(PakColors.accent, context),
        ),
      ),
    );
  }
}

/// Nút Copy của một hàng field: icon `doc_on_doc` [cardIconSize] `accent`,
/// vùng chạm [PakSpacing.touchIcon]. Node trợ năng riêng (nút, nhãn `copy`).
class _CopyButton extends StatelessWidget {
  const _CopyButton({super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      label: label,
      onTap: onPressed,
      excludeSemantics: true,
      child: CupertinoButton(
        padding: EdgeInsets.zero,
        minimumSize: const Size.square(PakSpacing.touchIcon),
        onPressed: onPressed,
        child: Icon(
          CupertinoIcons.doc_on_doc,
          size: cardIconSize,
          color: CupertinoDynamicColor.resolve(PakColors.accent, context),
        ),
      ),
    );
  }
}

/// Ghi chú trên card. Đo bằng [TextPainter] ở bề rộng thật: chỉ khi vượt
/// [cardNoteMaxLines] dòng mới bọc vùng bấm (cả bề rộng hàng) và node trợ
/// năng nút có cờ `expanded`; ngắn hơn thì là chữ trơn, không `onTap`.
/// [note] đã qua [_shownNote]: dòng trống đầu/cuối không tính, cũng không
/// hiển thị.
class _NoteText extends StatelessWidget {
  const _NoteText({
    required this.note,
    required this.expanded,
    required this.style,
    required this.onToggle,
  });

  final String note;
  final bool expanded;
  final TextStyle style;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final overflows = _exceedsMaxLines(context, note, constraints.maxWidth);
        final text = SecretText(
          note,
          style: style,
          maxLines: overflows && expanded ? null : cardNoteMaxLines,
        );
        if (!overflows) {
          return text;
        }
        return Semantics(
          container: true,
          button: true,
          expanded: expanded,
          onTap: onToggle,
          child: GestureDetector(
            key: const ValueKey('card.note'),
            behavior: HitTestBehavior.opaque,
            // Hành động tap đã có ở node Semantics bên ngoài; để nguyên thì
            // hai onTap xung đột và tách thành node con không cờ nút.
            excludeFromSemantics: true,
            onTap: onToggle,
            // Không có đối thủ thì bấm giữ rồi thả vẫn tính là tap; nhận
            // bấm giữ (không làm gì) để bấm giữ không mở/thu Ghi chú.
            onLongPress: _ignoreLongPress,
            child: SizedBox(width: constraints.maxWidth, child: text),
          ),
        );
      },
    );
  }

  static void _ignoreLongPress() {}

  /// Cùng kiểu chữ như `Text` sẽ vẽ (DefaultTextStyle + chữ đậm hệ thống +
  /// cỡ chữ hệ thống), nên số dòng đo khớp số dòng hiện.
  bool _exceedsMaxLines(BuildContext context, String shown, double maxWidth) {
    var effective = DefaultTextStyle.of(context).style.merge(style);
    if (MediaQuery.boldTextOf(context)) {
      effective = effective.merge(const TextStyle(fontWeight: FontWeight.bold));
    }
    final painter = TextPainter(
      text: TextSpan(text: shown, style: effective),
      maxLines: cardNoteMaxLines,
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
    )..layout(maxWidth: maxWidth);
    final exceeded = painter.didExceedMaxLines;
    painter.dispose();
    return exceeded;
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
