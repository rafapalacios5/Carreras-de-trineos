import 'package:flutter/material.dart';

/// Catálogo de los 6 competidores de "Carreras de Trineos".
///
/// Todos comparten el mismo chasis base de trineo diseñado en Blender
/// (`assets_blender/carreras_de_trineos.blend`), cambiando colores de carrocería,
/// acentos y el diseño/accesorio único de cada piloto.
class Racer {
  const Racer({
    required this.id,
    required this.name,
    required this.nickname,
    required this.headgearLabel,
    required this.bodyColor,
    required this.accentColor,
    required this.suitColor,
    required this.hatColor,
    required this.glbAssetPath,
    required this.baseSpeedFactor,
    required this.laneBias,
  });

  final String id;
  final String name;
  final String nickname;
  final String headgearLabel;
  final Color bodyColor;
  final Color accentColor;
  final Color suitColor;
  final Color hatColor;
  final String glbAssetPath;
  final double baseSpeedFactor;
  final double laneBias;
}

const List<Racer> kRacers = [
  Racer(
    id: 'mateo_red',
    name: 'Mateo Blitz',
    nickname: 'Rojo Clásico',
    headgearLabel: 'Gorra roja y bigote',
    bodyColor: Color(0xFFDB1414),
    accentColor: Color(0xFFFAD11F),
    suitColor: Color(0xFF1A40C7),
    hatColor: Color(0xFFE01212),
    glbAssetPath: 'assets/models/sled_01_mateo_red.glb',
    baseSpeedFactor: 1.00,
    laneBias: -0.45,
  ),
  Racer(
    id: 'lucas_green',
    name: 'Lucas Drift',
    nickname: 'Verde Esmeralda',
    headgearLabel: 'Gorra alta y gafas',
    bodyColor: Color(0xFF0F9E38),
    accentColor: Color(0xFFEBF2FA),
    suitColor: Color(0xFF142973),
    hatColor: Color(0xFF0FA638),
    glbAssetPath: 'assets/models/sled_02_lucas_green.glb',
    baseSpeedFactor: 0.99,
    laneBias: 0.45,
  ),
  Racer(
    id: 'sofia_pink',
    name: 'Sofía Frost',
    nickname: 'Rosa Corona',
    headgearLabel: 'Corona dorada',
    bodyColor: Color(0xFFF2529E),
    accentColor: Color(0xFFFAD12E),
    suitColor: Color(0xFFF56BAD),
    hatColor: Color(0xFFFAC71F),
    glbAssetPath: 'assets/models/sled_03_sofia_pink.glb',
    baseSpeedFactor: 1.01,
    laneBias: -0.20,
  ),
  Racer(
    id: 'tobi_blue',
    name: 'Tobi Turbo',
    nickname: 'Azul Glacial',
    headgearLabel: 'Casco champiñón',
    bodyColor: Color(0xFF1461EB),
    accentColor: Color(0xFF26E0F5),
    suitColor: Color(0xFFF5F5FA),
    hatColor: Color(0xFFFAFAFF),
    glbAssetPath: 'assets/models/sled_04_tobi_blue.glb',
    baseSpeedFactor: 0.98,
    laneBias: 0.20,
  ),
  Racer(
    id: 'bruno_yellow',
    name: 'Bruno Nitro',
    nickname: 'Oro Relámpago',
    headgearLabel: 'Casco vikingo con visor',
    bodyColor: Color(0xFFF5BD0D),
    accentColor: Color(0xFF6B1FAD),
    suitColor: Color(0xFF6B1FAD),
    hatColor: Color(0xFFF5BD0D),
    glbAssetPath: 'assets/models/sled_05_bruno_yellow.glb',
    baseSpeedFactor: 0.97,
    laneBias: -0.60,
  ),
  Racer(
    id: 'valeria_purple',
    name: 'Valeria Shadow',
    nickname: 'Violeta Neón',
    headgearLabel: 'Casco aero con cresta neón',
    bodyColor: Color(0xFF611ABD),
    accentColor: Color(0xFF8CF51F),
    suitColor: Color(0xFF241F38),
    hatColor: Color(0xFF47148F),
    glbAssetPath: 'assets/models/sled_06_valeria_purple.glb',
    baseSpeedFactor: 1.02,
    laneBias: 0.60,
  ),
];

Racer findRacerById(String driverId) {
  return kRacers.firstWhere(
    (r) => r.id == driverId,
    orElse: () => kRacers.first,
  );
}
