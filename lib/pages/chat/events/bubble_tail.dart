import 'package:flutter/material.dart';

/// WhatsApp-achtige "staart" onder een berichtbubbel.
///
/// WhatsApp tekent een klein hoekje onder de bubbel, zodat het bericht
/// als een spraakballon leest. Plusly had alleen afgeronde hoeken, wat
/// eerder Telegram-achtig oogde.
///
/// De staart zit **achter** de bubbel: de bubbel zelf tekent zijn
/// hoekradius over de bovenkant van de staart. Zo ontstaat de bekende
/// WhatsApp-vorm zonder dat de bubbel een gat krijgt.
///
/// Geometrie (eigen bericht, staart rechts):
/// - het puntje wijst naar rechts-onder
/// - de bovenzijde loopt in de bubbel weg (die tekent erover)
/// - de onderzijde is een kromme lijn, net als WhatsApp
class BubbleTail extends StatelessWidget {
  /// Kleur van de bubbel; de staart moet exact dezelfde zijn.
  final Color color;

  /// true = eigen bericht (staart rechts), false = van iemand anders (staart links).
  final bool ownMessage;

  /// false = de bubbel heeft geen staart (bijv. media zonder bubbel).
  final bool visible;

  /// true = WhatsApp-stijl puntig staartje aan de BOVENhoek van het eerste
  /// bericht in een blok; false = klassieke onderhoek.
  final bool top;

  const BubbleTail({
    super.key,
    required this.color,
    required this.ownMessage,
    this.visible = true,
    this.top = false,
  });

  @override
  Widget build(BuildContext context) {
    if (!visible) return const SizedBox.shrink();
    return SizedBox(
      width: top ? 10 : 10,
      height: top ? 13 : 12,
      child: CustomPaint(
        painter: _BubbleTailPainter(
          color: color,
          ownMessage: ownMessage,
          top: top,
        ),
      ),
    );
  }
}

class _BubbleTailPainter extends CustomPainter {
  final Color color;
  final bool ownMessage;
  final bool top;

  _BubbleTailPainter({
    required this.color,
    required this.ownMessage,
    required this.top,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final path = Path();

    if (top) {
      // WhatsApp-staart aan de bovenhoek: loopt horizontaal uit de bovenrand
      // naar een subtiel afgerond puntje en buigt vloeiend terug de bubbel in.
      if (ownMessage) {
        path.moveTo(0, 0);
        path.lineTo(size.width - 1.5, 0);
        path.quadraticBezierTo(size.width, 0, size.width - 1, 2.2);
        path.quadraticBezierTo(
          size.width * 0.45,
          size.height * 0.55,
          0,
          size.height,
        );
      } else {
        path.moveTo(size.width, 0);
        path.lineTo(1.5, 0);
        path.quadraticBezierTo(0, 0, 1, 2.2);
        path.quadraticBezierTo(
          size.width * 0.55,
          size.height * 0.55,
          size.width,
          size.height,
        );
      }
      path.close();
      canvas.drawPath(path, paint);
      return;
    }

    // Onderhoek-variant (behouden voor bestaande golden-test).
    if (ownMessage) {
      path.moveTo(0, 0);
      path.lineTo(size.width, 0);
      path.lineTo(size.width, size.height * 0.55);
      path.quadraticBezierTo(
        size.width,
        size.height,
        size.width * 0.35,
        size.height,
      );
    } else {
      path.moveTo(size.width, 0);
      path.lineTo(0, 0);
      path.lineTo(0, size.height * 0.55);
      path.quadraticBezierTo(
        0,
        size.height,
        size.width * 0.65,
        size.height,
      );
    }
    path.close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_BubbleTailPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.ownMessage != ownMessage ||
      oldDelegate.top != top;
}
