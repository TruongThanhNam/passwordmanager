import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/gestures.dart' show PointerPanZoomEndEvent;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/app_localizations.dart';
import 'pak_alert_dialog.dart';
import 'popup_menu.dart';
import 'theme/pak_colors.dart';
import 'theme/pak_radius.dart';
import 'theme/pak_spacing.dart';

/// Chính sách Back (Android) và vuốt xuống của một modal (AD-23).
enum ModalDismissPolicy {
  /// Back/vuốt đóng ngay.
  dismissible,

  /// Back/vuốt không đóng mà hiện S12 "Bỏ thay đổi?"; "Bỏ thay đổi" mới
  /// đóng (form card có thay đổi).
  confirmIfDirty,

  /// Back/vuốt bị chặn trong lúc đang ghi hoặc chạy KDF.
  blockWhileBusy,

  /// Back/vuốt luôn bị chặn; chỉ nút trong modal đóng được.
  blocked,
}

/// `shortestSide` từ đó trở lên là máy tính bảng: sheet hiện dạng form sheet
/// căn giữa (EXPERIENCE.md › Responsive).
const double modalTabletShortestSide = 600;

/// Kéo xuống tối thiểu (logical px) để coi là vuốt đóng, ở những chỗ
/// `ModalPresenter` tự bắt cử chỉ (form sheet tablet, page-sheet đang chặn
/// kéo-đóng, panel đáy).
const double modalSwipeDismissDistance = 80;

/// Vận tốc nhả tay tối thiểu (px/s) để một cú hất xuống ngắn hơn
/// [modalSwipeDismissDistance] vẫn đóng panel đáy, và để một cú hất lên hủy
/// lần kéo đã đủ dài.
const double modalFlickDismissVelocity = 700;

/// Chiều cao tối đa của form sheet trên tablet.
const double modalFormSheetMaxHeight = 720;

/// Thời gian mờ dần của alert-dialog và scrim.
const Duration modalAlertTransition = Duration(milliseconds: 150);

/// Thời gian mờ dần của popup-menu.
const Duration modalPopupMenuTransition = Duration(milliseconds: 150);

/// Bộ trình bày modal duy nhất của cây sau đăng nhập (AD-23): mọi
/// sheet/panel/dialog/popup-menu mở trên navigator gốc của `HomeShell`, tối đa
/// [maxSheetDepth] tầng sheet (panel, alert và popup-menu không tính). Mỗi epoch
/// phiên một instance; khóa = thay cả cây nên mọi modal đang mở bị gỡ theo.
class ModalPresenter {
  ModalPresenter(this.navigatorKey);

  /// Navigator gốc của cây sau đăng nhập.
  final GlobalKey<NavigatorState> navigatorKey;

  /// Số tầng sheet tối đa (EXPERIENCE.md › Ngăn xếp modal).
  static const int maxSheetDepth = 2;

  int _sheetDepth = 0;

  /// Số sheet đang mở.
  int get sheetDepth => _sheetDepth;

  /// Mở một sheet: page-sheet (`CupertinoSheetRoute`) trên điện thoại, form
  /// sheet căn giữa rộng tối đa [PakSpacing.contentMaxTablet] khi
  /// `shortestSide` ≥ [modalTabletShortestSide].
  ///
  /// [builder] nhận [ModalSheetHandle] để đổi chính sách theo trạng thái
  /// (sạch/bẩn/đang ghi) và để đóng sheet. Tầng sheet thứ
  /// `maxSheetDepth + 1` bị từ chối: assert ở debug, trả `null` ở release.
  Future<T?> showSheet<T>({
    required Widget Function(BuildContext context, ModalSheetHandle<T> handle)
    builder,
    ModalDismissPolicy policy = ModalDismissPolicy.dismissible,
  }) {
    if (_sheetDepth >= maxSheetDepth) {
      assert(false, 'ModalPresenter: tối đa $maxSheetDepth tầng sheet');
      return Future<T?>.value();
    }
    final navigator = navigatorKey.currentState;
    if (navigator == null) {
      return Future<T?>.value();
    }
    final tablet =
        MediaQuery.sizeOf(navigator.context).shortestSide >=
        modalTabletShortestSide;
    final handle = ModalSheetHandle<T>._(this, policy);
    Widget frame(BuildContext context) => _SheetFrame<T>(
      handle: handle,
      alwaysDetectSwipe: tablet,
      child: Builder(builder: (context) => builder(context, handle)),
    );
    final ModalRoute<T> route = tablet
        ? _FormSheetRoute<T>(
            builder: frame,
            barrierColor: CupertinoDynamicColor.resolve(
              PakColors.scrim,
              navigator.context,
            ),
          )
        : _PageSheetRoute<T>(handle: handle, builder: frame);
    handle._route = route;
    _sheetDepth++;
    return navigator.push<T>(route).whenComplete(() => _sheetDepth--);
  }

