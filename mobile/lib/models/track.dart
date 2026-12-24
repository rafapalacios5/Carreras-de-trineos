import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Tipo de complicación o bloque de poder sobre la pista.
enum HazardType { jump, bump, obstacle, itemBox }

/// Poderes estilo Mario Kart obtenidos al romper un bloque arcoíris "?".
enum PowerUpType {
  turbo('🍄', 'Turbo Cohete'),
  snowball('❄️', 'Bola Teledirigida'),
  trap('🍌', 'Trampa Helada'),
  star('⭐', 'Estrella Arcoíris'),
  lightning('⚡', 'Rayo Congelante');

  const PowerUpType(this.icon, this.label);
  final String icon;
  final String label;
}

/// Filas estándar de 4 bloques "?" a lo largo de cualquier circuito (como Mario Kart).
const List<double> kItemBoxRowUs = [0.08, 0.43, 0.74];
const List<double> kItemBoxLanes = [-0.60, -0.20, 0.20, 0.60];

/// Complicación ubicada en una fracción `u ∈ [0, 1)` de la vuelta y un carril `lane ∈ [-0.8, 0.8]`.
class TrackHazard {
  const TrackHazard({
    required this.type,
    required this.u,
    required this.lane,
  });

  final HazardType type;
  final double u;
  final double lane;
}

/// Definición de los 5 circuitos de carrera en 3D.
///
/// Cada circuito tiene una forma/geometría única (curvas, rectas, pendientes y
/// silueta 2D para el menú de inicio) y un conjunto equilibrado de complicaciones
/// (saltos, baches y obstáculos) proporcional a su longitud.
class RaceTrack {
  const RaceTrack({
    required this.id,
    required this.name,
    required this.shapeLabel,
    required this.theme,
    required this.difficulty,
    required this.lengthMeters,
    required this.skyTop,
    required this.skyBottom,
    required this.groundLight,
    required this.groundDark,
    required this.roadLight,
    required this.roadDark,
    required this.curbPrimary,
    required this.curbSecondary,
    required this.propColor,
    required this.curveProfile,
    required this.hillProfile,
    required this.minimapOutline,
    required this.hazards,
  });

  final String id;
  final String name;
  final String shapeLabel;
  final String theme;
  final String difficulty;
  final double lengthMeters;
  final Color skyTop;
  final Color skyBottom;
  final Color groundLight;
  final Color groundDark;
  final Color roadLight;
  final Color roadDark;
  final Color curbPrimary;
  final Color curbSecondary;
  final Color propColor;
  final List<double> curveProfile; // Secuencia de curvas por sectores de la pista
  final List<double> hillProfile; // Secuencia de elevaciones por sectores
  final List<Offset> minimapOutline; // Silueta normalizada [0..1] para el Menú y HUD
  final List<TrackHazard> hazards;

  int countHazards(HazardType type) =>
      hazards.where((h) => h.type == type).length;

  /// Interpola suavemente la curvatura según el sector único de cada pista.
  double curvatureAt(double z) {
    final u = ((z % lengthMeters) + lengthMeters) % lengthMeters / lengthMeters;
    return _sampleCyclic(curveProfile, u);
  }

  /// Interpola suavemente la elevación 3D según el perfil de colinas/puentes de la pista.
  double elevationAt(double z) {
    final u = ((z % lengthMeters) + lengthMeters) % lengthMeters / lengthMeters;
    return _sampleCyclic(hillProfile, u);
  }

  static double _sampleCyclic(List<double> values, double u) {
    final n = values.length;
    final scaled = u * n;
    final i0 = scaled.floor() % n;
    final i1 = (i0 + 1) % n;
    final f = scaled - scaled.floor();
    final smooth = f * f * (3 - 2 * f);
    return values[i0] + (values[i1] - values[i0]) * smooth;
  }
}

