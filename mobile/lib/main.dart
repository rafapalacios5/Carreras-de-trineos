import 'package:flutter/material.dart';

import 'data/sync_service.dart';
import 'models/track.dart';
import 'screens/leaderboard_screen.dart';
import 'screens/privacy_policy_screen.dart';
import 'screens/race_simulation_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const CarrerasTrineosApp());
}

class CarrerasTrineosApp extends StatelessWidget {
  const CarrerasTrineosApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Carreras de Trineos',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF1F6FEB),
        brightness: Brightness.dark,
      ),
      home: const _HomeShell(),
    );
  }
}

class _HomeShell extends StatefulWidget {
  const _HomeShell();

  @override
  State<_HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<_HomeShell> {
  int _tabIndex = 0;
  int _refreshSignal = 0;
  RaceTrack _selectedTrack = kTracks.first;
  final SyncService _syncService = SyncService();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('🛷 Carreras de Trineos'),
        centerTitle: false,
        backgroundColor: const Color(0xFF0B1120),
        actions: [
          IconButton(
            tooltip: 'Política de Privacidad y Datos',
            icon: const Icon(Icons.privacy_tip_outlined),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => PrivacyPolicyScreen(
                    onDataCleared: () => setState(() => _refreshSignal++),
                  ),
                ),
              );
            },
          ),
        ],
      ),
      body: IndexedStack(
        index: _tabIndex,
        children: [
          RaceSimulationScreen(
            selectedTrack: _selectedTrack,
            onTrackChanged: (t) => setState(() => _selectedTrack = t),
            onLapSaved: () => setState(() => _refreshSignal++),
          ),
          LeaderboardScreen(
            selectedTrack: _selectedTrack,
            onTrackChanged: (t) => setState(() => _selectedTrack = t),
            syncService: _syncService,
            refreshSignal: _refreshSignal,
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (idx) => setState(() => _tabIndex = idx),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.sports_esports_outlined),
            selectedIcon: Icon(Icons.sports_esports),
            label: 'Simulador 3D',
          ),
          NavigationDestination(
            icon: Icon(Icons.leaderboard_outlined),
            selectedIcon: Icon(Icons.leaderboard),
            label: 'Leaderboard',
          ),
        ],
      ),
    );
  }
}
