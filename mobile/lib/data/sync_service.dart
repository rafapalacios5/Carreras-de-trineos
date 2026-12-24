import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/leaderboard_entry.dart';
import 'local_db.dart';

/// Resultado de un ciclo completo de sincronización Offline-First.
class SyncReport {
  const SyncReport({
    required this.sentCount,
    required this.acceptedCount,
    required this.duplicateCount,
    required this.rejectedCount,
    required this.downloadedLeaderboardCount,
    required this.serverTime,
  });

  final int sentCount;
  final int acceptedCount;
  final int duplicateCount;
  final int rejectedCount;
  final int downloadedLeaderboardCount;
  final String serverTime;
}

/// Cliente HTTP de sincronización con el backend Rust (Axum).
///
/// Flujo Offline-First:
/// 1. Toma todas las vueltas con `sync_status = 'pending'` de SQLite.
/// 2. Las envía en lote a `POST /sync/batch`.
/// 3. Marca `created` y `duplicate` como `'synced'` (idempotente) y `rejected`
///    con su motivo (p. ej. tiempo `< 40000 ms`).
/// 4. Descarga novedades desde `GET /leaderboard?track_id=...&updated_after=...`
///    y las fusiona en SQLite local.
class SyncService {
  SyncService({
    LocalDatabase? db,
    String? baseUrl,
  })  : _db = db ?? LocalDatabase.instance,
        baseUrl = baseUrl ?? _defaultBaseUrl();

  final LocalDatabase _db;
  String baseUrl;

  static const String _configuredApiUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://api.carreras-de-trineos.app',
  );

  static String _defaultBaseUrl() {
    if (kDebugMode) {
      if (!kIsWeb && Platform.isAndroid) {
        // En emulador Android (solo modo debug), 10.0.2.2 apunta al host local.
        return 'http://10.0.2.2:8080';
      }
      return 'http://localhost:8080';
    }
    return _configuredApiUrl;
  }

  /// Ejecuta la sincronización bidireccional (push pendientes + pull leaderboard).
  Future<SyncReport> synchronize({required String trackId}) async {
    final pending = await _db.getPendingLaps();
    int accepted = 0;
    int duplicates = 0;
    int rejected = 0;

    // Paso 1: Push por lote a POST /sync/batch si existen vueltas pendientes.
    if (pending.isNotEmpty) {
      final batchUri = Uri.parse('$baseUrl/sync/batch');
      final response = await http
          .post(
            batchUri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'laps': pending.map((l) => l.toApiJson()).toList(),
            }),
          )
          .timeout(const Duration(seconds: 8));

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException(
          'Error en POST /sync/batch (HTTP ${response.statusCode}): ${response.body}',
        );
      }

      final payload = jsonDecode(response.body) as Map<String, dynamic>;
      accepted = (payload['accepted'] as num?)?.toInt() ?? 0;
      duplicates = (payload['duplicates'] as num?)?.toInt() ?? 0;
      rejected = (payload['rejected'] as num?)?.toInt() ?? 0;

      final results = (payload['results'] as List<dynamic>? ?? []);
      for (final raw in results) {
        final item = raw as Map<String, dynamic>;
        final id = item['id'] as String;
        final status = item['status'] as String;
        final message = item['message'] as String?;

        if (status == 'created' || status == 'duplicate') {
          await _db.updateLapSyncStatus(id, 'synced');
        } else {
          await _db.updateLapSyncStatus(
            id,
            'rejected',
            errorMessage: message ?? 'Rechazado por regla de negocio',
          );
        }
      }
    }

    // Paso 2: Pull incremental desde GET /leaderboard?track_id=...&updated_after=...
    final metaKey = 'last_sync_at_$trackId';
    final updatedAfter = await _db.getMeta(metaKey);

    final queryParams = <String, String>{
      'track_id': trackId,
      if (updatedAfter != null && updatedAfter.isNotEmpty)
        'updated_after': updatedAfter,
    };

    final leaderboardUri = Uri.parse('$baseUrl/leaderboard')
        .replace(queryParameters: queryParams);

    final lbResponse = await http
        .get(leaderboardUri)
        .timeout(const Duration(seconds: 8));

    if (lbResponse.statusCode < 200 || lbResponse.statusCode >= 300) {
      throw HttpException(
        'Error en GET /leaderboard (HTTP ${lbResponse.statusCode}): ${lbResponse.body}',
      );
    }

    final lbPayload = jsonDecode(lbResponse.body) as Map<String, dynamic>;
    final serverTime =
        (lbPayload['server_time'] as String?) ?? DateTime.now().toUtc().toIso8601String();
    final rawEntries = (lbPayload['entries'] as List<dynamic>? ?? []);
    final entries = rawEntries
        .map((e) => LeaderboardEntry.fromApiJson(e as Map<String, dynamic>))
        .toList();

    await _db.upsertRemoteLeaderboard(entries);
    await _db.setMeta(metaKey, serverTime);

    return SyncReport(
      sentCount: pending.length,
      acceptedCount: accepted,
      duplicateCount: duplicates,
      rejectedCount: rejected,
      downloadedLeaderboardCount: entries.length,
      serverTime: serverTime,
    );
  }
}
