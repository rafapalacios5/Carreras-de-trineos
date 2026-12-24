import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/lap_record.dart';
import '../models/leaderboard_entry.dart';

/// Capa de almacenamiento local Offline-First sobre SQLite (`sqflite`).
///
/// ¿Por qué vive aquí?
/// La app móvil NO depende de tener conexión para jugar ni para consultar
/// la clasificación:
/// 1. Toda vuelta registrada se guarda al instante en `laps` con `sync_status = 'pending'`.
/// 2. La pantalla de Leaderboard lee SIEMPRE primero desde SQLite local,
///    fusionando vueltas locales + cache remota sincronizada.
class LocalDatabase {
  LocalDatabase._();
  static final LocalDatabase instance = LocalDatabase._();

  static const String _dbName = 'carreras_trineos_offline.db';
  static const int _dbVersion = 1;

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    final dbPath = await getDatabasesPath();
    final fullPath = p.join(dbPath, _dbName);
    _db = await openDatabase(
      fullPath,
      version: _dbVersion,
      onCreate: _onCreate,
    );
    return _db!;
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE laps (
        id TEXT PRIMARY KEY,
        driver_id TEXT NOT NULL,
        driver_name TEXT NOT NULL,
        track_id TEXT NOT NULL,
        lap_ms INTEGER NOT NULL,
        recorded_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        sync_status TEXT NOT NULL DEFAULT 'pending',
        error_message TEXT
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_laps_track_status ON laps (track_id, sync_status)
    ''');

    await db.execute('''
      CREATE TABLE remote_leaderboard (
        track_id TEXT NOT NULL,
        driver_id TEXT NOT NULL,
        driver_name TEXT NOT NULL,
        best_lap_ms INTEGER NOT NULL,
        laps_count INTEGER NOT NULL,
        points INTEGER NOT NULL,
        updated_at TEXT NOT NULL,
        PRIMARY KEY (track_id, driver_id)
      )
    ''');

    await db.execute('''
      CREATE TABLE sync_meta (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');
  }

  /// Guarda una vuelta al instante en SQLite (funciona en modo avión).
  Future<void> insertLocalLap(LapRecord lap) async {
    final db = await database;
    await db.insert(
      'laps',
      lap.toSqlMap(),
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  /// Devuelve todas las vueltas pendientes de envío al servidor.
  Future<List<LapRecord>> getPendingLaps() async {
    final db = await database;
    final rows = await db.query(
      'laps',
      where: 'sync_status = ?',
      whereArgs: ['pending'],
      orderBy: 'recorded_at ASC',
    );
    return rows.map(LapRecord.fromSqlMap).toList();
  }

  /// Devuelve el historial local reciente (para auditoría visual en clase).
  Future<List<LapRecord>> getRecentLaps({String? trackId, int limit = 30}) async {
    final db = await database;
    final rows = await db.query(
      'laps',
      where: trackId != null ? 'track_id = ?' : null,
      whereArgs: trackId != null ? [trackId] : null,
      orderBy: 'recorded_at DESC',
      limit: limit,
    );
    return rows.map(LapRecord.fromSqlMap).toList();
  }

  Future<int> countPendingLaps() async {
    final db = await database;
    final result = await db.rawQuery(
      "SELECT COUNT(*) AS cnt FROM laps WHERE sync_status = 'pending'",
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  /// Actualiza el estado de sincronización tras la respuesta de `POST /sync/batch`.
  Future<void> updateLapSyncStatus(
    String lapId,
    String syncStatus, {
    String? errorMessage,
  }) async {
    final db = await database;
    await db.update(
      'laps',
      {
        'sync_status': syncStatus,
        'error_message': errorMessage,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [lapId],
    );
  }

  /// Fusiona entradas descargadas desde `GET /leaderboard?updated_after=...`.
  Future<void> upsertRemoteLeaderboard(List<LeaderboardEntry> entries) async {
    if (entries.isEmpty) return;
    final db = await database;
    final batch = db.batch();
    for (final entry in entries) {
      batch.insert(
        'remote_leaderboard',
        {
          'track_id': entry.trackId,
          'driver_id': entry.driverId,
          'driver_name': entry.driverName,
          'best_lap_ms': entry.bestLapMs,
          'laps_count': entry.lapsCount,
          'points': entry.points,
          'updated_at': entry.updatedAt.toUtc().toIso8601String(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<String?> getMeta(String key) async {
    final db = await database;
    final rows = await db.query(
      'sync_meta',
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['value'] as String;
  }

  Future<void> setMeta(String key, String value) async {
    final db = await database;
    await db.insert(
      'sync_meta',
      {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Permite al usuario borrar en cualquier momento todos sus tiempos locales en SQLite.
  Future<void> clearAllLocalData() async {
    final db = await database;
    await db.delete('laps');
    await db.delete('remote_leaderboard');
    await db.delete('sync_meta');
  }

  /// Lee SIEMPRE primero desde SQLite local para construir el Leaderboard offline-first.
  /// Combina:
  /// - Cache sincronizada del servidor (`remote_leaderboard`)
  /// - Vueltas locales (`pending` y `synced`, excluyendo `rejected`)
  /// y ordena por mejor tiempo asignando puntos F1 (25, 18, 15, 12, 10, 8, 6, 4, 2, 1).
  Future<List<LeaderboardEntry>> getOfflineFirstLeaderboard(
    String trackId,
  ) async {
    final db = await database;

    final remoteRows = await db.query(
      'remote_leaderboard',
      where: 'track_id = ?',
      whereArgs: [trackId],
    );

    final localRows = await db.query(
      'laps',
      where: "track_id = ? AND sync_status != 'rejected'",
      whereArgs: [trackId],
    );

    final Map<String, _MergedDriver> merged = {};

    for (final row in remoteRows) {
      final driverId = row['driver_id'] as String;
      merged[driverId] = _MergedDriver(
        driverId: driverId,
        driverName: row['driver_name'] as String,
        trackId: trackId,
        bestLapMs: row['best_lap_ms'] as int,
        lapsCount: row['laps_count'] as int,
        updatedAt: DateTime.parse(row['updated_at'] as String).toUtc(),
        hasPendingLocal: false,
      );
    }

    for (final row in localRows) {
      final lap = LapRecord.fromSqlMap(row);
      final existing = merged[lap.driverId];
      final isPending = lap.syncStatus == 'pending';

      if (existing == null) {
        merged[lap.driverId] = _MergedDriver(
          driverId: lap.driverId,
          driverName: lap.driverName,
          trackId: trackId,
          bestLapMs: lap.lapMs,
          lapsCount: 1,
          updatedAt: lap.updatedAt,
          hasPendingLocal: isPending,
        );
      } else {
        if (lap.lapMs < existing.bestLapMs) {
          existing.bestLapMs = lap.lapMs;
        }
        if (isPending) {
          existing.lapsCount += 1;
          existing.hasPendingLocal = true;
        }
        if (lap.updatedAt.isAfter(existing.updatedAt)) {
          existing.updatedAt = lap.updatedAt;
        }
      }
    }

    final sorted = merged.values.toList()
      ..sort((a, b) {
        final cmp = a.bestLapMs.compareTo(b.bestLapMs);
        if (cmp != 0) return cmp;
        return a.updatedAt.compareTo(b.updatedAt);
      });

    return List<LeaderboardEntry>.generate(sorted.length, (idx) {
      final d = sorted[idx];
      final pos = idx + 1;
      return LeaderboardEntry(
        position: pos,
        driverId: d.driverId,
        driverName: d.driverName,
        trackId: d.trackId,
        bestLapMs: d.bestLapMs,
        lapsCount: d.lapsCount,
        points: f1PointsForPosition(pos),
        updatedAt: d.updatedAt,
        hasPendingLocal: d.hasPendingLocal,
      );
    });
  }
}

class _MergedDriver {
  _MergedDriver({
    required this.driverId,
    required this.driverName,
    required this.trackId,
    required this.bestLapMs,
    required this.lapsCount,
    required this.updatedAt,
    required this.hasPendingLocal,
  });

  final String driverId;
  final String driverName;
  final String trackId;
  int bestLapMs;
  int lapsCount;
  DateTime updatedAt;
  bool hasPendingLocal;
}
