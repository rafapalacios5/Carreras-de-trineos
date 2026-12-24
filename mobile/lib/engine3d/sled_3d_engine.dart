import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../models/racer.dart';
import '../models/track.dart';

/// Estado dinámico de un competidor en la pista 3D (incluye saltos y sacudidas por bache).
class SledCompetitorState {
  SledCompetitorState({
    required this.racer,
    required this.distanceMeters,
    required this.lateralOffset,
    required this.speedMps,
    required this.isPlayer,
  });

  final Racer racer;
  double distanceMeters;
  double lateralOffset; // [-1.15 .. 1.15]
  double speedMps;
  double jumpHeight = 0.0; // Altura en metros durante un salto de rampa
  double verticalVel = 0.0;
  double bumpShake = 0.0;
  double invulnTimer = 0.0;
  double boostTimer = 0.0;
  double starTimer = 0.0;
  double slowTimer = 0.0;
  final bool isPlayer;
}

/// Motor de renderizado 3D en perspectiva (60 FPS, 100% offline) para Flutter.
///
/// Dibuja las 5 pistas con formas diferenciadas, rampas de salto, baches,
/// obstáculos esquivables en carril, los 6 competidores y nieve en movimiento.
class Sled3DTrackPainter extends CustomPainter {
  Sled3DTrackPainter({
    required this.track,
    required this.player,
    required this.competitors,
    required this.steerAngle,
    required this.snowPhase,
  });

  final RaceTrack track;
  final SledCompetitorState player;
  final List<SledCompetitorState> competitors;
  final double steerAngle;
  final double snowPhase;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final shakeY = player.bumpShake > 0
        ? math.sin(snowPhase * 65.0) * player.bumpShake * 9.0
        : 0.0;
    final horizonY = h * 0.42 + shakeY;

