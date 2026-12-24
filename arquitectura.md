# Arquitectura del Sistema — Carreras de Trineos

Este documento describe la **arquitectura de 3 capas** del backend en Rust, el diseño **Offline-First** de la app móvil Flutter y el pipeline de modelos 3D desde Blender, justificando **por qué cada regla vive en su capa**.

---

## 1. Vista General: Arquitectura de 3 Capas + Cliente Offline-First

```mermaid
flowchart TB
    subgraph BLENDER["Pipeline 3D (Blender 5.2)"]
        B1["build_sled_racers.py\n(Chasis base + 6 pilotos)"]
        B2["6 modelos .glb\n(mobile/assets/models/)"]
        B1 --> B2
    end

    subgraph MOBILE["App Móvil Flutter (Offline-First)"]
        UI["UI: Simulador 3D + Joystick\n+ Leaderboard"]
        ENGINE["Motor 3D 60 FPS\n(5 circuitos, 6 competidores)"]
        SQLITE[("SQLite Local\n(sqflite: pending/synced)")]
        SYNC["SyncService\n(HTTP Client)"]

        B2 -. "Visor 3D .glb" .-> UI
        UI --> ENGINE
        UI -->|"Escribe al instante\n(modo avión)"| SQLITE
        UI -->|"Lee SIEMPRE primero"| SQLITE
        UI -->|"Botón Sincronizar"| SYNC
        SYNC <--> SQLITE
    end

    subgraph BACKEND["Backend Rust (Docker Compose)"]
        subgraph PRES["Capa 1: presentation/ (Axum)"]
            H1["POST /laps"]
            H2["POST /sync/batch"]
            H3["GET /leaderboard"]
            ERR["ApiError -> HTTP 422/400/500"]
        end

        subgraph BUS["Capa 2: business/ (Dominio Puro — SIN axum ni sqlx)"]
            SVC["RaceService\n• lap_ms >= 40000 ms\n• Idempotencia UUID\n• Puntos F1 (25..1)"]
            TRAIT["trait RaceRepository"]
            TESTS["tests.rs\n(InMemoryRaceRepository)"]
            SVC --> TRAIT
            TESTS -. "cargo test sin PG" .-> SVC
        end

        subgraph PERS["Capa 3: persistence/ (sqlx)"]
            PGREPO["PgRaceRepository\n(impl RaceRepository)"]
        end
    end

    PG[("PostgreSQL 16\n(Tabla laps + UUID PK)")]

    SYNC -->|"POST /sync/batch\nGET /leaderboard?updated_after="| PRES
    H1 --> SVC
    H2 --> SVC
    H3 --> SVC
    PGREPO -. "implements" .-> TRAIT
    PGREPO --> PG
```

---

## 2. ¿Por qué cada regla vive en su capa?

| Capa | Responsabilidades concretas | Qué está PROHIBIDO aquí | Justificación arquitectónica |
|---|---|---|---|
| **`backend/src/presentation/`** | Enrutamiento HTTP (`axum`), deserialización de DTOs JSON/query params, CORS y traducción de `DomainError` a códigos HTTP (`201`, `200`, `400`, `422`, `500`). | Validar `lap_ms >= 40000`, calcular puntos F1 o ejecutar queries SQL. | Si mañana exponemos gRPC o CLI en vez de REST, ninguna regla de negocio se duplica ni se pierde. |
| **`backend/src/business/`** | `RaceService`, entidades (`Lap`, `LeaderboardEntry`), invariante `MIN_VALID_LAP_MS = 40_000`, idempotencia por UUID, algoritmo de puntos F1 (`25, 18, 15, 12, 10, 8, 6, 4, 2, 1`) y el trait `RaceRepository`. | **Importar `axum` o `sqlx`**. | Aísla la lógica central del negocio para poder verificarla en milisegundos con `cargo test` usando `InMemoryRaceRepository` sin depender de red ni base de datos. |
| **`backend/src/persistence/`** | `PgRaceRepository` implementando `RaceRepository` con `sqlx::PgPool`, migraciones SQL y `ON CONFLICT (id) DO NOTHING`. | Calcular puntos F1, decidir códigos HTTP o imponer reglas de anti-trampas que cambian por negocio. | Encapsula los detalles de PostgreSQL. La restricción `PRIMARY KEY (id)` y `ON CONFLICT DO NOTHING` actúan como segunda barrera ante concurrencia. |
| **`mobile/lib/data/`** | Persistencia inmediata en SQLite (`sqflite`) con `UUID v4` y `sync_status = 'pending'`, lectura local-first del leaderboard y sincronización por lote + delta incremental (`updated_after`). | Bloquear al jugador por falta de red o asumir que el servidor está disponible al cruzar la meta. | Garantiza experiencia fluida en modo avión y cero pérdida de telemetría en redes inestables. |
| **`mobile/lib/engine3d/`** | Física del trineo, lectura del joystick virtual, proyección 3D de los 5 circuitos y visualización `.glb` de los 6 competidores. | Llamar endpoints HTTP o ejecutar SQL directo. | Mantiene la simulación desacoplada de la capa de persistencia y red. |

---

## 3. Flujo Offline-First y Sincronización (Modo Avión → Reconexión)

