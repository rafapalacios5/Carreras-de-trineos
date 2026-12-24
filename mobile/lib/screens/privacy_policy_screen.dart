import 'package:flutter/material.dart';

import '../data/local_db.dart';

/// Pantalla integrada de Política de Privacidad y Control de Datos Locales
/// (cumplimiento Apple App Store 5.1.1 y Google Play User Data Policy).
class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key, required this.onDataCleared});

  static const String privacyPolicyUrl =
      'https://github.com/rafapalacios5/Carreras-de-trineos/blob/main/PRIVACY_POLICY.md';

  final VoidCallback onDataCleared;

  Future<void> _confirmClearLocalData(BuildContext context) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Borrar datos locales'),
        content: const Text(
          'Se eliminarán todas las vueltas y la caché del Leaderboard guardadas en SQLite en este dispositivo.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Borrar todo'),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await LocalDatabase.instance.clearAllLocalData();
      onDataCleared();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Datos locales eliminados correctamente.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Privacidad y Datos'),
        backgroundColor: const Color(0xFF0B1120),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Política de Privacidad — Carreras de Trineos',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          const Text(
            '• Sin cuentas ni datos personales: no solicitamos nombre real, correo electrónico, teléfono, ubicación GPS, cámara ni micrófono.\n'
            '• Sin rastreo ni publicidad: no utilizamos SDKs de anuncios ni seguimiento entre aplicaciones.\n'
            '• Almacenamiento local Offline-First: tus tiempos de vuelta en milisegundos se guardan en SQLite dentro de tu dispositivo con un identificador aleatorio UUID v4.\n'
            '• Sincronización opcional: al pulsar "Sincronizar", solo se envían el UUID, piloto ficticio seleccionado, circuito y tiempo de vuelta para calcular la clasificación con puntos F1.\n'
            '• Política pública: https://github.com/rafapalacios5/Carreras-de-trineos/blob/main/PRIVACY_POLICY.md',
            style: TextStyle(height: 1.5, color: Colors.white70),
          ),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.redAccent,
              side: const BorderSide(color: Colors.redAccent),
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
            onPressed: () => _confirmClearLocalData(context),
            icon: const Icon(Icons.delete_outline),
            label: const Text('Borrar mis tiempos locales (SQLite)'),
          ),
        ],
      ),
    );
  }
}
