# 🛷 Carreras de Trineos — Grand Prix Navideño 3D

**Carreras de Trineos** es un proyecto completo de juego de carreras y telemetría estilo **Mario Kart**, diseñado sobre una **arquitectura estricta de 3 capas en Rust** (con PostgreSQL en Docker Compose), integrado con una **app móvil Flutter Offline-First**, un **simulador 3D interactivo en vivo con modelos reales de Blender (`.glb`)** y **animaciones 3D en Blender**.

> Ver [arquitectura.md](./arquitectura.md) para los diagramas Mermaid detallados (3 capas, flujo offline-first, validación anti-trampas, idempotencia y modelo ER).

---

## ✨ Resumen de Todo lo que Incluye el Proyecto

- **🎨 Activos 3D y Animación en Blender (`assets_blender/`)**:
  - Chasis base de trineo de carreras estilizado (esquís curvos, alerón, propulsores turbo, volante y asiento) y **6 competidores** variando pilotos y colores, exportados en `.glb` hacia `mobile/assets/models/`.
  - Escena animada de carrera en pista 3D (`carreras_de_trineos_animado.blend`) con cámara de persecución.
- **🎮 Simulador 3D Interactivo + Menú de Inicio (`web_3d_simulator/` y `mobile/`)**:
  - **Menú de inicio estilo Mario Kart** para seleccionar entre los **6 competidores** y los **5 circuitos** (con silueta real de cada pista y resumen de obstáculos).
  - **5 circuitos con formas 3D distintas y ambientación navideña propia**: óvalo alpino, "S" doble en aldea navideña, **figura en "8" con puente elevado** sobre volcán, triángulo glaciar de cristal y estrella nocturna bajo aurora boreal.
  - **Carrera oficial de 3 vueltas** con conteo regresivo (`3... 2... 1... ¡YA!`), minimapa en vivo y **tabla final de posiciones** de los 6 competidores con puntos estilo F1 (`25, 18, 15, 12, 10, 8`).
  - **Complicaciones proporcionales en pista**: rampas de salto parabólico con turbo (`jump`), baches con sacudida y freno (`bump`) y obstáculos esquivables por carril (`obstacle`).
  - **Bloques de poderes `?` arcoíris** en filas a lo largo de la pista con ruleta y **5 poderes**: 🍄 Turbo Cohete, ❄️ Bola de Nieve Teledirigida, 🍌 Trampa Helada, ⭐ Estrella Arcoíris invencible y ⚡ Rayo Congelante.
  - **Joystick virtual** (táctil/ratón y teclado `WASD`/flechas + `Espacio` para lanzar poderes).
- **⚙️ Backend Rust en 3 Capas Estrictas (`backend/`) + Docker Compose**:
  - **`presentation/`** (`axum`): endpoints `POST /laps`, `POST /sync/batch`, `GET /leaderboard?track_id=...&updated_after=...` y `GET /health`.
  - **`business/`** (dominio puro — **prohibido importar `axum` ni `sqlx`**): `RaceService`, trait `RaceRepository`, regla anti-trampas `lap_ms >= 40000 ms`, idempotencia por `UUID`, cálculo de puntos F1 (`25, 18, 15, 12, 10, 8, 6, 4, 2, 1`) y **6 pruebas unitarias en memoria** (`cargo test` sin levantar PostgreSQL).
  - **`persistence/`** (`sqlx`): `PgRaceRepository` sobre PostgreSQL 16 con migración automática.
- **📱 App Móvil Flutter Offline-First (`mobile/`)**:
  - Persistencia inmediata en **SQLite (`sqflite`)** con `UUID v4` y `sync_status = 'pending'` incluso en modo avión.
  - Leaderboard que lee **siempre primero de SQLite local** y botón **Sincronizar** que sube lotes a `POST /sync/batch` y descarga cambios incrementales desde `GET /leaderboard?updated_after=...`.

---

## 📁 Árbol de Carpetas

