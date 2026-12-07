import 'package:flutter/material.dart';

/// WhatsApp-stijl vinkjes: een slank, gebogen vinkje, enkel of dubbel.
///
/// De standaard Material-iconen (Icons.check / Icons.done_all) hebben een
/// andere vorm dan WhatsApp; met een eigen painter is de herkenbare tick
/// exact te tekenen. Het dubbele vinkje bestaat uit twee identieke ticks
/// waarvan de achterste iets naar links staat.
class WhatsAppTicks extends StatelessWidget {
  /// true = dubbel vinkje (gelezen), false = enkel vinkje (verzonden).
  final bool doubleTick;
  final Color color;
  final double height;

  const WhatsAppTicks({
    super.key,
    required this.doubleTick,
    required this.color,
    this.height = 12,
  });

  @override
  Widget build(BuildContext context) {
    final width = doubleTick ? height * 1.65 : height * 0.95;
    return CustomPaint(
      size: Size(width, height),
      painter: _TicksPainter(
        doubleTick: doubleTick,
        color: color,
        strokeWidth: height / 5.5,
      ),
    );
  }
}

class _TicksPainter extends CustomPainter {
  final bool doubleTick;
  final Color color;
  final double strokeWidth;

  _TicksPainter({
    required this.doubleTick,
    required this.color,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Eén vinkje in een breedte van 0.95 * height: korte arm links onder,
    // lange arm rechts omhoog — de schuine WhatsApp-snit.
    void tick(Offset origin, double scale) {
      final h = size.height * scale;
      final w = size.height * 0.95 * scale;
      final path = Path()
        ..moveTo(origin.dx + w * 0.05, origin.dy + h * 0.55)
        ..lineTo(origin.dx + w * 0.38, origin.dy + h * 0.88)
        ..lineTo(origin.dx + w * 0.97, origin.dy + h * 0.05);
      canvas.drawPath(path, paint);
    }

    if (doubleTick) {
      // Achterste vinkje iets kleiner en naar links.
      tick(Offset.zero, 0.82);
      tick(Offset(size.height * 0.62, size.height * 0.18), 0.82);
    } else {
      tick(Offset.zero, 1);
    }
  }

  @override
  bool shouldRepaint(_TicksPainter oldDelegate) =>
      oldDelegate.doubleTick != doubleTick ||
      oldDelegate.color != color ||
      oldDelegate.strokeWidth != strokeWidth;
}

/// WhatsApp-stijl verstuur-pijl: een gevouwen vliegtuigje in één vlak.
class WhatsAppSendIcon extends StatelessWidget {
  final Color color;
  final double size;

  const WhatsAppSendIcon({
    super.key,
    required this.color,
    this.size = 22,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _SendPainter(color: color),
    );
  }
}

class _SendPainter extends CustomPainter {
  final Color color;

  _SendPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final path = Path()
      ..moveTo(w * 0.05, h * 0.92) // linksonder
      ..lineTo(w * 0.95, h * 0.5) // punt rechts
      ..lineTo(w * 0.05, h * 0.08) // linksboven
      ..lineTo(w * 0.05, h * 0.36) // inkeping links
      ..lineTo(w * 0.68, h * 0.5) // middenrif
      ..lineTo(w * 0.05, h * 0.64) // inkeping links
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(_SendPainter oldDelegate) => oldDelegate.color != color;
}
