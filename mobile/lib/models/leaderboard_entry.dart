/// Tabla de puntos estilo Fórmula 1 (espejo de la regla de negocio del backend
/// para calcular clasificaciones locales inmediatas en modo avión).
const List<int> kF1PointsTable = [25, 18, 15, 12, 10, 8, 6, 4, 2, 1];

int f1PointsForPosition(int position) {
  if (position <= 0 || position > kF1PointsTable.length) {
    return 0;
  }
  return kF1PointsTable[position - 1];
}

class LeaderboardEntry {
  const LeaderboardEntry({
    required this.position,
    required this.driverId,
    required this.driverName,
    required this.trackId,
    required this.bestLapMs,
    required this.lapsCount,
    required this.points,
    required this.updatedAt,
    required this.hasPendingLocal,
  });

  final int position;
  final String driverId;
  final String driverName;
  final String trackId;
  final int bestLapMs;
  final int lapsCount;
  final int points;
  final DateTime updatedAt;
  final bool hasPendingLocal;

  factory LeaderboardEntry.fromApiJson(Map<String, dynamic> json) {
    return LeaderboardEntry(
      position: (json['position'] as num).toInt(),
      driverId: json['driver_id'] as String,
      driverName: json['driver_name'] as String,
      trackId: json['track_id'] as String,
      bestLapMs: (json['best_lap_ms'] as num).toInt(),
      lapsCount: (json['laps_count'] as num).toInt(),
      points: (json['points'] as num).toInt(),
      updatedAt: DateTime.parse(json['updated_at'] as String).toUtc(),
      hasPendingLocal: false,
    );
  }
}
