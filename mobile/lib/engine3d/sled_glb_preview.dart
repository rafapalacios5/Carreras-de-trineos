import 'package:flutter/material.dart';
import 'package:model_viewer_plus/model_viewer_plus.dart';

import '../models/racer.dart';

/// Diálogo interactivo que carga el archivo `.glb` real exportado desde Blender
/// (`assets/models/sled_0X_*.glb`) para inspeccionar en 3D cualquiera de los 6 competidores.
class SledGlbPreviewDialog extends StatelessWidget {
  const SledGlbPreviewDialog({super.key, required this.racer});

  final Racer racer;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: const Color(0xFF101828),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: SizedBox(
        width: 380,
        height: 440,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: racer.bodyColor,
                    radius: 14,
                    child: Icon(Icons.downhill_skiing, size: 16, color: racer.accentColor),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          racer.name,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                        Text(
                          '${racer.nickname} • ${racer.headgearLabel}',
                          style: const TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white70),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(20)),
                child: ModelViewer(
                  backgroundColor: const Color(0xFF182438),
                  src: racer.glbAssetPath,
                  alt: 'Modelo 3D de ${racer.name}',
                  ar: false,
                  autoRotate: true,
                  cameraControls: true,
                  disableZoom: false,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
