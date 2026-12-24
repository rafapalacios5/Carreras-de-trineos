import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:model_viewer_plus/model_viewer_plus.dart';
import 'package:uuid/uuid.dart';

import '../data/local_db.dart';
import '../engine3d/sled_3d_engine.dart';
import '../engine3d/sled_glb_preview.dart';
import '../engine3d/virtual_joystick.dart';
import '../models/lap_record.dart';
import '../models/racer.dart';
import '../models/track.dart';

/// Pantalla de Simulación 3D Offline-First ("Carreras de Trineos").
///
/// Incluye:
/// - Menú de inicio para elegir jugador (6 competidores Blender + visor `.glb`)
///   y circuito (5 pistas con formas únicas y complicaciones proporcionales)
/// - Motor 3D con saltos de rampa, baches y obstáculos esquivables
/// - Joystick virtual para manejo del trineo
/// - Guardado instantáneo en SQLite local con UUID y `sync_status = 'pending'`.
class RaceSimulationScreen extends StatefulWidget {
  const RaceSimulationScreen({
    super.key,
    required this.selectedTrack,
    required this.onTrackChanged,
    required this.onLapSaved,
  });

  final RaceTrack selectedTrack;
  final ValueChanged<RaceTrack> onTrackChanged;
  final VoidCallback onLapSaved;

  @override
  State<RaceSimulationScreen> createState() => _RaceSimulationScreenState();
}

