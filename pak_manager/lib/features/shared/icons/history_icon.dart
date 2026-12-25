import 'dart:math' as math show cos, pi, sin;

import 'package:cupertino_ui/cupertino_ui.dart';

import '../theme/pak_colors.dart';

/// Cỡ icon trên nav-bar (UX-DR6).
const double pakNavIconSize = 24;

/// Icon lịch sử của S14 (UX-DR6): đồng hồ có mũi tên vòng ngược chiều kim,
/// phần dưới bên trái của vòng là nét chấm. Màu `ink-primary`, cỡ
/// [pakNavIconSize]. Chỉ là hình, không nhận bấm và không có nhãn trợ năng.
class HistoryIcon extends StatelessWidget {
  const HistoryIcon({super.key});

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: pakNavIconSize,
      child: CustomPaint(
        painter: HistoryIconPainter(
          CupertinoDynamicColor.resolve(PakColors.inkPrimary, context),
        ),
      ),
    );
  }
}

/// Painter của [HistoryIcon]; vẽ trên lưới 24×24 rồi co giãn theo `size`.
class HistoryIconPainter extends CustomPainter {
  const HistoryIconPainter(this.color);

  final Color color;

  static const _center = Offset(12.5, 12);
  static const double _radius = 8.5;

  /// Góc của đầu mũi tên (độ, theo chiều kim đồng hồ từ hướng 3 giờ).
  static const double _arrow = 212;

  /// Các chấm từ 6 giờ tới 9 giờ.
  static const _dots = <double>[110, 130, 150, 170];

  static Offset _at(double degrees) {
    final a = degrees * math.pi / 180;
    return _center + Offset(math.cos(a), math.sin(a)) * _radius;
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.shortestSide / pakNavIconSize);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.9
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final dot = Paint()..color = color;
    final tip = _at(_arrow);
    canvas
      // Nét liền: từ mũi tên qua 12 giờ, 3 giờ tới 6 giờ.
      ..drawArc(
        Rect.fromCircle(center: _center, radius: _radius),
        _arrow * math.pi / 180,
        (360 + 90 - _arrow) * math.pi / 180,
        false,
        stroke,
      )
      ..drawPath(
        Path()
          ..moveTo(tip.dx, tip.dy - 4)
          ..lineTo(tip.dx, tip.dy)
          ..lineTo(tip.dx + 4, tip.dy)
          // Kim đồng hồ.
          ..moveTo(_center.dx, _center.dy - 4.5)
          ..lineTo(_center.dx, _center.dy)
          ..lineTo(_center.dx + 3.5, _center.dy),
        stroke,
      );
    for (final degrees in _dots) {
      canvas.drawCircle(_at(degrees), 0.95, dot);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(HistoryIconPainter oldDelegate) =>
      oldDelegate.color != color;
}
