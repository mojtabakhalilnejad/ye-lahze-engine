import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Draws one sprite id to fill the box it is given.
typedef SpriteBuilder = Widget Function(String sprite);

Widget placeholderSprite(String sprite) =>
    CustomPaint(painter: SpritePainter(sprite));

/// Placeholder drawings for the synthetic demo sprites. An unknown sprite is
/// drawn as a plain box, so a missing picture is visible but never fatal.
class SpritePainter extends CustomPainter {
  const SpritePainter(this.sprite);
  final String sprite;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeJoin = StrokeJoin.round
      ..color = ink;
    Paint fill(Color c) => Paint()..color = c;
    final box = (Offset.zero & size).deflate(2);
    final side = math.min(box.width, box.height);
    final round = Rect.fromCircle(center: box.center, radius: side / 2);

    void shape(Path p, Color c) {
      canvas.drawPath(p, fill(c));
      canvas.drawPath(p, line);
    }

    Path panel(Rect r) =>
        Path()..addRRect(RRect.fromRectAndRadius(r, const Radius.circular(12)));

    switch (sprite) {
      case 'button-off' || 'button-on':
        final on = sprite == 'button-on';
        shape(panel(box), card);
        shape(Path()..addOval(round.deflate(side * .18)), on ? jade : brick);
        if (on) canvas.drawCircle(box.center, side * .08, fill(card));
      case 'arrow-up' || 'arrow-down':
        final up = sprite == 'arrow-up';
        double y(double f) => box.top + box.height * (up ? f : 1 - f);
        double x(double f) => box.left + box.width * f;
        shape(
          Path()
            ..moveTo(x(.5), y(0))
            ..lineTo(x(.85), y(.45))
            ..lineTo(x(.63), y(.45))
            ..lineTo(x(.63), y(1))
            ..lineTo(x(.37), y(1))
            ..lineTo(x(.37), y(.45))
            ..lineTo(x(.15), y(.45))
            ..close(),
          turquoise,
        );
      case 'square':
        shape(panel(box), orange);
      case 'slot':
        shape(panel(box), card);
        canvas.drawOval(round.deflate(side * .15), line);
      case 'disc':
        shape(Path()..addOval(round), turquoise);
      case 'star-off' || 'star-on':
        final p = Path();
        for (var i = 0; i < 10; i++) {
          final a = -math.pi / 2 + i * math.pi / 5;
          final r = side / 2 * (i.isEven ? 1 : .45);
          final o = box.center + Offset(math.cos(a), math.sin(a)) * r;
          i == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
        }
        shape(p..close(), sprite == 'star-on' ? orange : card);
      case 'panel':
        shape(panel(box), jade);
        for (var i = 1; i < 4; i++) {
          final y = box.top + box.height * i / 4;
          canvas.drawLine(
            Offset(box.left + 14, y),
            Offset(box.right - 14, y),
            line,
          );
        }
      default:
        shape(panel(box), card);
        canvas.drawLine(box.topLeft, box.bottomRight, line);
    }
  }

  @override
  bool shouldRepaint(SpritePainter old) => old.sprite != sprite;
}
