import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';

import 'theme/pak_colors.dart';
import 'theme/pak_radius.dart';
import 'theme/pak_spacing.dart';
import 'theme/pak_text_styles.dart';

/// Bề rộng popup-menu, tính cả viền (UX-DR15).
const double popupMenuWidth = 220;

/// Độ dày viền popup-menu.
const double popupMenuBorder = 1;

/// Khoảng tối thiểu từ popup-menu tới mép trên và mép dưới của vùng an toàn
/// (mép trái/phải không có khoảng này).
const double popupMenuScreenInset = PakSpacing.s2;

/// Một mục của [PakPopupMenu]; chọn thì menu trả [value].
final class PakPopupMenuItem<T> {
  const PakPopupMenuItem({required this.value, required this.label});

  final T value;
  final String label;
}

/// popup-menu dáng iOS UIMenu phẳng (UX-DR5, UX-DR15): rộng
/// [popupMenuWidth], nền `surface-raised`, viền [popupMenuBorder] `border`,
/// bo [PakRadius.md], không bóng. Hàng cao [PakSpacing.rowHeight], chỉ chữ
/// body `ink-primary` (mọi mục cùng màu, không màu đỏ), hairline `separator`
/// giữa hàng. Mỗi hàng là một node trợ năng riêng (nút).
///
/// Mở qua `ModalPresenter.showPopupMenu`, không dùng trực tiếp.
class PakPopupMenu<T> extends StatelessWidget {
  const PakPopupMenu({
    super.key,
    required this.items,
    required this.semanticsLabel,
    required this.onSelected,
  });

  /// Các mục, từ trên xuống.
  final List<PakPopupMenuItem<T>> items;

  /// Tên menu cho trình đọc màn hình.
  final String semanticsLabel;

  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final ink = CupertinoDynamicColor.resolve(PakColors.inkPrimary, context);
    final style = PakTextStyles.body.copyWith(color: ink);
    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: semanticsLabel,
      child: DefaultTextStyle(
        style: style,
        child: Container(
          width: popupMenuWidth,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: CupertinoDynamicColor.resolve(
              PakColors.surfaceRaised,
              context,
            ),
            border: Border.all(
              color: CupertinoDynamicColor.resolve(PakColors.border, context),
              width: popupMenuBorder,
            ),
            borderRadius: BorderRadius.circular(PakRadius.md),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0)
                  ColoredBox(
                    color: CupertinoDynamicColor.resolve(
                      PakColors.separator,
                      context,
                    ),
                    child: SizedBox(
                      height: 1 / MediaQuery.devicePixelRatioOf(context),
                    ),
                  ),
                _MenuRow(
                  label: items[i].label,
                  style: style,
                  onPressed: () => onSelected(items[i].value),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({
    required this.label,
    required this.style,
    required this.onPressed,
  });

  final String label;
  final TextStyle style;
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
        padding: const EdgeInsets.symmetric(horizontal: PakSpacing.cellInset),
        minimumSize: const Size.fromHeight(PakSpacing.rowHeight),
        alignment: Alignment.centerLeft,
        borderRadius: BorderRadius.zero,
        onPressed: onPressed,
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: style,
        ),
      ),
    );
  }
}

/// Đặt [child] sát nút đã mở menu: ngay dưới nút, mép phải trùng mép phải
/// nút; không đủ chỗ phía dưới thì ngay trên nút.
///
/// [anchorRect] trả vị trí hiện tại của nút (theo hệ tọa độ của navigator
/// chứa menu), `null` khi nút không còn trên cây (giữ vị trí cuối). Vị trí
/// được đọc lại sau mỗi khung hình, vì nút có thể dịch khi menu đang mở: bàn
/// phím đóng làm danh sách giãn ra, hay màn hình xoay.
class PopupMenuAnchor extends StatefulWidget {
  const PopupMenuAnchor({
    super.key,
    required this.initialRect,
    required this.anchorRect,
    required this.child,
  });

  final Rect initialRect;
  final ValueGetter<Rect?> anchorRect;
  final Widget child;

  @override
  State<PopupMenuAnchor> createState() => _PopupMenuAnchorState();
}

class _PopupMenuAnchorState extends State<PopupMenuAnchor> {
  late Rect _rect = widget.initialRect;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(_follow);
  }

  /// Chỉ chạy sau khung hình có sẵn, không tự xin khung hình mới; nút đứng
  /// yên thì không dựng lại.
  void _follow(Duration _) {
    if (!mounted) {
      return;
    }
    final rect = widget.anchorRect();
    if (rect != null && rect != _rect) {
      setState(() => _rect = rect);
    }
    WidgetsBinding.instance.addPostFrameCallback(_follow);
  }

  @override
  Widget build(BuildContext context) {
    return CustomSingleChildLayout(
      // `viewPadding`, không tính bàn phím: bàn phím đang đóng lại khi menu
      // mở, tính vào thì menu nhảy từ trên nút xuống dưới nút.
      delegate: _AnchorLayout(_rect, MediaQuery.viewPaddingOf(context)),
      child: widget.child,
    );
  }
}

class _AnchorLayout extends SingleChildLayoutDelegate {
  const _AnchorLayout(this.anchor, this.padding);

  final Rect anchor;
  final EdgeInsets padding;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final top = padding.top + popupMenuScreenInset;
    final bottom = size.height - padding.bottom - popupMenuScreenInset;
    final y = anchor.bottom + childSize.height <= bottom
        ? anchor.bottom
        : anchor.top - childSize.height;
    // Kẹp trong màn hình; màn quá thấp cho cả menu thì ưu tiên mép trên/trái.
    return Offset(
      math.max(0, math.min(anchor.right, size.width) - childSize.width),
      math.max(top, math.min(y, bottom - childSize.height)),
    );
  }

  @override
  bool shouldRelayout(_AnchorLayout oldDelegate) =>
      oldDelegate.anchor != anchor || oldDelegate.padding != padding;
}