  /// Mở alert-dialog căn giữa trên scrim; chạm ra ngoài không đóng. Không
  /// tính tầng sheet. [policy] chỉ có hai nghĩa: [ModalDismissPolicy.dismissible]
  /// = Back đóng dialog với kết quả `null`; mọi giá trị khác = Back bị chặn.
  Future<T?> showAlert<T>({
    required WidgetBuilder builder,
    ModalDismissPolicy policy = ModalDismissPolicy.dismissible,
  }) {
    final navigator = navigatorKey.currentState;
    if (navigator == null) {
      return Future<T?>.value();
    }
    return navigator.push<T>(
      RawDialogRoute<T>(
        barrierDismissible: false,
        barrierColor: CupertinoDynamicColor.resolve(
          PakColors.scrim,
          navigator.context,
        ),
        transitionDuration: modalAlertTransition,
        transitionBuilder: (context, animation, secondary, child) =>
            FadeTransition(opacity: animation, child: child),
        pageBuilder: (context, animation, secondary) => PopScope(
          canPop: policy == ModalDismissPolicy.dismissible,
          child: builder(context),
        ),
      ),
    );
  }

  /// Mở panel đáy trên scrim (UX-DR18): nền `surface-sheet`, bo hai góc trên
  /// [PakRadius.lg], không grabber, cao theo nội dung, rộng tối đa
  /// [PakSpacing.contentMaxTablet] căn giữa (điện thoại lẫn tablet). Không
  /// tính tầng sheet.
  ///
  /// Chạm scrim, Back và kéo (hoặc hất) xuống ngoài vùng cuộn của nội dung
  /// đều đóng panel với `null`; kéo xuống rồi hất ngược lên là đổi ý, panel ở
  /// lại; kéo trong vùng cuộn (bánh xe) thì không bao giờ đóng.
  /// [builder] nhận hàm đóng panel với một kết quả; gọi lại khi panel đang
  /// đóng thì không làm gì.
  Future<T?> showPanel<T>({
    required Widget Function(
      BuildContext context,
      void Function([T? result]) close,
    )
    builder,
  }) {
    final navigator = navigatorKey.currentState;
    if (navigator == null) {
      return Future<T?>.value();
    }
    late final CupertinoModalPopupRoute<T> route;
    void close([T? result]) {
      // Panel đang đóng không còn là route hiện hành: pop nữa sẽ đóng nhầm
      // tầng bên dưới.
      if (route.isCurrent) {
        navigator.pop<T>(result);
      }
    }

    route = CupertinoModalPopupRoute<T>(
      barrierColor: CupertinoDynamicColor.resolve(
        PakColors.scrim,
        navigator.context,
      ),
      barrierLabel: CupertinoLocalizations.of(navigator.context)
          .modalBarrierDismissLabel,
      semanticsDismissible: true,
      builder: (context) => _PanelFrame(
        onDismiss: close,
        child: Builder(builder: (context) => builder(context, close)),
      ),
    );
    return navigator.push<T>(route);
  }

  /// Mở popup-menu [items] ngay dưới nút có context [anchor], căn mép phải
  /// theo nút (UX-DR15). Trả giá trị của mục đã chọn; bấm ra ngoài hoặc Back
  /// đóng menu với `null`, cú bấm đó không tới nội dung bên dưới. Không scrim,
  /// không tính tầng sheet. [semanticsLabel] là tên menu cho trình đọc màn
  /// hình.
  Future<T?> showPopupMenu<T>({
    required BuildContext anchor,
    required List<PakPopupMenuItem<T>> items,
    required String semanticsLabel,
  }) {
    final navigator = navigatorKey.currentState;
    if (navigator == null) {
      return Future<T?>.value();
    }
    Rect? anchorRect() {
      if (!anchor.mounted || !navigator.mounted) {
        return null;
      }
      final box = anchor.findRenderObject();
      final host = navigator.context.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize || host == null) {
        return null;
      }
      return MatrixUtils.transformRect(
        box.getTransformTo(host),
        Offset.zero & box.size,
      );
    }