class _RaceSimulationScreenState extends State<RaceSimulationScreen>
    with SingleTickerProviderStateMixin {
  final Uuid _uuid = const Uuid();
  late final Ticker _ticker;

  static const int _totalLaps = 3;

  bool _showStartMenu = true;
  bool _raceFinished = false;
  Racer _selectedRacer = kRacers.first;
  bool _isRacing = false;
  int _currentLap = 1;
  int _elapsedMs = 0;
  int _totalRaceMs = 0;
  int _pendingCount = 0;
  PowerUpType? _heldPower;
  double _itemPickupCooldown = 0.0;
  final Map<String, int> _bestLapByDriver = {};
  Duration _lastTick = Duration.zero;
  double _snowPhase = 0.0;
  Offset _joystickVector = Offset.zero;
  String? _hazardBanner;
  DateTime? _hazardBannerUntil;

  late List<SledCompetitorState> _competitors;

  @override
  void initState() {
    super.initState();
    _initCompetitors();
    _refreshPendingCount();
    _ticker = createTicker(_onTick)..start();
  }

  @override
  void didUpdateWidget(covariant RaceSimulationScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedTrack.id != widget.selectedTrack.id) {
      _resetRacePositions();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _initCompetitors() {
    _competitors = kRacers.map((racer) {
      final isPlayer = racer.id == _selectedRacer.id;
      return SledCompetitorState(
        racer: racer,
        distanceMeters: isPlayer ? 0.0 : 12.0 + kRacers.indexOf(racer) * 14.0,
        lateralOffset: isPlayer ? 0.0 : racer.laneBias,
        speedMps: 0.0,
        isPlayer: isPlayer,
      );
    }).toList();
  }

  void _resetRacePositions() {
    setState(() {
      _isRacing = false;
      _raceFinished = false;
      _currentLap = 1;
      _elapsedMs = 0;
      _totalRaceMs = 0;
      _bestLapByDriver.clear();
      _joystickVector = Offset.zero;
      _initCompetitors();
    });
  }

  SledCompetitorState get _playerState =>
      _competitors.firstWhere((c) => c.isPlayer);

  int _computePlayerRank() {
    final playerDist = _playerState.distanceMeters;
    int ahead = 0;
    for (final c in _competitors) {
      if (!c.isPlayer && c.distanceMeters > playerDist) {
        ahead++;
      }
    }
    return ahead + 1;
  }

  void _triggerBanner(String text) {
    _hazardBanner = text;
    _hazardBannerUntil = DateTime.now().add(const Duration(milliseconds: 1200));
  }

  void _checkHazards(SledCompetitorState actor, RaceTrack track) {
    final u = (actor.distanceMeters % track.lengthMeters) / track.lengthMeters;

    // 1. Verificar recogida de bloques de poder "?" en filas a lo largo de la pista
    if (actor.isPlayer && _heldPower == null && _itemPickupCooldown <= 0) {
      for (final rowU in kItemBoxRowUs) {
        double du = (u - rowU).abs();
        if (du > 0.5) du = 1.0 - du;
        if (du * track.lengthMeters < 16.0) {
          for (final lane in kItemBoxLanes) {
            if ((actor.lateralOffset - lane).abs() < 0.22) {
              _heldPower = PowerUpType.values[math.Random().nextInt(PowerUpType.values.length)];
              _itemPickupCooldown = 3.5;
              _triggerBanner('${_heldPower!.icon} ¡Poder: ${_heldPower!.label}!');
              break;
            }
          }
        }
      }
    }

    if (actor.invulnTimer > 0 || actor.starTimer > 0) return;

    for (final hz in track.hazards) {
      double du = (u - hz.u).abs();
      if (du > 0.5) du = 1.0 - du;
      final distLong = du * track.lengthMeters;
      final distLat = (actor.lateralOffset - hz.lane).abs();

      if (distLong < 16.0 && distLat < 0.28) {
        switch (hz.type) {
          case HazardType.jump:
            if (actor.jumpHeight <= 0.05) {
              actor.verticalVel = 7.5;
              actor.boostTimer = 1.2;
              actor.invulnTimer = 0.7;
              if (actor.isPlayer) _triggerBanner('🚀 ¡Salto Turbo!');
            }
            break;
          case HazardType.bump:
            if (actor.jumpHeight <= 0.1) {
              actor.speedMps *= 0.72;
              actor.bumpShake = 0.65;
              actor.invulnTimer = 0.9;
              if (actor.isPlayer) _triggerBanner('⚠️ ¡Bache en pista!');
            }
            break;
          case HazardType.obstacle:
            if (actor.jumpHeight < 0.65) {
              actor.speedMps *= 0.45;
              actor.lateralOffset = (actor.lateralOffset +
                      (actor.lateralOffset >= hz.lane ? 0.35 : -0.35))
                  .clamp(-1.0, 1.0);
              actor.bumpShake = 0.85;
              actor.invulnTimer = 1.2;
              if (actor.isPlayer) _triggerBanner('🎁 ¡Obstáculo!');
            }
            break;
          case HazardType.itemBox:
            break;
        }
      }
    }
  }

  void _useHeldPower() {
    final power = _heldPower;
    if (power == null || !_isRacing) return;
    final player = _playerState;
    setState(() => _heldPower = null);

    switch (power) {
      case PowerUpType.turbo:
        player.boostTimer = math.max(player.boostTimer, 3.0);
        _triggerBanner('🍄 ¡Turbo Cohete activado!');
        break;
      case PowerUpType.star:
        player.starTimer = 5.5;
        player.boostTimer = math.max(player.boostTimer, 5.5);
        _triggerBanner('⭐ ¡Estrella Arcoíris invencible!');
        break;
      case PowerUpType.snowball:
        final ahead = _competitors
            .where((c) => !c.isPlayer && c.distanceMeters >= player.distanceMeters)
            .toList()
          ..sort((a, b) => a.distanceMeters.compareTo(b.distanceMeters));
        if (ahead.isNotEmpty) {
          ahead.first.slowTimer = 2.6;
          _triggerBanner('❄️ ¡Bola golpeó a ${ahead.first.racer.name}!');
        } else {
          _triggerBanner('❄️ ¡Bola de nieve lanzada!');
        }
        break;
      case PowerUpType.trap:
        final behind = _competitors.where((c) => !c.isPlayer && c.distanceMeters < player.distanceMeters);
        for (final r in behind.take(1)) {
          r.slowTimer = 2.4;
        }
        _triggerBanner('🍌 ¡Trampa helada soltada atrás!');
        break;
      case PowerUpType.lightning:
        for (final c in _competitors) {
          if (!c.isPlayer) c.slowTimer = 3.5;
        }
        _triggerBanner('⚡ ¡Rayo Congelante a todos los rivales!');
        break;
    }
  }

  void _onTick(Duration elapsed) {
    final dt = (_lastTick == Duration.zero)
        ? 0.016
        : ((elapsed - _lastTick).inMicroseconds / 1e6).clamp(0.001, 0.05);
    _lastTick = elapsed;

    _snowPhase += dt;

    if (_hazardBannerUntil != null && DateTime.now().isAfter(_hazardBannerUntil!)) {
      _hazardBanner = null;
      _hazardBannerUntil = null;
    }

    if (!_isRacing || _showStartMenu) {
      if (mounted) setState(() {});
      return;
    }

    final dtMs = (dt * 1000).round();
    _elapsedMs += dtMs;
    _totalRaceMs += dtMs;

    final track = widget.selectedTrack;
    final player = _playerState;

    _itemPickupCooldown = math.max(0.0, _itemPickupCooldown - dt);
    player.invulnTimer = math.max(0.0, player.invulnTimer - dt);
    player.boostTimer = math.max(0.0, player.boostTimer - dt);
    player.starTimer = math.max(0.0, player.starTimer - dt);
    player.bumpShake = math.max(0.0, player.bumpShake - dt * 1.9);

    final throttle = _joystickVector.dy;
    final steer = _joystickVector.dx;
    final boostAdd = player.boostTimer > 0 ? 18.0 : (player.starTimer > 0 ? 14.0 : 0.0);

    final targetSpeed = (30.0 + throttle * 24.0 + boostAdd).clamp(10.0, 68.0);
    player.speedMps += (targetSpeed - player.speedMps) * (dt * 3.2);

    final curvePush = track.curvatureAt(player.distanceMeters) * 0.22;
    player.lateralOffset =
        (player.lateralOffset + (steer * 1.65 - curvePush * 0.40) * dt)
            .clamp(-1.05, 1.05);

    final offTrackPenalty = player.lateralOffset.abs() > 0.88 ? 0.72 : 1.0;
    player.distanceMeters += player.speedMps * offTrackPenalty * dt;

    // Física vertical de salto por rampa
    if (player.jumpHeight > 0 || player.verticalVel != 0) {
      player.jumpHeight += player.verticalVel * dt;
      player.verticalVel -= 18.0 * dt;
      if (player.jumpHeight <= 0) {
        player.jumpHeight = 0;
        player.verticalVel = 0;
      }
    }
    _checkHazards(player, track);

    for (final c in _competitors) {
      if (c.isPlayer) continue;
      c.slowTimer = math.max(0.0, c.slowTimer - dt);
      final slowFactor = c.slowTimer > 0 ? 0.50 : 1.0;
      final wave = math.sin(_snowPhase * 1.4 + c.racer.laneBias * 5.0);
      c.speedMps = (40.0 * c.racer.baseSpeedFactor + wave * 3.5) * slowFactor;
      c.distanceMeters += c.speedMps * dt;
      c.lateralOffset = (c.racer.laneBias + wave * 0.18).clamp(-0.85, 0.85);
    }

    if (player.distanceMeters >= track.lengthMeters) {
      final lapTimeMs = _elapsedMs;
      player.distanceMeters -= track.lengthMeters;
      _elapsedMs = 0;
      final prevBest = _bestLapByDriver[_selectedRacer.id];
      if (prevBest == null || lapTimeMs < prevBest) {
        _bestLapByDriver[_selectedRacer.id] = lapTimeMs;
      }
      unawaited(_saveLapLocally(lapTimeMs, autoCompleted: true));

      if (_currentLap >= _totalLaps) {
        // Fin de la 3ra vuelta: detener carrera y mostrar tabla de posiciones de los 6 competidores
        _isRacing = false;
        _raceFinished = true;
      } else {
        _currentLap++;
        _triggerBanner(
          _currentLap == _totalLaps
              ? '🔥 ¡ÚLTIMA VUELTA ($_currentLap/$_totalLaps)!'
              : '🏁 Vuelta $_currentLap/$_totalLaps',
        );
      }
    }

    if (mounted) setState(() {});
  }

  Future<void> _refreshPendingCount() async {
    final count = await LocalDatabase.instance.countPendingLaps();
    if (mounted) {
      setState(() => _pendingCount = count);
    }
  }

  void _startRaceFromMenu() {
    setState(() {
      _showStartMenu = false;
      _raceFinished = false;
      _currentLap = 1;
      _bestLapByDriver.clear();
      _initCompetitors();
      _isRacing = true;
      _elapsedMs = 0;
      _totalRaceMs = 0;
    });
  }

  Widget _buildFinishStandingsOverlay() {
    const f1Pts = [25, 18, 15, 12, 10, 8];
    const medals = ['🥇', '🥈', '🥉', '#4', '#5', '#6'];
    final ranked = List<SledCompetitorState>.from(_competitors)
      ..sort((a, b) => b.distanceMeters.compareTo(a.distanceMeters));

    return Positioned.fill(
      child: Container(
        color: Colors.black.withValues(alpha: 0.82),
        padding: const EdgeInsets.all(16),
        child: Center(
          child: Card(
            color: const Color(0xFF0F172A),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: const BorderSide(color: Colors.amberAccent, width: 2),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    '🏆 ¡CARRERA FINALIZADA! (3/3 VUELTAS)',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                      color: Colors.amberAccent,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${widget.selectedTrack.name} • Total: ${formatLapMs(_totalRaceMs)}',
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  ...List.generate(ranked.length, (i) {
                    final c = ranked[i];
                    final isPlayer = c.isPlayer;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                      decoration: BoxDecoration(
                        color: isPlayer
                            ? Colors.blue.withValues(alpha: 0.30)
                            : const Color(0xFF1E293B),
                        borderRadius: BorderRadius.circular(10),
                        border: isPlayer ? Border.all(color: Colors.lightBlueAccent) : null,
                      ),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 30,
                            child: Text(medals[i], style: const TextStyle(fontWeight: FontWeight.bold)),
                          ),
                          CircleAvatar(radius: 6, backgroundColor: c.racer.bodyColor),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${c.racer.name}${isPlayer ? " (Tú)" : ""}',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                            ),
                          ),
                          Text(
                            '+${f1Pts[i]} pts',
                            style: const TextStyle(
                              color: Colors.amberAccent,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _startRaceFromMenu,
                          icon: const Icon(Icons.replay),
                          label: const Text('Revancha'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => setState(() {
                            _raceFinished = false;
                            _showStartMenu = true;
                          }),
                          icon: const Icon(Icons.home),
                          label: const Text('Menú'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _handleStartOrRegisterButton() async {
    if (!_isRacing) {
      setState(() {
        _isRacing = true;
        _elapsedMs = 0;
        _playerState.distanceMeters = 0.0;
      });
      return;
    }

    final recordedMs = _elapsedMs;
    setState(() {
      _isRacing = false;
      _elapsedMs = 0;
      _playerState.distanceMeters = 0.0;
    });
    await _saveLapLocally(recordedMs, autoCompleted: false);
  }

  Future<void> _saveLapLocally(int lapMs, {required bool autoCompleted}) async {
    final now = DateTime.now().toUtc();
    final record = LapRecord(
      id: _uuid.v4(),
      driverId: _selectedRacer.id,
      driverName: _selectedRacer.name,
      trackId: widget.selectedTrack.id,
      lapMs: lapMs,
      recordedAt: now,
      updatedAt: now,
      syncStatus: 'pending',
    );

    await LocalDatabase.instance.insertLocalLap(record);
    await _refreshPendingCount();
    widget.onLapSaved();

    if (!mounted) return;
    final warning = lapMs < 40000
        ? ' (⚠️ < 40000 ms: el backend la rechazará al sincronizar)'
        : '';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(
          '${autoCompleted ? "🏁 Meta cruzada" : "⏱️ Vuelta registrada"}: '
          '${formatLapMs(lapMs)} ($lapMs ms) • SQLite [pending]$warning',
        ),
      ),
    );
  }

  Widget _buildStartMenu(BuildContext context) {
    final track = widget.selectedTrack;
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        const Text(
          '🛷 Menú de Inicio',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 4),
        const Text(
          'Elige tu piloto de Blender y un circuito con forma y complicaciones únicas.',
          style: TextStyle(color: Colors.white70, fontSize: 13),
        ),
        const SizedBox(height: 14),

        // Vista previa 3D en vivo del personaje seleccionado (modelo .glb de Blender)
        Container(
          height: 210,
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: const RadialGradient(
              colors: [Color(0xFF1E3A8A), Color(0xFF0F172A)],
            ),
            border: Border.all(color: _selectedRacer.accentColor, width: 2),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Stack(
              children: [
                ModelViewer(
                  key: ValueKey(_selectedRacer.id),
                  backgroundColor: Colors.transparent,
                  src: _selectedRacer.glbAssetPath,
                  alt: 'Modelo 3D de ${_selectedRacer.name}',
                  ar: false,
                  autoRotate: true,
                  cameraControls: true,
                ),
                Positioned(
                  left: 12,
                  bottom: 10,
                  right: 12,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _selectedRacer.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 15,
                          shadows: [Shadow(color: Colors.black, blurRadius: 6)],
                        ),
                      ),
                      Text(
                        _selectedRacer.headgearLabel,
                        style: const TextStyle(
                          color: Colors.amberAccent,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),

        // 1. Selector de Piloto (6 tarjetas)
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              '1. ELIGE TU PILOTO (6)',
              style: TextStyle(
                color: Colors.lightBlueAccent,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
            TextButton.icon(
              onPressed: () {
                showDialog<void>(
                  context: context,
                  builder: (_) => SledGlbPreviewDialog(racer: _selectedRacer),
                );
              },
              icon: const Icon(Icons.view_in_ar, size: 18),
              label: const Text('Ver trineo 3D (.glb)'),
            ),
          ],
        ),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: kRacers.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 2.3,
          ),
          itemBuilder: (_, idx) {
            final r = kRacers[idx];
            final selected = r.id == _selectedRacer.id;
            return InkWell(
              onTap: () => setState(() {
                _selectedRacer = r;
                _initCompetitors();
              }),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: selected
                      ? r.bodyColor.withValues(alpha: 0.28)
                      : const Color(0xFF1E293B),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: selected ? r.accentColor : Colors.white12,
                    width: selected ? 2.2 : 1,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(radius: 7, backgroundColor: r.bodyColor),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            r.name,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      r.headgearLabel,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white70, fontSize: 11),
                    ),
                  ],
                ),
              ),
            );
          },
        ),

        const SizedBox(height: 16),
        const Text(
          '2. ELIGE EL CIRCUITO (5 FORMAS DISTINTAS)',
          style: TextStyle(
            color: Colors.amberAccent,
            fontWeight: FontWeight.bold,
            fontSize: 12,
          ),
        ),
        const SizedBox(height: 8),

        // 2. Selector de Circuito (5 tarjetas con silueta real + complicaciones)
        ...kTracks.map((t) {
          final selected = t.id == track.id;
          final jumps = t.countHazards(HazardType.jump);
          final bumps = t.countHazards(HazardType.bump);
          final obs = t.countHazards(HazardType.obstacle);

          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: InkWell(
              onTap: () => widget.onTrackChanged(t),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: selected
                      ? Colors.amber.withValues(alpha: 0.16)
                      : const Color(0xFF1E293B),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: selected ? Colors.amberAccent : Colors.white12,
                    width: selected ? 2.2 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 64,
                      height: 48,
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0B1120),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: CustomPaint(
                        painter: TrackSilhouettePainter(
                          track: t,
                          strokeColor: selected ? Colors.amberAccent : Colors.lightBlueAccent,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${t.name} (${t.difficulty})',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                          Text(
                            t.shapeLabel,
                            style: const TextStyle(color: Colors.white70, fontSize: 11),
                          ),
                          Text(
                            '🟨 $jumps saltos • ⬛ $bumps baches • 🧱 $obs obstáculos',
                            style: const TextStyle(color: Colors.amberAccent, fontSize: 10),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),

        const SizedBox(height: 12),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 15),
            backgroundColor: Colors.green.shade600,
          ),
          onPressed: _startRaceFromMenu,
          icon: const Icon(Icons.flag_rounded),
          label: Text(
            '🏁 ¡INICIAR CARRERA! (${_selectedRacer.name.split(" ").first})',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_showStartMenu) {
      return _buildStartMenu(context);
    }

    final track = widget.selectedTrack;
    final player = _playerState;
    final progress = (player.distanceMeters / track.lengthMeters).clamp(0.0, 1.0);
    final kmh = (player.speedMps * 3.6).round();
    final rank = _computePlayerRank();

    return Column(
      children: [
        // Barra compacta en carrera con botón para volver al Menú de Inicio
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          color: const Color(0xFF0F172A),
          child: Row(
            children: [
              OutlinedButton.icon(
                onPressed: () => setState(() {
                  _isRacing = false;
                  _showStartMenu = true;
                }),
                icon: const Icon(Icons.home, size: 16),
                label: const Text('Menú'),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${_selectedRacer.name} • ${track.name}',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
              ),
              IconButton(
                tooltip: 'Ver modelo 3D (.glb)',
                onPressed: () {
                  showDialog<void>(
                    context: context,
                    builder: (_) => SledGlbPreviewDialog(racer: _selectedRacer),
                  );
                },
                icon: const Icon(Icons.view_in_ar, color: Colors.lightBlueAccent),
              ),
            ],
          ),
        ),

        // Viewport 3D + HUD + Joystick
        Expanded(
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: Sled3DTrackPainter(
                    track: track,
                    player: player,
                    competitors: _competitors,
                    steerAngle: _joystickVector.dx,
                    snowPhase: _snowPhase,
                  ),
                ),
              ),
              Positioned(
                top: 10,
                left: 12,
                right: 12,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _HudPill(
                      label: 'VUELTA $_currentLap/$_totalLaps',
                      value: '${formatLapMs(_elapsedMs)} ($_elapsedMs ms)',
                      accent: Colors.amberAccent,
                    ),
                    _HudPill(
                      label: 'POS / VEL',
                      value: '#$rank/6 • $kmh km/h',
                      accent: Colors.cyanAccent,
                    ),
                  ],
                ),
              ),
              if (_hazardBanner != null)
                Positioned(
                  top: 68,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.black87,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.amberAccent),
                      ),
                      child: Text(
                        _hazardBanner!,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ),
              Positioned(
                top: 56,
                left: 12,
                right: 12,
                child: Row(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 7,
                          backgroundColor: Colors.black45,
                          valueColor: AlwaysStoppedAnimation(_selectedRacer.accentColor),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        'Pendientes: $_pendingCount',
                        style: const TextStyle(
                          color: Colors.orangeAccent,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Positioned(
                left: 18,
                bottom: 18,
                child: VirtualJoystick(
                  size: 124,
                  accentColor: _selectedRacer.accentColor,
                  onChanged: (vec) => _joystickVector = vec,
                ),
              ),
              if (_heldPower != null)
                Positioned(
                  left: 156,
                  bottom: 42,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.purpleAccent.shade700,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    ),
                    onPressed: _useHeldPower,
                    icon: Text(_heldPower!.icon, style: const TextStyle(fontSize: 18)),
                    label: Text('USAR ${_heldPower!.label}'),
                  ),
                ),
              Positioned(
                right: 14,
                bottom: 20,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.black54,
                        foregroundColor: Colors.amberAccent,
                        side: const BorderSide(color: Colors.amberAccent),
                      ),
                      onPressed: () {
                        final simulatedMs = 44000 + math.Random().nextInt(14000);
                        _saveLapLocally(simulatedMs, autoCompleted: false);
                      },
                      icon: const Icon(Icons.bolt, size: 16),
                      label: const Text('Demo ≥40s'),
                    ),
                    const SizedBox(height: 6),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.black54,
                        foregroundColor: Colors.redAccent,
                        side: const BorderSide(color: Colors.redAccent),
                      ),
                      onPressed: () => _saveLapLocally(15000, autoCompleted: false),
                      icon: const Icon(Icons.warning_amber, size: 16),
                      label: const Text('Demo <40s'),
                    ),
                  ],
                ),
              ),
              if (_raceFinished) _buildFinishStandingsOverlay(),
            ],
          ),
        ),

        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          color: const Color(0xFF0F172A),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              backgroundColor: _isRacing ? Colors.green.shade600 : _selectedRacer.bodyColor,
            ),
            onPressed: _handleStartOrRegisterButton,
            icon: Icon(_isRacing ? Icons.flag_rounded : Icons.play_arrow_rounded),
            label: Text(
              _isRacing
                  ? 'Registrar vuelta ahora (${formatLapMs(_elapsedMs)})'
                  : 'Iniciar / Registrar vuelta',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
        ),
      ],
    );
  }
}

class _HudPill extends StatelessWidget {
  const _HudPill({
    required this.label,
    required this.value,
    required this.accent,
  });

  final String label;
  final String value;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.62),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.55)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(color: accent, fontSize: 10, fontWeight: FontWeight.bold),
          ),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.w700,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
