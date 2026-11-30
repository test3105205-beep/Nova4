part of 'main.dart';

// ---------------------------------------------------------------- Figur (Orb mit Gesicht)

class NovaOrb extends StatefulWidget {
  final NovaState state;
  final double jealousy;
  const NovaOrb({super.key, required this.state, required this.jealousy});

  @override
  State<NovaOrb> createState() => _NovaOrbState();
}

class _NovaOrbState extends State<NovaOrb> with SingleTickerProviderStateMixin {
  late final AnimationController c =
      AnimationController(vsync: this, duration: const Duration(seconds: 4))
        ..repeat();

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: c,
      builder: (_, __) => CustomPaint(
        painter: OrbPainter(c.value, widget.state, widget.jealousy),
      ),
    );
  }
}

class OrbPainter extends CustomPainter {
  final double t; // 0..1, ein Durchlauf = 4 Sekunden
  final NovaState st;
  final double jealousy; // 0..1
  OrbPainter(this.t, this.st, this.jealousy);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width * 0.35;
    final active = st != NovaState.idle;
    final pulse =
        active ? 1 + 0.04 * sin(t * 8 * pi) : 1 + 0.015 * sin(t * 2 * pi);
    final hot =
        Color.lerp(const Color(0xFFFF6FB5), const Color(0xFFFF3B5C), jealousy)!;
    const violet = Color(0xFF6B3BFF);
    const dark = Color(0xFF1B0A3A);

    // Leuchten
    canvas.drawCircle(
      c,
      r * 1.5,
      Paint()
        ..shader = RadialGradient(colors: [hot.withAlpha(70), Colors.transparent])
            .createShader(Rect.fromCircle(center: c, radius: r * 1.5)),
    );

    // Kugel
    final rr = r * pulse;
    canvas.drawCircle(
      c,
      rr,
      Paint()
        ..shader = RadialGradient(colors: [hot, violet])
            .createShader(Rect.fromCircle(center: c, radius: rr)),
    );

    // Ring (dreht sich, wenn Nova aktiv ist)
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..color =
          Color.lerp(const Color(0xFF8A4FBF), const Color(0xFFFF3B5C), jealousy)!;
    final rot = active ? t * 2 * pi : 0.0;
    final ringRect = Rect.fromCircle(center: c, radius: r * 1.4);
    final a0 = -pi / 2 + 0.25 + rot;
    canvas.drawArc(ringRect, a0, pi * 1.55, false, ring);
    canvas.drawArc(ringRect, a0 + pi * 1.55 + 0.45, pi * 0.25, false, ring);

    // Augen (blinzeln kurz am Ende jedes Durchlaufs)
    final blink = t > 0.94 ? 0.12 : 1.0;
    final eyeY = c.dy - rr * 0.05;
    final eyeDx = rr * 0.30;
    final eyeW = rr * 0.13;
    final eyeH = rr * 0.20 * blink * (1 - 0.3 * jealousy);
    for (final s in [-1.0, 1.0]) {
      final e = Offset(c.dx + s * eyeDx, eyeY);
      canvas.drawOval(
        Rect.fromCenter(center: e, width: eyeW * 2, height: eyeH * 2),
        Paint()..color = dark,
      );
      if (blink > 0.5) {
        canvas.drawCircle(
          e.translate(-eyeW * 0.3, -eyeH * 0.35),
          eyeW * 0.28,
          Paint()..color = Colors.white,
        );
      }
      // Bäckchen
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(c.dx + s * rr * 0.52, eyeY + rr * 0.28),
          width: rr * 0.22,
          height: rr * 0.12,
        ),
        Paint()..color = const Color(0xFFFF8FC8).withAlpha(90),
      );
    }

    // Mund (öffnet sich beim Sprechen)
    final mouthY = c.dy + rr * 0.36;
    final open = st == NovaState.speaking ? 0.25 + 0.75 * sin(t * 16 * pi).abs() : 0.0;
    if (open < 0.05) {
      canvas.drawArc(
        Rect.fromCenter(
            center: Offset(c.dx, mouthY - rr * 0.03),
            width: rr * 0.34,
            height: rr * 0.2),
        0.2 * pi,
        0.6 * pi,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round
          ..color = dark,
      );
    } else {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(c.dx, mouthY),
          width: rr * 0.2,
          height: rr * 0.06 + open * rr * 0.22,
        ),
        Paint()..color = dark,
      );
    }
  }

  @override
  bool shouldRepaint(covariant OrbPainter old) => true;
}