```text
Carreras-de-trineos/
├── Cargo.toml                                # Workspace Rust
├── docker-compose.yml                        # PostgreSQL 16 + Backend Rust (puerto 8080)
├── .env.example                              # Variables de entorno de ejemplo
├── prompt.md                                 # Enunciado original del proyecto
├── README.md                                 # Explicación general, uso y guion de demo
├── arquitectura.md                           # Documentación arquitectónica con Mermaid
├── assets_blender/
│   ├── build_sled_racers.py                  # Generador Blender (trineo base + 6 pilotos + export .glb)
│   ├── animate_sled_race.py                  # Generador de pista 3D y animación de carrera
│   ├── carreras_de_trineos.blend             # Escena showcase de los 6 trineos
│   ├── carreras_de_trineos_animado.blend     # Escena animada de carrera (240 frames @ 30 fps)
│   ├── preview_lineup.png                    # Render de los 6 competidores
│   └── preview_race_animation.png            # Captura de la animación en pista
├── web_3d_simulator/
│   └── index.html                            # Simulador 3D Three.js con los 6 .glb reales + Sync Rust
├── backend/                                  # Backend Rust en 3 capas estrictas
│   ├── Cargo.toml
│   ├── Dockerfile                            # Build multi-stage para Docker Compose
│   ├── migrations/
│   │   └── 001_init.sql                      # Esquema PostgreSQL (tabla laps + índices)
│   └── src/
│       ├── lib.rs
│       ├── main.rs                           # Inyección de dependencias (persistence -> business -> presentation)
│       ├── presentation/                     # Capa 1: HTTP / Axum / DTOs
│       │   ├── mod.rs
│       │   ├── dto.rs
│       │   ├── error.rs
│       │   ├── handlers.rs
│       │   └── routes.rs
│       ├── business/                         # Capa 2: Dominio puro (SIN axum ni sqlx)
│       │   ├── mod.rs
│       │   ├── models.rs
│       │   ├── repository.rs
│       │   ├── service.rs
│       │   └── tests.rs                      # 6 pruebas unitarias con InMemoryRaceRepository
│       └── persistence/                      # Capa 3: PostgreSQL / sqlx
│           ├── mod.rs
│           └── pg_repository.rs
└── mobile/                                   # App Móvil Flutter Offline-First (solo frontend)
    ├── pubspec.yaml                          # sqflite, http, uuid, model_viewer_plus
    ├── analysis_options.yaml
    ├── assets/
    │   └── models/                           # 6 modelos .glb exportados desde Blender
    │       ├── sled_01_mateo_red.glb
    │       ├── sled_02_lucas_green.glb
    │       ├── sled_03_sofia_pink.glb
    │       ├── sled_04_tobi_blue.glb
    │       ├── sled_05_bruno_yellow.glb
    │       └── sled_06_valeria_purple.glb
    └── lib/
        ├── main.dart
        ├── models/
        │   ├── racer.dart                    # 6 competidores + rutas .glb
        │   ├── track.dart                    # 5 circuitos con formas, obstáculos y poderes
        │   ├── lap_record.dart               # Modelo SQLite local (UUID + sync_status)
        │   └── leaderboard_entry.dart        # Clasificación + puntos F1 locales
        ├── data/
        │   ├── local_db.dart                 # SQLite offline-first (sqflite)
        │   └── sync_service.dart             # POST /sync/batch + GET /leaderboard?updated_after=...
        ├── engine3d/
        │   ├── sled_3d_engine.dart           # Motor 3D 60 FPS con paisajes navideños y bloques ?
        │   ├── virtual_joystick.dart         # Joystick virtual analógico
        │   └── sled_glb_preview.dart         # Visor 3D de los .glb de Blender
        └── screens/
            ├── race_simulation_screen.dart   # Menú de inicio, 3 vueltas, podio final, poderes y joystick
            └── leaderboard_screen.dart       # Leaderboard local-first + botón Sincronizar
```

---

## 🏎️ Competidores, Circuitos y Poderes

### 6 Competidores (mismo trineo base diseñado en Blender, distintos pilotos y colores)

| # | ID | Piloto | Colores del Trineo | Accesorio del Piloto | Modelo 3D (`.glb`) |
|---|---|---|---|---|---|
| 1 | `mateo_red` | **Mateo Blitz** | Rojo / Dorado | Gorra roja clásica y bigote | `sled_01_mateo_red.glb` |
| 2 | `lucas_green` | **Lucas Drift** | Verde / Blanco | Gorra alta y gafas de ventisca | `sled_02_lucas_green.glb` |
| 3 | `sofia_pink` | **Sofía Frost** | Rosa / Oro | Melena rubia y corona dorada | `sled_03_sofia_pink.glb` |
| 4 | `tobi_blue` | **Tobi Turbo** | Azul / Cian | Casco champiñón con manchas | `sled_04_tobi_blue.glb` |
| 5 | `bruno_yellow` | **Bruno Nitro** | Amarillo / Morado | Casco vikingo con visor | `sled_05_bruno_yellow.glb` |
| 6 | `valeria_purple` | **Valeria Shadow** | Morado / Neón Lima | Casco aero con cresta neón | `sled_06_valeria_purple.glb` |

### 5 Circuitos de Carrera (formas y fondos navideños únicos)

| # | ID | Circuito | Forma 3D | Ambientación Navideña |
|---|---|---|---|---|
| 1 | `glaciar_alpino` | **1. Glaciar Alpino** | Óvalo alpino clásico con horquilla ancha | Cielo soleado, árboles con estrella, bastones y cabañas |
| 2 | `bosque_nevado` | **2. Bosque Nevado** | Circuito técnico en **"S" doble** | Aldea navideña con cabañas iluminadas y muñecos de nieve |
| 3 | `volcan_helado` | **3. Volcán Helado** | **Figura en "8" con puente elevado** | Atardecer navideño cálido y cumbres volcánicas nevadas |
| 4 | `canyon_cristal` | **4. Cañón de Cristal** | **Triángulo angular** con pendientes fuertes | Agujas de hielo glacial, cristales y regalos escarchados |
| 5 | `aurora_turbo` | **5. Pista Aurora Turbo** | **Estrella Gran Premio** nocturna | Nochebuena con estrellas, luna llena y auroras boreales |

