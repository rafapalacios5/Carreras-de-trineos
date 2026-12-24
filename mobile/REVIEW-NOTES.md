# Notes for App Review — Carreras de Trineos 3D (1.0.0)

## 1. Propósito de la aplicación
Juego de carreras 3D arcade en pistas invernales (3 vueltas, 6 pilotos, 5 circuitos, joystick táctil y bloques de poder) con telemetría de tiempos en milisegundos y arquitectura Offline-First sobre SQLite local.

## 2. Cuenta de prueba
No se requiere inicio de sesión ni creación de cuenta. La aplicación es 100% utilizable desde el primer segundo tanto en línea como en modo avión.

## 3. Cómo probar las funcionalidades clave
1. **Menú de inicio:** elige cualquiera de los 6 pilotos (con vista previa 3D interactiva) y uno de los 5 circuitos, luego pulsa **¡Iniciar Carrera!**.
2. **Juego offline y joystick:** conduce usando el joystick inferior izquierdo, toma rampas de salto, esquiva obstáculos/baches y atraviesa los bloques `?` para usar poderes.
3. **Leaderboard Offline-First:** abre la pestaña **Leaderboard** para ver las vueltas registradas localmente en SQLite con puntos estilo campeonato y pulsa **Sincronizar** (requiere backend HTTPS público en producción).
4. **Privacidad:** pulsa el ícono de escudo en la barra superior para consultar la Política de Privacidad y borrar los tiempos locales en cualquier momento.

## 4. Privacidad y cumplimiento
- Sin recolección de datos personales (`NSPrivacyCollectedDataTypes = []`), sin rastreo (`NSPrivacyTracking = false`), sin anuncios ni compras dentro de la app.
- Clasificación por edad sugerida: **4+ / Everyone (PEGI 3)** — sin violencia realista, sin apuestas, sin chat ni contenido generado por usuarios.
