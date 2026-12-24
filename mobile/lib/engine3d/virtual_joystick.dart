import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Joystick virtual analógico para controlar dirección (eje X) y aceleración/freno (eje Y)
/// de los trineos en el motor 3D.
class VirtualJoystick extends StatefulWidget {
  const VirtualJoystick({
    super.key,
    required this.onChanged,
    this.size = 128,
    this.accentColor = Colors.cyanAccent,
  });

  /// Callback con vector normalizado `dx ∈ [-1, 1]` (izq/der) y `dy ∈ [-1, 1]` (arriba/abajo).
  final ValueChanged<Offset> onChanged;
  final double size;
  final Color accentColor;

  @override
  State<VirtualJoystick> createState() => _VirtualJoystickState();
}

class _VirtualJoystickState extends State<VirtualJoystick> {
  Offset _normalized = Offset.zero;

  void _updateFromLocalPosition(Offset localPos) {
    final radius = widget.size / 2;
    final center = Offset(radius, radius);
    final delta = localPos - center;
    final maxDist = radius * 0.68;
    final dist = delta.distance;

    Offset clamped;
    if (dist > maxDist && dist > 0) {
      clamped = Offset(delta.dx / dist * maxDist, delta.dy / dist * maxDist);
    } else {
      clamped = delta;
    }

    final norm = Offset(
      (clamped.dx / maxDist).clamp(-1.0, 1.0),
      (-clamped.dy / maxDist).clamp(-1.0, 1.0), // Arriba = +1.0 (acelerar)
    );

    setState(() => _normalized = norm);
    widget.onChanged(norm);
  }

  void _reset() {
    setState(() => _normalized = Offset.zero);
    widget.onChanged(Offset.zero);
  }

  @override
  Widget build(BuildContext context) {
    final radius = widget.size / 2;
    final knobTravel = radius * 0.52;
    final knobOffset = Offset(
      _normalized.dx * knobTravel,
      -_normalized.dy * knobTravel,
    );

    return GestureDetector(
      onPanStart: (d) => _updateFromLocalPosition(d.localPosition),
      onPanUpdate: (d) => _updateFromLocalPosition(d.localPosition),
      onPanEnd: (_) => _reset(),
      onPanCancel: _reset,
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Base circular translúcida del joystick
            Container(
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.black.withValues(alpha: 0.42),
                border: Border.all(
                  color: widget.accentColor.withValues(alpha: 0.75),
                  width: 2.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: widget.accentColor.withValues(alpha: 0.25),
                    blurRadius: 14,
                  ),
                ],
              ),
              child: CustomPaint(
                painter: _JoystickCrosshairPainter(widget.accentColor),
              ),
            ),
            // Palanca móvil
            Transform.translate(
              offset: knobOffset,
              child: Container(
                width: widget.size * 0.38,
                height: widget.size * 0.38,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      Colors.white,
                      widget.accentColor,
                    ],
                  ),
                  border: Border.all(color: Colors.white, width: 2),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.45),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.sports_esports,
                  size: 20,
                  color: Colors.black87,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _JoystickCrosshairPainter extends CustomPainter {
  _JoystickCrosshairPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: 0.28)
      ..strokeWidth = 1.5;
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width * 0.38;
    canvas.drawLine(Offset(c.dx - r, c.dy), Offset(c.dx + r, c.dy), paint);
    canvas.drawLine(Offset(c.dx, c.dy - r), Offset(c.dx, c.dy + r), paint);

    // Flechas sutiles en los 4 ejes
    final arrowPaint = Paint()..color = Colors.white.withValues(alpha: 0.45);
    for (int i = 0; i < 4; i++) {
      final a = i * math.pi / 2;
      final tip = Offset(c.dx + math.cos(a) * (r + 6), c.dy + math.sin(a) * (r + 6));
      canvas.drawCircle(tip, 2.2, arrowPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _JoystickCrosshairPainter oldDelegate) =>
      oldDelegate.color != color;
}