    final initialRect = anchorRect();
    if (initialRect == null) {
      return Future<T?>.value();
    }
    return navigator.push<T>(
      _PopupMenuRoute<T>(
        barrierLabel: CupertinoLocalizations.of(navigator.context)
            .modalBarrierDismissLabel,
        builder: (context) => PopupMenuAnchor(
          initialRect: initialRect,
          anchorRect: anchorRect,
          child: PakPopupMenu<T>(
            items: items,
            semanticsLabel: semanticsLabel,
            onSelected: (value) => Navigator.of(context).pop(value),
          ),
        ),
      ),
    );
  }

  /// S12 "Bỏ thay đổi?" (chỉ tiêu đề): "Tiếp tục sửa" trái đậm, "Bỏ thay
  /// đổi" phải. `true` = bỏ thay đổi; "Tiếp tục sửa" hoặc Back = `false`.
  Future<bool> confirmDiscard() async {
    final result = await showAlert<bool>(
      builder: (context) {
        final l10n = AppLocalizations.of(context);
        return PakAlertDialog(
          title: l10n.discardTitle,
          actions: [
            PakAlertAction(
              label: l10n.discardKeepEditing,
              emphasis: true,
              onPressed: () => Navigator.of(context).pop(false),
            ),
            PakAlertAction(
              label: l10n.discardDiscard,
              onPressed: () => Navigator.of(context).pop(true),
            ),
          ],
        );
      },
    );
    return result ?? false;
  }
}

/// [ModalPresenter] của phiên. Chỉ có trong `ProviderScope` của phiên do
/// `SessionGate` dựng (override theo navigator gốc của `HomeShell`).
final modalPresenterProvider = Provider<ModalPresenter>(
  (ref) => throw UnimplementedError('modalPresenterProvider ngoài phiên'),
);

/// Điều khiển một sheet đang mở: nội dung đặt [policy] theo trạng thái của
/// nó và gọi [close]/[requestDismiss].
final class ModalSheetHandle<T> extends ChangeNotifier {
  ModalSheetHandle._(this._presenter, this._policy);

  final ModalPresenter _presenter;
  ModalDismissPolicy _policy;
  ModalRoute<T>? _route;

  /// Đang hiện S12 của lần hỏi trước: không hỏi chồng.
  bool _asking = false;

  /// Chính sách Back/vuốt hiện hành.
  ModalDismissPolicy get policy => _policy;

  set policy(ModalDismissPolicy value) {
    if (value == _policy) {
      return;
    }
    _policy = value;
    notifyListeners();
  }

  /// Đóng sheet với [result], bất kể [policy] (nút trong sheet).
  void close([T? result]) {
    final route = _route;
    if (route == null || !route.isActive) {
      return;
    }
    final navigator = route.navigator!;
    if (route.isCurrent) {
      navigator.pop<T>(result);
    } else {
      navigator.removeRoute(route, result);
    }
  }

  /// Người dùng muốn đóng (Hủy, vuốt xuống, Android Back): áp [policy].
  /// [ModalDismissPolicy.confirmIfDirty] hỏi S12, "Bỏ thay đổi" thì đóng.
  Future<void> requestDismiss() async {
    switch (_policy) {
      case ModalDismissPolicy.dismissible:
        close();
      case ModalDismissPolicy.confirmIfDirty:
        if (_asking) {
          return;
        }
        _asking = true;
        try {
          if (await _presenter.confirmDiscard()) {
            close();
          }
        } finally {
          _asking = false;
        }
      case ModalDismissPolicy.blockWhileBusy || ModalDismissPolicy.blocked:
        break;
    }
  }
}

