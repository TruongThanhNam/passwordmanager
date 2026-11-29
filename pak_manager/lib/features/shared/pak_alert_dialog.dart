import 'package:cupertino_ui/cupertino_ui.dart';

import 'pak_buttons.dart';
import 'theme/pak_colors.dart';
import 'theme/pak_radius.dart';
import 'theme/pak_spacing.dart';
import 'theme/pak_text_styles.dart';

/// Bề rộng alert-dialog (DESIGN.md › alert-dialog).
const double pakAlertWidth = 270;

/// Đệm trên của tiêu đề alert-dialog.
const double pakAlertTopInset = 19;

/// Đệm dưới khối chữ, trên hairline của hàng nút.
const double pakAlertBottomInset = 19;

/// Khe giữa tiêu đề và thân.
const double pakAlertTitleToBody = 4;

/// Một nút trong hàng nút của [PakAlertDialog].
final class PakAlertAction {
  const PakAlertAction({
    required this.label,
    required this.onPressed,
    this.emphasis = false,
  });

  final String label;
  final VoidCallback onPressed;

  /// `true` = body-emphasis (nút hủy/an toàn, DESIGN.md › alert-dialog).
  final bool emphasis;
}

/// alert-dialog dáng iOS (S12 và các hộp thoại sau mở qua `ModalPresenter`):
/// rộng [pakAlertWidth], bo [PakRadius.alert], nền `surface-raised`; tiêu đề
/// body-emphasis, thân footnote `ink-primary` (có thể không có); hàng nút
/// cao [PakSpacing.rowHeight] nằm ngang, ngăn bởi hairline `separator`, chữ
/// `accent`. Không màu đỏ (UX-DR2). Mọi màu resolve tại chỗ.
class PakAlertDialog extends StatelessWidget {
  const PakAlertDialog({
    super.key,
    required this.title,
    required this.actions,
    this.body,
  }) : assert(actions.length > 0 && actions.length <= 2);

  final String title;
  final String? body;

  /// Một hoặc hai nút, thứ tự trái → phải.
  final List<PakAlertAction> actions;

  @override
  Widget build(BuildContext context) {
    final hairline = 1 / MediaQuery.devicePixelRatioOf(context);
    final inkPrimary = CupertinoDynamicColor.resolve(
      PakColors.inkPrimary,
      context,
    );
    final separator = CupertinoDynamicColor.resolve(
      PakColors.separator,
      context,
    );
    final body = this.body;
    return Center(
      child: Semantics(
        scopesRoute: true,
        namesRoute: true,
        explicitChildNodes: true,
        label: title,
        child: DefaultTextStyle(
          style: PakTextStyles.body.copyWith(color: inkPrimary),
          child: Container(
            width: pakAlertWidth,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: CupertinoDynamicColor.resolve(
                PakColors.surfaceRaised,
                context,
              ),
              borderRadius: BorderRadius.circular(PakRadius.alert),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    PakSpacing.s4,
                    pakAlertTopInset,
                    PakSpacing.s4,
                    pakAlertBottomInset,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        title,
                        textAlign: TextAlign.center,
                        style: PakTextStyles.bodyEmphasis.copyWith(
                          color: inkPrimary,
                        ),
                      ),
                      if (body != null) ...[
                        const SizedBox(height: pakAlertTitleToBody),
                        Text(
                          body,
                          textAlign: TextAlign.center,
                          style: PakTextStyles.footnote.copyWith(
                            color: inkPrimary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                ColoredBox(
                  color: separator,
                  child: SizedBox(height: hairline),
                ),
                SizedBox(
                  height: PakSpacing.rowHeight,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < actions.length; i++) ...[
                        if (i > 0)
                          ColoredBox(
                            color: separator,
                            child: SizedBox(width: hairline),
                          ),
                        Expanded(
                          child: PakTextButton(
                            label: actions[i].label,
                            emphasis: actions[i].emphasis,
                            onPressed: actions[i].onPressed,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