```mermaid
sequenceDiagram
    actor Jugador
    participant App as Flutter UI + Motor 3D
    participant SQLite as SQLite Local (sqflite)
    participant API as Backend Rust (Axum)
    participant PG as PostgreSQL 16

    Note over Jugador,SQLite: Dispositivo en MODO AVIÓN (sin red)
    Jugador->>App: Conduce con Joystick y pulsa "Registrar vuelta" (vuelta 1)
    App->>App: Genera UUID v4 + mide lap_ms
    App->>SQLite: INSERT laps (sync_status = 'pending')
    SQLite-->>App: Guardado instantáneo

    Jugador->>App: Registra vuelta 2 en modo avión
    App->>SQLite: INSERT laps (sync_status = 'pending')

    Jugador->>App: Abre pantalla Leaderboard
    App->>SQLite: SELECT remote_leaderboard + laps locales
    SQLite-->>App: Clasificación inmediata con puntos F1 y badge 'pending'

    Note over Jugador,PG: Reconexión a Internet
    Jugador->>App: Pulsa botón "Sincronizar"
    App->>SQLite: SELECT * FROM laps WHERE sync_status = 'pending'
    SQLite-->>App: [vuelta 1, vuelta 2]

    App->>API: POST /sync/batch { laps: [vuelta 1, vuelta 2] }
    API->>API: RaceService valida lap_ms >= 40000 y UUID único
    API->>PG: INSERT ... ON CONFLICT (id) DO NOTHING
    PG-->>API: OK
    API-->>App: 200 OK { accepted: 2, duplicates: 0, rejected: 0, results }

    App->>SQLite: UPDATE laps SET sync_status = 'synced'

    App->>API: GET /leaderboard?track_id=glaciar_alpino&updated_after=T0
    API->>PG: SELECT laps WHERE track_id = 'glaciar_alpino'
    PG-->>API: Vueltas del circuito
    API->>API: Calcula mejor vuelta por piloto + puntos F1 + filtra > T0
    API-->>App: 200 OK { server_time: T1, entries: [...] }

    App->>SQLite: UPSERT remote_leaderboard + guarda last_sync_at = T1
    App->>SQLite: Re-lee Leaderboard local actualizado
    SQLite-->>Jugador: Muestra clasificación consolidada (synced)
```

---

## 4. Validación Anti-Trampas e Idempotencia en `RaceService`

```mermaid
flowchart TD
    REQ["NewLapCommand\n(id: UUID, lap_ms, driver, track)"] --> VAL1{"¿Campos obligatorios\nno vacíos?"}
    VAL1 -- No --> ERR400["DomainError::InvalidField\n-> HTTP 400"]
    VAL1 -- Sí --> VAL2{"¿lap_ms >= 40000 ms?"}
    VAL2 -- No --> ERR422["DomainError::InvalidLapTime\n-> HTTP 422 / batch: rejected"]
    VAL2 -- Sí --> FIND{"¿Existe id UUID\nen RaceRepository?"}
    FIND -- Sí --> IDEM["RecordLapOutcome::AlreadyExists\n-> HTTP 200 (idempotent_replay: true)\nNO duplica registro"]
    FIND -- No --> INS["insert_lap(lap)\n(SQL: ON CONFLICT DO NOTHING)"]
    INS --> OK201["RecordLapOutcome::Created\n-> HTTP 201 Created"]
```

---

## 5. Modelo de Datos (PostgreSQL y SQLite Local)

```mermaid
erDiagram
    POSTGRES_LAPS {
        uuid id PK "Clave de idempotencia"
        text driver_id "Ej: mateo_red"
        text driver_name "Ej: Mateo Blitz"
        text track_id "Ej: glaciar_alpino"
        bigint lap_ms "Milisegundos (>= 40000)"
        timestamptz recorded_at "Instante en el móvil"
        timestamptz updated_at "Marca para updated_after"
    }

    SQLITE_LAPS {
        text id PK "UUID v4 generado en móvil"
        text driver_id
        text driver_name
        text track_id
        integer lap_ms
        text recorded_at
        text updated_at
        text sync_status "pending | synced | rejected"
        text error_message "Motivo si fue rechazada"
    }

    SQLITE_REMOTE_LEADERBOARD {
        text track_id PK
        text driver_id PK
        text driver_name
        integer best_lap_ms
        integer laps_count
        integer points "Puntos F1"
        text updated_at
    }

    SQLITE_SYNC_META {
        text key PK "Ej: last_sync_at_glaciar_alpino"
        text value "ISO-8601 server_time"
    }

    SQLITE_LAPS ||--o{ POSTGRES_LAPS : "sincroniza vía POST /sync/batch"
    POSTGRES_LAPS ||--o{ SQLITE_REMOTE_LEADERBOARD : "descarga vía GET /leaderboard?updated_after"
```

---

## 6. Reglas de Puntuación Estilo F1

La función `f1_points_for_position` en `backend/src/business/models.rs` (y su espejo local en `mobile/lib/models/leaderboard_entry.dart`) asigna puntos según la clasificación por menor `best_lap_ms` de cada piloto en el circuito:

| Posición | 1° | 2° | 3° | 4° | 5° | 6° | 7° | 8° | 9° | 10° | 11°+ |
|---|---|---|---|---|---|---|---|---|---|---|---|
| **Puntos F1** | **25** | **18** | **15** | **12** | **10** | **8** | **6** | **4** | **2** | **1** | **0** |