/// Page-sheet điện thoại: `CupertinoSheetRoute` chỉ cho kéo-đóng khi chính
/// sách là [ModalDismissPolicy.dismissible]. Kéo-đóng của route gọi thẳng
/// `Navigator.pop` (không qua `PopScope`), nên khi form bẩn hay đang ghi thì
/// tắt nó và [_SheetFrame] tự bắt cử chỉ vuốt.
class _PageSheetRoute<T> extends CupertinoSheetRoute<T> {
  _PageSheetRoute({required this.handle, required WidgetBuilder builder})
    : super(scrollableBuilder: (context, _) => builder(context)) {
    handle.addListener(_policyChanged);
  }

  final ModalSheetHandle<T> handle;

  @override
  bool get enableDrag => handle.policy == ModalDismissPolicy.dismissible;

  /// `buildTransitions` chụp giá trị [enableDrag] lúc dựng: dựng lại scope
  /// của route để bộ bắt kéo nhận chính sách mới.
  void _policyChanged() => changedInternalState();

  @override
  void dispose() {
    handle.removeListener(_policyChanged);
    super.dispose();
  }
}

/// Form sheet tablet: hộp căn giữa trên scrim, rộng tối đa
/// [PakSpacing.contentMaxTablet], cao tối đa [modalFormSheetMaxHeight], bo
/// [PakRadius.md]. Chạm scrim không đóng. Bàn phím mở thì hộp nằm trọn trên
/// bàn phím, nội dung không còn thấy `viewInsets` (không đệm lần hai).
class _FormSheetRoute<T> extends PopupRoute<T> {
  _FormSheetRoute({required this.builder, required this.barrierColor});

  final WidgetBuilder builder;

  @override
  final Color barrierColor;

  @override
  bool get barrierDismissible => false;

  @override
  String? get barrierLabel => null;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 300);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return Padding(
      padding: MediaQuery.viewInsetsOf(context),
      child: MediaQuery.removeViewInsets(
        context: context,
        removeBottom: true,
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(PakSpacing.s6),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: PakSpacing.contentMaxTablet,
                  maxHeight: modalFormSheetMaxHeight,
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(PakRadius.md),
                  child: SizedBox.expand(child: Builder(builder: builder)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
    );
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.08),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      ),
    );
  }
}

/// Route của popup-menu: rào trong suốt nhận cú bấm ra ngoài để đóng.
class _PopupMenuRoute<T> extends PopupRoute<T> {
  _PopupMenuRoute({required this.builder, required this.barrierLabel});

  final WidgetBuilder builder;

  @override
  final String barrierLabel;

  @override
  Color? get barrierColor => null;

  @override
  bool get barrierDismissible => true;

  @override
  Duration get transitionDuration => modalPopupMenuTransition;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => builder(context);

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => FadeTransition(opacity: animation, child: child);
}

/// Khung chung của mọi sheet: Android Back qua `PopScope` theo chính sách
/// hiện hành, và vuốt xuống ở những chỗ kéo-đóng của route không chạy (form
/// sheet tablet, chính sách khác [ModalDismissPolicy.dismissible], vùng cuộn
/// của page-sheet). Chỉ tính cử chỉ kéo dọc thật, không tính cử chỉ chọn chữ:
///
/// - Ngoài vùng cuộn: bộ nhận kéo dọc tham gia gesture arena, nên cử chỉ
///   chọn chữ (bấm giữ rồi kéo) thắng arena thì lần kéo bị hủy.
/// - Trong vùng cuộn: chỉ cộng các thông báo cuộn của vùng cuộn ngoài cùng
///   (`depth` 0) có `dragDetails` khi đang ở đầu; ô chữ nhiều dòng (vùng
///   cuộn lồng bên trong) bị bỏ qua. Nhả tay mà tổng ≥
///   [modalSwipeDismissDistance] thì là vuốt đóng.
class _SheetFrame<T> extends StatefulWidget {
  const _SheetFrame({
    required this.handle,
    required this.alwaysDetectSwipe,
    required this.child,
  });

  final ModalSheetHandle<T> handle;
  final bool alwaysDetectSwipe;
  final Widget child;

  @override
  State<_SheetFrame<T>> createState() => _SheetFrameState<T>();
}

class _SheetFrameState<T> extends State<_SheetFrame<T>> {
  /// Quãng kéo xuống của lần kéo dọc ngoài vùng cuộn.
  double _drag = 0;

