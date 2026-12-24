import 'package:flutter/material.dart';

import '../data/local_db.dart';
import '../data/sync_service.dart';
import '../models/lap_record.dart';
import '../models/leaderboard_entry.dart';
import '../models/racer.dart';
import '../models/track.dart';

/// Pantalla de Leaderboard Offline-First.
///
/// Regla arquitectónica de la capa cliente:
/// - Lee SIEMPRE primero desde SQLite local (`LocalDatabase.getOfflineFirstLeaderboard`),
///   por lo que abre de inmediato en modo avión.
/// - El botón "Sincronizar" envía las vueltas `pending` a `POST /sync/batch`,
///   las marca como `synced` (o `rejected`) y descarga novedades desde
///   `GET /leaderboard?track_id=...&updated_after=...`.
class LeaderboardScreen extends StatefulWidget {
  const LeaderboardScreen({
    super.key,
    required this.selectedTrack,
    required this.onTrackChanged,
    required this.syncService,
    required this.refreshSignal,
  });

  final RaceTrack selectedTrack;
  final ValueChanged<RaceTrack> onTrackChanged;
  final SyncService syncService;
  final int refreshSignal;

  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen> {
  List<LeaderboardEntry> _entries = [];
  List<LapRecord> _recentLaps = [];
  int _pendingCount = 0;
  bool _isSyncing = false;
  String? _lastSyncBanner;

  @override
  void initState() {
    super.initState();
    _loadFromSqlite();
  }

  @override
  void didUpdateWidget(covariant LeaderboardScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedTrack.id != widget.selectedTrack.id ||
        oldWidget.refreshSignal != widget.refreshSignal) {
      _loadFromSqlite();
    }
  }

  /// Lectura inmediata desde SQLite local (sin red).
  Future<void> _loadFromSqlite() async {
    final trackId = widget.selectedTrack.id;
    final board = await LocalDatabase.instance.getOfflineFirstLeaderboard(trackId);
    final recent = await LocalDatabase.instance.getRecentLaps(trackId: trackId, limit: 20);
    final pending = await LocalDatabase.instance.countPendingLaps();

    if (!mounted) return;
    setState(() {
      _entries = board;
      _recentLaps = recent;
      _pendingCount = pending;
    });
  }

  Future<void> _runSync() async {
    setState(() => _isSyncing = true);
    try {
      final report = await widget.syncService.synchronize(
        trackId: widget.selectedTrack.id,
      );
      await _loadFromSqlite();
      if (!mounted) return;
      setState(() {
        _lastSyncBanner =
            'Sincronizado: ${report.acceptedCount} nuevas, '
            '${report.duplicateCount} duplicadas (idempotentes), '
            '${report.rejectedCount} rechazadas, '
            '${report.downloadedLeaderboardCount} cambios bajados.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _lastSyncBanner = 'Sin conexión / Error de sync (datos siguen seguros en SQLite): $e';
      });
    } finally {
      if (mounted) setState(() => _isSyncing = false);
    }
  }

  Future<void> _editBackendUrl() async {
    final controller = TextEditingController(text: widget.syncService.baseUrl);
    final updated = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('URL del Backend Rust'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            hintText: 'http://localhost:8080',
            helperText: 'En Android Emulator usa http://10.0.2.2:8080',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    if (updated != null && updated.isNotEmpty) {
      setState(() => widget.syncService.baseUrl = updated);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Controles de circuito + Botón "Sincronizar"
        Container(
          padding: const EdgeInsets.all(12),
          color: const Color(0xFF0F172A),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<RaceTrack>(
                      value: widget.selectedTrack,
                      dropdownColor: const Color(0xFF1E293B),
                      decoration: const InputDecoration(
                        labelText: 'Clasificación por circuito (SQLite local primero)',
                        labelStyle: TextStyle(color: Colors.white70, fontSize: 12),
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      items: kTracks
                          .map((t) => DropdownMenuItem(
                                value: t,
                                child: Text(
                                  t.name,
                                  style: const TextStyle(color: Colors.white, fontSize: 13),
                                ),
                              ))
                          .toList(),
                      onChanged: (t) {
                        if (t != null) widget.onTrackChanged(t);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'Configurar URL del servidor',
                    onPressed: _editBackendUrl,
                    icon: const Icon(Icons.settings_ethernet, color: Colors.white70),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _isSyncing ? null : _runSync,
                  icon: _isSyncing
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.sync),
                  label: Text(
                    _isSyncing
                        ? 'Sincronizando...'
                        : 'Sincronizar ($_pendingCount pendientes)',
                  ),
                ),
              ),
              if (_lastSyncBanner != null) ...[
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E293B),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    _lastSyncBanner!,
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ),
              ],
            ],
          ),
        ),

        // Lista de Leaderboard + Historial SQLite
        Expanded(
          child: RefreshIndicator(
            onRefresh: _loadFromSqlite,
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                const Text(
                  '🏆 Clasificación (Puntos F1: 25, 18, 15, 12, 10, 8, 6, 4, 2, 1)',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                const SizedBox(height: 8),
                if (_entries.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text(
                        'Aún no hay tiempos en SQLite para este circuito. '
                        'Registra una vuelta en el Simulador 3D o pulsa Sincronizar.',
                      ),
                    ),
                  )
                else
                  ..._entries.map((e) {
                    final racer = findRacerById(e.driverId);
                    return Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: racer.bodyColor,
                          child: Text(
                            '#${e.position}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        title: Row(
                          children: [
                            Text(
                              e.driverName,
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            if (e.hasPendingLocal) ...[
                              const SizedBox(width: 8),
                              const Chip(
                                label: Text('pending', style: TextStyle(fontSize: 10)),
                                visualDensity: VisualDensity.compact,
                                backgroundColor: Color(0xFFFFF3CD),
                              ),
                            ],
                          ],
                        ),
                        subtitle: Text(
                          'Mejor vuelta: ${formatLapMs(e.bestLapMs)} (${e.bestLapMs} ms) • ${e.lapsCount} vuelta(s)',
                        ),
                        trailing: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              '${e.points} pts',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                                color: Colors.amber,
                              ),
                            ),
                            const Text('F1', style: TextStyle(fontSize: 10)),
                          ],
                        ),
                      ),
                    );
                  }),

                const SizedBox(height: 18),
                const Text(
                  '💾 Cola local SQLite (auditoría de sync_status)',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                const SizedBox(height: 8),
                if (_recentLaps.isEmpty)
                  const Text('Sin registros locales en este circuito.')
                else
                  ..._recentLaps.map((lap) {
                    final Color badgeColor = switch (lap.syncStatus) {
                      'synced' => Colors.green,
                      'rejected' => Colors.redAccent,
                      _ => Colors.orange,
                    };
                    return Card(
                      child: ListTile(
                        dense: true,
                        title: Text(
                          '${lap.driverName} — ${formatLapMs(lap.lapMs)} (${lap.lapMs} ms)',
                        ),
                        subtitle: Text(
                          'UUID: ${lap.id.substring(0, 8)}...${lap.errorMessage != null ? "\n${lap.errorMessage}" : ""}',
                        ),
                        trailing: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: badgeColor.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: badgeColor),
                          ),
                          child: Text(
                            lap.syncStatus,
                            style: TextStyle(
                              color: badgeColor,
                              fontWeight: FontWeight.bold,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
