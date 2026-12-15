import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'theme/pak_colors.dart';
import 'theme/pak_radius.dart';
import 'theme/pak_spacing.dart';
import 'theme/pak_text_styles.dart';

/// Thời gian toast hiện rõ trước khi mờ dần (UX-DR9: ~1,5 giây).
const Duration toastHold = Duration(milliseconds: 1500);

/// Thời gian mờ dần của toast.
const Duration toastFade = Duration(milliseconds: 250);

/// Đệm dọc của toast.
const double toastPaddingVertical = PakSpacing.s2;

/// Đệm ngang của toast.
const double toastPaddingHorizontal = PakSpacing.s4;

/// Bộ điều khiển toast của cây phiên (S28). Mỗi epoch phiên một instance
/// (`SessionGate` dựng cùng `ModalPresenter`); chỉ [ToastHost] của cây đó
/// hiện toast. Host đã bị gỡ (khóa) thì [show] không làm gì.
class ToastController {
  void Function(String message)? _host;

  /// Hiện toast [message]; toast đang hiện bị thay, hẹn giờ tính lại.
  void show(String message) => _host?.call(message);
}

/// [ToastController] của phiên. Chỉ có trong `ProviderScope` của phiên do
/// `SessionGate` dựng; ngoài scope đó thì ném lỗi.
final toastProvider = Provider<ToastController>(
  (ref) => throw UnimplementedError('toastProvider ngoài phiên'),
);

/// Toast host (UX-DR9, AD-23): bọc navigator gốc của `HomeShell`, nên toast
/// nằm trên mọi route kể cả sheet; khóa thay cả cây nên toast bị gỡ theo.
///
/// Toast: viên thuốc [PakRadius.full] nền `toast-bg`, chữ subhead-emphasis
/// `toast-ink`, đệm 8×16, một dòng, căn giữa ngang; đáy cách mép trên tab
/// bar (cao [tabBarHeight] trên vùng an toàn dưới) [PakSpacing.margin], hoặc
/// cách mép trên bàn phím nếu bàn phím cao hơn.
/// Hiện [toastHold] rồi mờ dần trong [toastFade]. Bọc `IgnorePointer` (không
/// bấm được, thao tác rơi xuống bên dưới) và `Semantics(liveRegion: true)`.
class ToastHost extends ConsumerStatefulWidget {
  const ToastHost({super.key, required this.tabBarHeight, required this.child});

  /// Chiều cao tab bar, không tính vùng an toàn dưới.
  final double tabBarHeight;

  /// Navigator gốc của cây phiên.
  final Widget child;

  @override
  ConsumerState<ToastHost> createState() => _ToastHostState();
}

class _ToastHostState extends ConsumerState<ToastHost>
    with SingleTickerProviderStateMixin {
  late ToastController _controller;
  late final AnimationController _clock;
  late final Animation<double> _opacity;
  String? _message;

  @override
  void initState() {
    super.initState();
    _controller = ref.read(toastProvider).._host = _show;
    ref.listenManual<ToastController>(toastProvider, (_, next) {
      _detach();
      _controller = next.._host = _show;
    });
    _clock = AnimationController(vsync: this, duration: toastHold + toastFade)
      ..addStatusListener(_onStatus);
    _opacity = TweenSequence<double>([
      TweenSequenceItem(
        tween: ConstantTween<double>(1),
        weight: toastHold.inMilliseconds.toDouble(),
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1, end: 0),
        weight: toastFade.inMilliseconds.toDouble(),
      ),
    ]).animate(_clock);
  }

  @override
  void dispose() {
    _detach();
    _clock.dispose();
    super.dispose();
  }

  void _detach() {
    if (_controller._host == _show) {
      _controller._host = null;
    }
  }

  void _show(String message) {
    if (!mounted) {
      return;
    }
    setState(() => _message = message);
    _clock.forward(from: 0);
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && mounted) {
      setState(() => _message = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final message = _message;
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (message != null)
          Positioned(
            left: PakSpacing.margin,
            right: PakSpacing.margin,
            // Bàn phím đang mở thì toast nằm trên bàn phím, không bị che.
            bottom:
                math.max(
                  MediaQuery.viewInsetsOf(context).bottom,
                  MediaQuery.paddingOf(context).bottom + widget.tabBarHeight,
                ) +
                PakSpacing.margin,
            child: IgnorePointer(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: FadeTransition(
                  opacity: _opacity,
                  child: _Toast(message: message),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Toast extends StatelessWidget {
  const _Toast({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      key: const ValueKey('toast'),
      container: true,
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: CupertinoDynamicColor.resolve(PakColors.toastBg, context),
          borderRadius: BorderRadius.circular(PakRadius.full),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            vertical: toastPaddingVertical,
            horizontal: toastPaddingHorizontal,
          ),
          child: DefaultTextStyle(
            style: PakTextStyles.subheadEmphasis.copyWith(
              color: CupertinoDynamicColor.resolve(PakColors.toastInk, context),
            ),
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            child: Text(message),
          ),
        ),
      ),
    );
  }
}
