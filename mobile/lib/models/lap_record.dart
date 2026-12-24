/// Registro de una vuelta almacenada localmente en SQLite (Offline-First).
///
/// Cada vuelta nace con un `id` UUID v4 generado en el móvil y con
/// `syncStatus = 'pending'`. Al sincronizar contra `POST /sync/batch`,
/// pasa a `'synced'` (o `'rejected'` si violó la regla de negocio del servidor,
/// por ejemplo `lap_ms < 40000`).
class LapRecord {
  const LapRecord({
    required this.id,
    required this.driverId,
    required this.driverName,
    required this.trackId,
    required this.lapMs,
    required this.recordedAt,
    required this.updatedAt,
    required this.syncStatus,
    this.errorMessage,
  });

  final String id;
  final String driverId;
  final String driverName;
  final String trackId;
  final int lapMs;
  final DateTime recordedAt;
  final DateTime updatedAt;
  final String syncStatus; // 'pending' | 'synced' | 'rejected'
  final String? errorMessage;

  Map<String, Object?> toSqlMap() => {
        'id': id,
        'driver_id': driverId,
        'driver_name': driverName,
        'track_id': trackId,
        'lap_ms': lapMs,
        'recorded_at': recordedAt.toUtc().toIso8601String(),
        'updated_at': updatedAt.toUtc().toIso8601String(),
        'sync_status': syncStatus,
        'error_message': errorMessage,
      };

  Map<String, dynamic> toApiJson() => {
        'id': id,
        'driver_id': driverId,
        'driver_name': driverName,
        'track_id': trackId,
        'lap_ms': lapMs,
        'recorded_at': recordedAt.toUtc().toIso8601String(),
      };

  factory LapRecord.fromSqlMap(Map<String, Object?> map) => LapRecord(
        id: map['id'] as String,
        driverId: map['driver_id'] as String,
        driverName: map['driver_name'] as String,
        trackId: map['track_id'] as String,
        lapMs: map['lap_ms'] as int,
        recordedAt: DateTime.parse(map['recorded_at'] as String).toUtc(),
        updatedAt: DateTime.parse(map['updated_at'] as String).toUtc(),
        syncStatus: map['sync_status'] as String,
        errorMessage: map['error_message'] as String?,
      );
}

/// Formatea milisegundos en `mm:ss.mmm` para mostrar telemetría legible.
String formatLapMs(int lapMs) {
  final clamped = lapMs < 0 ? 0 : lapMs;
  final minutes = clamped ~/ 60000;
  final seconds = (clamped % 60000) ~/ 1000;
  final millis = clamped % 1000;
  return '${minutes.toString().padLeft(2, '0')}:'
      '${seconds.toString().padLeft(2, '0')}.'
      '${millis.toString().padLeft(3, '0')}';
}