### 5 Poderes de los Bloques `?` Arcoíris

- **🍄 Turbo Cohete**: impulso fuerte de velocidad por 3 s.
- **❄️ Bola de Nieve Teledirigida**: proyectil 3D que persigue y golpea al rival delante de ti.
- **🍌 Trampa Helada**: se suelta detrás del trineo para hacer girar a quien la pise.
- **⭐ Estrella Arcoíris**: 5.5 s de invencibilidad, velocidad extra y empuje a rivales al contacto.
- **⚡ Rayo Congelante**: frena y encoge temporalmente a todos los rivales.

---

## 🚀 Cómo Ejecutar

### 1. Pruebas unitarias del Backend (sin PostgreSQL)

```bash
cargo test --workspace
```

### 2. Levantar Backend Rust + PostgreSQL con Docker Compose

```bash
docker compose up --build -d
curl http://localhost:8080/health
```

### 3. Probar el Simulador 3D en Vivo (Modelos `.glb` de Blender + Backend)

```bash
python3 -m http.server 8090
```

Luego abre **http://localhost:8090/web_3d_simulator/** en Chrome o Safari.
- Maneja con el **Joystick virtual** o `WASD` / Flechas.
- Usa tus poderes recogidos con **`Espacio`** (o el botón en pantalla).

### 4. Ejecutar la App Móvil Flutter (`mobile/`)

```bash
cd mobile
flutter pub get
flutter run
```

*(En Android Emulator usa `http://10.0.2.2:8080`; en iOS/macOS `http://localhost:8080`; en celular físico `http://<TU_IP_LAN>:8080`).*

---

## 🔌 Endpoints de la API REST

| Método y Ruta | Descripción | Respuesta clave |
|---|---|---|
| `GET /health` | Estado del backend y mínimo válido (`40000 ms`) | `200 OK` |
| `POST /laps` | Registra una vuelta individual (idempotente por `id` UUID) | `201 Created`, `200 OK` (`idempotent_replay: true`) o `422` (`< 40000 ms`) |
| `POST /sync/batch` | Sincroniza lote offline `{ "laps": [...] }` | `200 OK` con `accepted`, `duplicates`, `rejected` y `results` |
| `GET /leaderboard?track_id=...&updated_after=...` | Clasificación por mejor vuelta y puntos F1 (soporta delta incremental) | `200 OK` con `server_time` y `entries` |

---

## 🎬 Guion de Demo en Clase (Paso a Paso)

1. **Pruebas unitarias sin BD**: ejecuta `cargo test --workspace` y muestra los 6 tests de `business/` pasando en `0.00s` con `InMemoryRaceRepository`.
2. **Levantar backend**: ejecuta `docker compose up --build -d` y verifica `curl http://localhost:8080/health`.
3. **2 vueltas en Modo Avión (Offline-First)**: activa **Modo Avión**, registra 2 vueltas válidas (`>= 40 000 ms`) y comprueba en el **Leaderboard** que aparecen al instante desde SQLite local con estado `pending` y puntos F1 (`25` y `18`).
4. **Reconectar y Sincronizar**: desactiva Modo Avión y pulsa **Sincronizar** → las vueltas se suben vía `POST /sync/batch`, pasan a `synced` y se descargan novedades desde `GET /leaderboard?updated_after=...`.
5. **Comprobar Idempotencia por UUID**:
   ```bash
   LAP_UUID="11111111-1111-4111-8111-111111111111"
   # 1ra vez -> HTTP 201 (idempotent_replay: false)
   curl -i -X POST http://localhost:8080/laps -H "Content-Type: application/json" \
     -d "{\"id\":\"$LAP_UUID\",\"driver_id\":\"lucas_green\",\"driver_name\":\"Lucas Drift\",\"track_id\":\"glaciar_alpino\",\"lap_ms\":46250}"
   # 2da vez mismo UUID -> HTTP 200 (idempotent_replay: true, sin duplicar)
   curl -i -X POST http://localhost:8080/laps -H "Content-Type: application/json" \
     -d "{\"id\":\"$LAP_UUID\",\"driver_id\":\"lucas_green\",\"driver_name\":\"Lucas Drift\",\"track_id\":\"glaciar_alpino\",\"lap_ms\":46250}"
   ```
6. **Comprobar Validación Anti-Trampas (`lap_ms < 40000 ms`)**:
   ```bash
   # Debe devolver HTTP 422 INVALID_LAP_TIME
   curl -i -X POST http://localhost:8080/laps -H "Content-Type: application/json" \
     -d '{"id":"22222222-2222-4222-8222-222222222222","driver_id":"bruno_yellow","driver_name":"Bruno Nitro","track_id":"glaciar_alpino","lap_ms":15000}'
   ```