    // 1. Cielo degradado
    final skyRect = Rect.fromLTWH(0, 0, w, horizonY + 14);
    canvas.drawRect(
      skyRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [track.skyTop, track.skyBottom],
        ).createShader(skyRect),
    );

    _drawHorizonMountains(canvas, w, horizonY);

    // 2. Proyección 3D de la pista
    const int drawSegments = 56;
    const double segmentLength = 5.5;
    const double cameraDepth = 0.85;

    final double baseZ = player.distanceMeters;
    final double baseElevation = track.elevationAt(baseZ);

    double curveAccum = 0.0;
    double curveDx = 0.0;
    final List<_ProjectedSlice> slices = [];

    for (int i = 1; i <= drawSegments; i++) {
      final worldZ = baseZ + i * segmentLength;
      final relZ = i * segmentLength;
      final curvature = track.curvatureAt(worldZ);
      curveDx += curvature * 0.032;
      curveAccum += curveDx;

      final scale = cameraDepth / (relZ * 0.09 + 0.25);
      final worldY = track.elevationAt(worldZ) - baseElevation;
      final screenY = horizonY + (scale * h * 0.52) - (worldY * scale * 2.2);
      final screenX = (w / 2) -
          (player.lateralOffset * scale * w * 0.48) +
          (curveAccum * scale * w * 0.22);
      final roadW = scale * w * 0.56;

      slices.add(_ProjectedSlice(
        worldZ: worldZ,
        relZ: relZ,
        screenX: screenX,
        screenY: screenY.clamp(horizonY - 24, h + 60),
        roadWidth: roadW,
        scale: scale,
        stripeIndex: (worldZ ~/ segmentLength),
      ));
    }

    for (int i = slices.length - 1; i >= 1; i--) {
      final far = slices[i];
      final near = slices[i - 1];
      if (near.screenY <= far.screenY) continue;

      final isEven = (far.stripeIndex % 2) == 0;

      canvas.drawRect(
        Rect.fromLTRB(0, far.screenY, w, near.screenY + 1),
        Paint()..color = isEven ? track.groundLight : track.groundDark,
      );

      _drawTrapezoid(
        canvas,
        far.screenX,
        far.screenY,
        far.roadWidth * 1.16,
        near.screenX,
        near.screenY,
        near.roadWidth * 1.16,
        isEven ? track.curbPrimary : track.curbSecondary,
      );

      _drawTrapezoid(
        canvas,
        far.screenX,
        far.screenY,
        far.roadWidth,
        near.screenX,
        near.screenY,
        near.roadWidth,
        isEven ? track.roadLight : track.roadDark,
      );

      if (isEven) {
        _drawTrapezoid(
          canvas,
          far.screenX,
          far.screenY,
          far.roadWidth * 0.04,
          near.screenX,
          near.screenY,
          near.roadWidth * 0.04,
          Colors.white.withValues(alpha: 0.72),
        );
      }

      final modDist = far.worldZ % track.lengthMeters;
      if (modDist < segmentLength * 2.2) {
        _drawFinishLine(canvas, far, near);
      }

      if (far.stripeIndex % 6 == 0) {
        _drawSideProp(canvas, far, -1);
        _drawSideProp(canvas, far, 1);
      }
    }

    // 3. Dibujar complicaciones proporcionales + filas de 4 bloques "?" arcoíris
    final allItems = <TrackHazard>[
      ...track.hazards,
      for (final rowU in kItemBoxRowUs)
        for (final lane in kItemBoxLanes)
          TrackHazard(type: HazardType.itemBox, u: rowU, lane: lane),
    ];

    final visibleHazards = allItems
        .map((hz) {
          final hzZ = hz.u * track.lengthMeters;
          final rel = _relativeForwardDist(hzZ, baseZ);
          return (hz, rel);
        })
        .where((pair) => pair.$2 >= 4.0 && pair.$2 <= drawSegments * segmentLength)
        .toList()
      ..sort((a, b) => b.$2.compareTo(a.$2));

    for (final (hz, rel) in visibleHazards) {
      final sliceIdx = ((rel / segmentLength).round() - 1).clamp(0, slices.length - 1);
      final sl = slices[sliceIdx];
      _drawHazard(canvas, sl, hz);
    }

    // 4. Competidores IA
    final aiRacers = competitors.where((c) => !c.isPlayer).toList()
      ..sort((a, b) => _relativeForwardDist(b.distanceMeters, baseZ)
          .compareTo(_relativeForwardDist(a.distanceMeters, baseZ)));

    for (final ai in aiRacers) {
      final rel = _relativeForwardDist(ai.distanceMeters, baseZ);
      if (rel < 3.0 || rel > drawSegments * segmentLength) continue;
      final sliceIdx = ((rel / segmentLength).round() - 1).clamp(0, slices.length - 1);
      final sl = slices[sliceIdx];
      final x = sl.screenX + ai.lateralOffset * sl.roadWidth * 0.85;
      final y = sl.screenY - ai.jumpHeight * sl.scale * 22.0;
      final sledScale = (sl.scale * 1.45).clamp(0.18, 1.25);

      _drawSled3D(
        canvas,
        center: Offset(x, y),
        scale: sledScale,
        racer: ai.racer,
        tilt: 0.0,
        showNameTag: sledScale > 0.30,
        turboActive: ai.speedMps > 32,
      );
    }

    // 5. Trineo del jugador (elevado cuando salta por una rampa!)
    final jumpLiftPx = player.jumpHeight * 28.0;
    final playerScale = 1.28 + (player.jumpHeight * 0.08).clamp(0.0, 0.25);
    _drawSled3D(
      canvas,
      center: Offset(w * 0.5 + steerAngle * 14, h * 0.86 - jumpLiftPx + shakeY),
      scale: playerScale,
      racer: player.racer,
      tilt: steerAngle * 0.18,
      showNameTag: false,
      turboActive: player.speedMps > 36 || player.boostTimer > 0,
    );

    _drawSnowParticles(canvas, w, h);
  }

  void _drawHazard(Canvas canvas, _ProjectedSlice sl, TrackHazard hz) {
    final x = sl.screenX + hz.lane * sl.roadWidth * 0.85;
    final y = sl.screenY;
    final s = sl.roadWidth * 0.26;

    switch (hz.type) {
      case HazardType.jump:
        // Rampa amarilla/cian con flecha turbo
        final ramp = Path()
          ..moveTo(x - s * 1.1, y)
          ..lineTo(x + s * 1.1, y)
          ..lineTo(x + s * 0.85, y - s * 0.55)
          ..lineTo(x - s * 0.85, y - s * 0.55)
          ..close();
        canvas.drawPath(ramp, Paint()..color = const Color(0xFFFACC15));
        canvas.drawPath(
          ramp,
          Paint()
            ..color = Colors.cyanAccent
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
        break;
      case HazardType.bump:
        // Bache oscuro con borde naranja de advertencia
        canvas.drawOval(
          Rect.fromCenter(center: Offset(x, y), width: s * 1.8, height: s * 0.65),
          Paint()..color = const Color(0xFF1E293B),
        );
        canvas.drawOval(
          Rect.fromCenter(center: Offset(x, y), width: s * 1.8, height: s * 0.65),
          Paint()
            ..color = Colors.deepOrangeAccent
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
        break;
      case HazardType.obstacle:
        // Bloque de hielo / obstáculo esquivable con banda roja
        final rect = Rect.fromCenter(
          center: Offset(x, y - s * 0.55),
          width: s * 1.25,
          height: s * 1.15,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(4)),
          Paint()..color = const Color(0xFFBAE6FD),
        );
        canvas.drawRect(
          Rect.fromCenter(center: Offset(x, y - s * 0.55), width: s * 1.28, height: s * 0.28),
          Paint()..color = Colors.redAccent,
        );
        break;
      case HazardType.itemBox:
        // Cubo arcoíris flotante con "?" estilo Mario Kart
        final bob = math.sin(snowPhase * 4.5 + hz.lane * 5.0) * (s * 0.14);
        final rect = Rect.fromCenter(
          center: Offset(x, y - s * 0.85 + bob),
          width: s * 1.05,
          height: s * 1.05,
        );
        final rrect = RRect.fromRectAndRadius(rect, Radius.circular(s * 0.18));
        canvas.drawRRect(
          rrect,
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFFFF3B9A),
                Color(0xFF38F8C4),
                Color(0xFFFDE047),
              ],
            ).createShader(rect),
        );
        canvas.drawRRect(
          rrect,
          Paint()
            ..color = Colors.white.withValues(alpha: 0.9)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6,
        );
        if (s > 10) {
          final tp = TextPainter(
            text: TextSpan(
              text: '?',
              style: TextStyle(
                color: Colors.white,
                fontSize: (s * 0.72).clamp(9.0, 26.0),
                fontWeight: FontWeight.w900,
                shadows: const [Shadow(color: Color(0xFF00A8FF), blurRadius: 4)],
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
          tp.paint(
            canvas,
            Offset(rect.center.dx - tp.width / 2, rect.center.dy - tp.height / 2),
          );
        }
        break;
    }
  }

  double _relativeForwardDist(double targetZ, double baseZ) {
    final diff = (targetZ - baseZ) % track.lengthMeters;
    return diff < 0 ? diff + track.lengthMeters : diff;
  }

  void _drawHorizonMountains(Canvas canvas, double w, double horizonY) {
    final shift = (player.distanceMeters * 0.15) % w;

    // 1. Nubes esponjosas estilizadas en el cielo (referencia Mario Kart)
    final cloudPaint = Paint()..color = Colors.white.withValues(alpha: 0.78);
    for (int i = 0; i < 6; i++) {
      final cx = ((i * (w / 4.2) - snowPhase * 12.0 - shift * 0.08) % (w + 90)) - 45;
      final cy = horizonY * (0.22 + (i % 3) * 0.16);
      canvas.drawOval(Rect.fromCenter(center: Offset(cx, cy), width: 64, height: 22), cloudPaint);
      canvas.drawOval(Rect.fromCenter(center: Offset(cx - 18, cy + 4), width: 38, height: 16), cloudPaint);
      canvas.drawOval(Rect.fromCenter(center: Offset(cx + 20, cy + 3), width: 42, height: 17), cloudPaint);
    }

    // 2. Agujas / picos lejanos azulados con neblina atmosférica
    final farPaint = Paint()..color = track.skyTop.withValues(alpha: 0.42);
    final farPath = Path()..moveTo(0, horizonY + 8);
    for (int i = -1; i <= 8; i++) {
      final px = (i * (w / 6)) - (shift * 0.14);
      final ph = 42.0 + ((i.abs() * 23) % 44);
      farPath.lineTo(px + w / 12, horizonY - ph);
      farPath.lineTo(px + w / 6, horizonY + 8);
    }
    farPath.close();
    canvas.drawPath(farPath, farPaint);

    // 3. Montañas cercanas esculpidas con cumbres nevadas navideñas
    final nearPaint = Paint()..color = track.skyTop.withValues(alpha: 0.68);
    final snowCapPaint = Paint()..color = Colors.white.withValues(alpha: 0.88);
    for (int i = -1; i <= 7; i++) {
      final baseX = (i * (w / 5)) - (shift * 0.25);
      final peakX = baseX + w / 10;
      final peakH = 30.0 + ((i.abs() * 19) % 34);
      final mPath = Path()
        ..moveTo(baseX, horizonY + 8)
        ..lineTo(peakX, horizonY - peakH)
        ..lineTo(baseX + w / 5, horizonY + 8)
        ..close();
      canvas.drawPath(mPath, nearPaint);

      // Cumbre nevada brillante
      final capPath = Path()
        ..moveTo(peakX, horizonY - peakH)
        ..lineTo(peakX - w * 0.032, horizonY - peakH * 0.56)
        ..lineTo(peakX + w * 0.032, horizonY - peakH * 0.56)
        ..close();
      canvas.drawPath(capPath, snowCapPaint);
    }
  }

  void _drawTrapezoid(
    Canvas canvas,
    double x1,
    double y1,
    double w1,
    double x2,
    double y2,
    double w2,
    Color color,
  ) {
    final path = Path()
      ..moveTo(x1 - w1, y1)
      ..lineTo(x1 + w1, y1)
      ..lineTo(x2 + w2, y2)
      ..lineTo(x2 - w2, y2)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  void _drawFinishLine(Canvas canvas, _ProjectedSlice far, _ProjectedSlice near) {
    const int checks = 8;
    for (int c = 0; c < checks; c++) {
      final t0 = -1.0 + (2.0 * c / checks);
      final t1 = -1.0 + (2.0 * (c + 1) / checks);
      final path = Path()
        ..moveTo(far.screenX + far.roadWidth * t0, far.screenY)
        ..lineTo(far.screenX + far.roadWidth * t1, far.screenY)
        ..lineTo(near.screenX + near.roadWidth * t1, near.screenY)
        ..lineTo(near.screenX + near.roadWidth * t0, near.screenY)
        ..close();
      canvas.drawPath(
        path,
        Paint()..color = (c % 2 == 0) ? Colors.white : Colors.black87,
      );
    }
  }

  void _drawSideProp(Canvas canvas, _ProjectedSlice slice, int side) {
    final x = slice.screenX + side * slice.roadWidth * 1.65;
    final y = slice.screenY;
    final h = (slice.roadWidth * 0.68).clamp(6.0, 62.0);
    final w = h * 0.46;

    canvas.drawRect(
      Rect.fromCenter(center: Offset(x, y - h * 0.12), width: w * 0.22, height: h * 0.25),
      Paint()..color = const Color(0xFF5D4037),
    );
    final tri = Path()
      ..moveTo(x, y - h)
      ..lineTo(x - w / 2, y - h * 0.20)
      ..lineTo(x + w / 2, y - h * 0.20)
      ..close();
    canvas.drawPath(tri, Paint()..color = track.propColor);

    // Estrella dorada navideña + esferas de colores sobre los pinos
    if (h > 18) {
      canvas.drawCircle(Offset(x, y - h - 2), (h * 0.07).clamp(2.0, 4.5), Paint()..color = Colors.amberAccent);
      canvas.drawCircle(Offset(x - w * 0.16, y - h * 0.45), 2.0, Paint()..color = Colors.redAccent);
      canvas.drawCircle(Offset(x + w * 0.14, y - h * 0.58), 2.0, Paint()..color = Colors.cyanAccent);
    }
  }

  void _drawSled3D(
    Canvas canvas, {
    required Offset center,
    required double scale,
    required Racer racer,
    required double tilt,
    required bool showNameTag,
    required bool turboActive,
  }) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(tilt);
    canvas.scale(scale);

    canvas.drawOval(
      Rect.fromCenter(center: const Offset(0, 12), width: 78, height: 18),
      Paint()..color = Colors.black.withValues(alpha: 0.26),
    );

    final skiPaint = Paint()..color = const Color(0xFFD5E1EC);
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(-34, 4, 10, 12), const Radius.circular(4)),
      skiPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(24, 4, 10, 12), const Radius.circular(4)),
      skiPaint,
    );

    final bodyRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-32, -16, 64, 24),
      const Radius.circular(10),
    );
    canvas.drawRRect(bodyRect, Paint()..color = racer.bodyColor);
    canvas.drawRRect(
      bodyRect,
      Paint()
        ..color = Colors.black26
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(-38, -10, 10, 16), const Radius.circular(4)),
      Paint()..color = racer.accentColor,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(28, -10, 10, 16), const Radius.circular(4)),
      Paint()..color = racer.accentColor,
    );

    for (final px in [-14.0, 14.0]) {
      canvas.drawCircle(Offset(px, 0), 6.5, Paint()..color = const Color(0xFF263238));
      canvas.drawCircle(
        Offset(px, 0),
        turboActive ? 5.2 : 3.2,
        Paint()..color = turboActive ? Colors.cyanAccent : Colors.orangeAccent,
      );
    }

    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(-34, -24, 68, 7), const Radius.circular(3)),
      Paint()..color = racer.accentColor,
    );

    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(-13, -38, 26, 20), const Radius.circular(8)),
      Paint()..color = racer.suitColor,
    );
    canvas.drawCircle(const Offset(0, -47), 11, Paint()..color = const Color(0xFFF3C39B));
    canvas.drawArc(
      Rect.fromCircle(center: const Offset(0, -49), radius: 12),
      math.pi,
      math.pi,
      true,
      Paint()..color = racer.hatColor,
    );
    canvas.drawCircle(const Offset(0, -60), 3.5, Paint()..color = racer.accentColor);

    canvas.restore();

    if (showNameTag) {
      final tp = TextPainter(
        text: TextSpan(
          text: racer.name.split(' ').first,
          style: TextStyle(
            color: Colors.white,
            fontSize: (11 * scale).clamp(9.0, 13.0),
            fontWeight: FontWeight.bold,
            shadows: const [Shadow(color: Colors.black, blurRadius: 4)],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(center.dx - tp.width / 2, center.dy - 72 * scale));
    }
  }

  void _drawSnowParticles(Canvas canvas, double w, double h) {
    final paint = Paint()..color = Colors.white.withValues(alpha: 0.65);
    for (int i = 0; i < 28; i++) {
      final sx = ((i * 97.3 + snowPhase * (40 + (i % 5) * 15)) % w);
      final sy = ((i * 53.1 + snowPhase * (75 + (i % 3) * 25)) % h);
      canvas.drawCircle(Offset(sx, sy), 1.4 + (i % 3) * 0.6, paint);
    }
  }

  @override
  bool shouldRepaint(covariant Sled3DTrackPainter oldDelegate) => true;
}

class _ProjectedSlice {
  const _ProjectedSlice({
    required this.worldZ,
    required this.relZ,
    required this.screenX,
    required this.screenY,
    required this.roadWidth,
    required this.scale,
    required this.stripeIndex,
  });

  final double worldZ;
  final double relZ;
  final double screenX;
  final double screenY;
  final double roadWidth;
  final double scale;
  final int stripeIndex;
}