const List<RaceTrack> kTracks = [
  RaceTrack(
    id: 'glaciar_alpino',
    name: '1. Glaciar Alpino',
    shapeLabel: 'Óvalo alpino clásico + horquilla ancha',
    theme: 'Nieve clásica y recta larga de velocidad',
    difficulty: 'Fácil',
    lengthMeters: 2200,
    skyTop: Color(0xFF1F6FEB),
    skyBottom: Color(0xFFB5E2FF),
    groundLight: Color(0xFFEAF6FF),
    groundDark: Color(0xFFD2E8F8),
    roadLight: Color(0xFF9AC5E8),
    roadDark: Color(0xFF83B3DC),
    curbPrimary: Color(0xFFE53935),
    curbSecondary: Color(0xFFFFFFFF),
    propColor: Color(0xFF1B7A43),
    curveProfile: [0.0, 0.2, 1.1, 0.8, 0.0, 0.0, -0.4, -1.2, -0.7, 0.0],
    hillProfile: [0, 8, 18, 12, 4, 0, 10, 22, 14, 4],
    minimapOutline: [
      Offset(0.50, 0.86), Offset(0.84, 0.80), Offset(0.92, 0.48),
      Offset(0.76, 0.16), Offset(0.32, 0.14), Offset(0.10, 0.36),
      Offset(0.14, 0.72),
    ],
    hazards: [
      TrackHazard(type: HazardType.jump, u: 0.18, lane: 0.0),
      TrackHazard(type: HazardType.bump, u: 0.34, lane: -0.42),
      TrackHazard(type: HazardType.obstacle, u: 0.49, lane: 0.38),
      TrackHazard(type: HazardType.jump, u: 0.67, lane: 0.0),
      TrackHazard(type: HazardType.bump, u: 0.81, lane: 0.40),
      TrackHazard(type: HazardType.obstacle, u: 0.90, lane: -0.36),
    ],
  ),
  RaceTrack(
    id: 'bosque_nevado',
    name: '2. Bosque Nevado',
    shapeLabel: 'Circuito sinuoso en "S" doble entre pinos',
    theme: 'Chicanes técnicas rápidas',
    difficulty: 'Media',
    lengthMeters: 2350,
    skyTop: Color(0xFF234E52),
    skyBottom: Color(0xFF9DECF9),
    groundLight: Color(0xFFDDF3EB),
    groundDark: Color(0xFFC3E4D8),
    roadLight: Color(0xFF6B8A99),
    roadDark: Color(0xFF5A7887),
    curbPrimary: Color(0xFF2E7D32),
    curbSecondary: Color(0xFFF1F8E9),
    propColor: Color(0xFF0E5A36),
    curveProfile: [0.0, 1.3, -1.2, 1.4, 0.4, -1.5, 1.1, -1.3, 0.5, 0.0],
    hillProfile: [0, 14, 6, 24, 10, 0, 20, 8, 16, 4],
    minimapOutline: [
      Offset(0.50, 0.88), Offset(0.86, 0.82), Offset(0.92, 0.56),
      Offset(0.68, 0.46), Offset(0.90, 0.20), Offset(0.52, 0.12),
      Offset(0.42, 0.34), Offset(0.14, 0.16), Offset(0.08, 0.50),
      Offset(0.30, 0.62), Offset(0.14, 0.82),
    ],
    hazards: [
      TrackHazard(type: HazardType.bump, u: 0.12, lane: 0.38),
      TrackHazard(type: HazardType.jump, u: 0.24, lane: 0.0),
      TrackHazard(type: HazardType.obstacle, u: 0.38, lane: -0.45),
      TrackHazard(type: HazardType.bump, u: 0.52, lane: 0.0),
      TrackHazard(type: HazardType.obstacle, u: 0.66, lane: 0.44),
      TrackHazard(type: HazardType.jump, u: 0.79, lane: 0.0),
      TrackHazard(type: HazardType.obstacle, u: 0.91, lane: -0.35),
    ],
  ),
  RaceTrack(
    id: 'volcan_helado',
    name: '3. Volcán Helado',
    shapeLabel: 'Figura en "8" con puente elevado sobre lava',
    theme: 'Cruce elevado y curvas volcánicas',
    difficulty: 'Alta',
    lengthMeters: 2500,
    skyTop: Color(0xFF3A1221),
    skyBottom: Color(0xFFFF7A3D),
    groundLight: Color(0xFF42323D),
    groundDark: Color(0xFF2D2129),
    roadLight: Color(0xFF58657A),
    roadDark: Color(0xFF485366),
    curbPrimary: Color(0xFFFF5722),
    curbSecondary: Color(0xFFFFD54F),
    propColor: Color(0xFFFF6D00),
    curveProfile: [0.2, 1.5, 1.4, 0.6, 0.0, -0.2, -1.5, -1.4, -0.6, 0.0],
    hillProfile: [0, 6, 12, 22, 36, 42, 26, 14, 8, 2],
    minimapOutline: [
      Offset(0.50, 0.50), Offset(0.76, 0.80), Offset(0.94, 0.52),
      Offset(0.76, 0.18), Offset(0.50, 0.50), Offset(0.24, 0.82),
      Offset(0.06, 0.48), Offset(0.24, 0.18),
    ],
    hazards: [
      TrackHazard(type: HazardType.jump, u: 0.14, lane: 0.0),
      TrackHazard(type: HazardType.obstacle, u: 0.27, lane: 0.40),
      TrackHazard(type: HazardType.bump, u: 0.40, lane: -0.38),
      TrackHazard(type: HazardType.jump, u: 0.55, lane: 0.0),
      TrackHazard(type: HazardType.obstacle, u: 0.69, lane: -0.40),
      TrackHazard(type: HazardType.bump, u: 0.80, lane: 0.38),
      TrackHazard(type: HazardType.obstacle, u: 0.90, lane: 0.0),
    ],
  ),
  RaceTrack(
    id: 'canyon_cristal',
    name: '4. Cañón de Cristal',
    shapeLabel: 'Triángulo angular con horquillas y pendientes',
    theme: 'Desfiladero turquesa con subidas y bajadas',
    difficulty: 'Alta',
    lengthMeters: 2450,
    skyTop: Color(0xFF0A2463),
    skyBottom: Color(0xFF62D2E8),
    groundLight: Color(0xFFB5ECFA),
    groundDark: Color(0xFF8CD9EE),
    roadLight: Color(0xFF3E7CB1),
    roadDark: Color(0xFF336A99),
    curbPrimary: Color(0xFF00E5FF),
    curbSecondary: Color(0xFFFFFFFF),
    propColor: Color(0xFF00B8D4),
    curveProfile: [0.0, 0.1, 1.8, -0.9, 1.6, 0.0, -1.1, 1.7, -0.3, 0.0],
    hillProfile: [4, 24, 38, 12, 34, 44, 18, 6, 28, 10],
    minimapOutline: [
      Offset(0.50, 0.86), Offset(0.88, 0.78), Offset(0.68, 0.46),
      Offset(0.82, 0.22), Offset(0.50, 0.10), Offset(0.24, 0.26),
      Offset(0.36, 0.48), Offset(0.10, 0.72),
    ],
    hazards: [
      TrackHazard(type: HazardType.bump, u: 0.13, lane: -0.38),
      TrackHazard(type: HazardType.jump, u: 0.25, lane: 0.0),
      TrackHazard(type: HazardType.obstacle, u: 0.37, lane: 0.42),
      TrackHazard(type: HazardType.jump, u: 0.52, lane: 0.0),
      TrackHazard(type: HazardType.bump, u: 0.64, lane: 0.36),
      TrackHazard(type: HazardType.obstacle, u: 0.76, lane: -0.40),
      TrackHazard(type: HazardType.obstacle, u: 0.89, lane: 0.30),
    ],
  ),
  RaceTrack(
    id: 'aurora_turbo',
    name: '5. Pista Aurora Turbo',
    shapeLabel: 'Estrella Gran Premio nocturna con 3 grandes saltos',
    theme: 'Circuito nocturno bajo aurora boreal',
    difficulty: 'Experta',
    lengthMeters: 2650,
    skyTop: Color(0xFF090D24),
    skyBottom: Color(0xFF1CE89B),
    groundLight: Color(0xFF1A2542),
    groundDark: Color(0xFF121A30),
    roadLight: Color(0xFF2D3E6B),
    roadDark: Color(0xFF233257),
    curbPrimary: Color(0xFF76FF03),
    curbSecondary: Color(0xFFD500F9),
    propColor: Color(0xFF69F0AE),
    curveProfile: [0.0, 1.4, -1.5, 1.6, -1.2, 1.7, -1.6, 1.4, -1.1, 0.0],
    hillProfile: [4, 18, 32, 10, 38, 22, 6, 36, 20, 8],
    minimapOutline: [
      Offset(0.50, 0.88), Offset(0.84, 0.80), Offset(0.94, 0.54),
      Offset(0.72, 0.48), Offset(0.92, 0.22), Offset(0.64, 0.12),
      Offset(0.50, 0.30), Offset(0.36, 0.12), Offset(0.08, 0.24),
      Offset(0.28, 0.48), Offset(0.08, 0.76),
    ],
    hazards: [
      TrackHazard(type: HazardType.jump, u: 0.11, lane: 0.0),
      TrackHazard(type: HazardType.obstacle, u: 0.22, lane: -0.44),
      TrackHazard(type: HazardType.bump, u: 0.33, lane: 0.38),
      TrackHazard(type: HazardType.jump, u: 0.46, lane: 0.0),
      TrackHazard(type: HazardType.obstacle, u: 0.58, lane: 0.44),
      TrackHazard(type: HazardType.bump, u: 0.70, lane: -0.38),
      TrackHazard(type: HazardType.jump, u: 0.81, lane: 0.0),
      TrackHazard(type: HazardType.obstacle, u: 0.91, lane: 0.0),
    ],
  ),
];

RaceTrack findTrackById(String trackId) {
  return kTracks.firstWhere(
    (t) => t.id == trackId,
    orElse: () => kTracks.first,
  );
}

/// Dibuja la silueta real de cada circuito en el Menú de Inicio y el Minimapa.
class TrackSilhouettePainter extends CustomPainter {
  const TrackSilhouettePainter({
    required this.track,
    this.strokeColor = const Color(0xFF38BDF8),
  });

  final RaceTrack track;
  final Color strokeColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (track.minimapOutline.isEmpty) return;
    final path = Path();
    for (int i = 0; i < track.minimapOutline.length; i++) {
      final pt = track.minimapOutline[i];
      final x = pt.dx * size.width;
      final y = pt.dy * size.height;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();

    canvas.drawPath(
      path,
      Paint()
        ..color = strokeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(2.2, size.shortestSide * 0.055)
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant TrackSilhouettePainter oldDelegate) =>
      oldDelegate.track.id != track.id || oldDelegate.strokeColor != strokeColor;
}