  /// Quãng kéo xuống của ngón tay trong vùng cuộn khi đang ở đầu.
  double _pull = 0;

  void _dismiss() => unawaited(widget.handle.requestDismiss());

  void _dragStart(DragStartDetails details) => _drag = 0;

  void _dragUpdate(DragUpdateDetails details) => _drag += details.delta.dy;

  void _dragEnd(DragEndDetails details) {
    final distance = _drag;
    _drag = 0;
    if (distance >= modalSwipeDismissDistance) {
      _dismiss();
    }
  }

  bool _onScroll(ScrollNotification notification) {
    final metrics = notification.metrics;
    if (notification.depth != 0 || metrics.axis != Axis.vertical) {
      return false;
    }
    if (notification is ScrollStartNotification) {
      _pull = 0;
    }
    final details = switch (notification) {
      ScrollUpdateNotification(:final dragDetails) => dragDetails,
      OverscrollNotification(:final dragDetails) => dragDetails,
      _ => null,
    };
    if (details != null) {
      _pull = metrics.pixels <= metrics.minScrollExtent
          ? _pull + details.delta.dy
          : 0;
    }
    return false;
  }

  void _up(PointerUpEvent event) => _endPull();

  /// Kéo bằng trackpad (iPad) kết thúc bằng `PointerPanZoomEndEvent` chứ
  /// không phải `PointerUpEvent`: không xử lý thì [_pull] còn nguyên và lần
  /// chạm kế tiếp bị coi là vuốt đóng.
  void _panZoomEnd(PointerPanZoomEndEvent event) => _endPull();

  void _endPull() {
    final pull = _pull;
    _pull = 0;
    if (pull >= modalSwipeDismissDistance) {
      _dismiss();
    }
  }

  void _cancel(PointerCancelEvent event) => _pull = 0;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.handle,
      builder: (context, child) {
        // Page-sheet đóng được: kéo ngoài vùng cuộn do route tự xử lý.
        final detect =
            widget.alwaysDetectSwipe ||
            widget.handle.policy != ModalDismissPolicy.dismissible;
        return PopScope(
          canPop: widget.handle.policy == ModalDismissPolicy.dismissible,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) {
              unawaited(widget.handle.requestDismiss());
            }
          },
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onVerticalDragStart: detect ? _dragStart : null,
            onVerticalDragUpdate: detect ? _dragUpdate : null,
            onVerticalDragEnd: detect ? _dragEnd : null,
            child: child,
          ),
        );
      },
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerUp: _up,
        onPointerPanZoomEnd: _panZoomEnd,
        onPointerCancel: _cancel,
        child: NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: widget.child,
        ),
      ),
    );
  }
}

/// Khung panel đáy: nền, bo góc, bề rộng và cử chỉ kéo xuống. Bộ nhận kéo
/// dọc tham gia gesture arena, nên vùng cuộn bên trong (bánh xe) luôn thắng;
/// không nghe thông báo cuộn như [_SheetFrame], vì kéo quá đầu bánh xe không
/// phải là vuốt đóng.
class _PanelFrame extends StatefulWidget {
  const _PanelFrame({required this.onDismiss, required this.child});

  final VoidCallback onDismiss;
  final Widget child;

  @override
  State<_PanelFrame> createState() => _PanelFrameState();
}

class _PanelFrameState extends State<_PanelFrame> {
  /// Quãng kéo xuống của lần kéo đang diễn ra.
  double _drag = 0;

  void _dragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (velocity <= -modalFlickDismissVelocity) {
      return;
    }
    final flicked = _drag > 0 && velocity >= modalFlickDismissVelocity;
    if (flicked || _drag >= modalSwipeDismissDistance) {
      widget.onDismiss();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: PakSpacing.contentMaxTablet),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onVerticalDragStart: (_) => _drag = 0,
        onVerticalDragUpdate: (details) => _drag += details.delta.dy,
        onVerticalDragEnd: _dragEnd,
        child: Container(
          width: double.infinity,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: CupertinoDynamicColor.resolve(
              PakColors.surfaceSheet,
              context,
            ),
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(PakRadius.lg),
            ),
          ),
          child: widget.child,
        ),
      ),
    );
  }
}
