//! Servicio principal de reglas de negocio (`RaceService`).
//!
//! ¿Por qué vive aquí?
//! Toda regla que define qué es una vuelta válida, cómo se evita duplicar
//! un UUID (idempotencia) y cómo se calculan posiciones/puntos estilo F1
//! pertenece al dominio puro. Está estrictamente prohibido importar `axum`
//! o `sqlx` en este módulo.

use std::collections::HashMap;
use std::sync::Arc;

use chrono::{DateTime, Utc};

use crate::business::models::{
    f1_points_for_position, BatchItemResult, BatchItemStatus, BatchSyncSummary, DomainError, Lap,
    LeaderboardEntry, NewLapCommand, RecordLapOutcome, MIN_VALID_LAP_MS,
};
use crate::business::repository::RaceRepository;

pub struct RaceService<R: RaceRepository> {
    repo: Arc<R>,
    min_lap_ms: i64,
}

impl<R: RaceRepository> Clone for RaceService<R> {
    fn clone(&self) -> Self {
        Self {
            repo: Arc::clone(&self.repo),
            min_lap_ms: self.min_lap_ms,
        }
    }
}

impl<R: RaceRepository> RaceService<R> {
    /// Crea el servicio usando el mínimo oficial del dominio (40 000 ms).
    pub fn new(repo: Arc<R>) -> Self {
        Self {
            repo,
            min_lap_ms: MIN_VALID_LAP_MS,
        }
    }

    /// Constructor flexible (útil si el circuito o entorno configura otro mínimo).
    pub fn with_min_lap_ms(repo: Arc<R>, min_lap_ms: i64) -> Self {
        Self { repo, min_lap_ms }
    }

    pub fn min_lap_ms(&self) -> i64 {
        self.min_lap_ms
    }

    /// Valida invariantes del dominio antes de tocar la persistencia.
    fn validate_command(&self, cmd: &NewLapCommand) -> Result<(), DomainError> {
        if cmd.driver_id.trim().is_empty() {
            return Err(DomainError::InvalidField {
                field: "driver_id".into(),
                reason: "no puede estar vacío".into(),
            });
        }
        if cmd.driver_name.trim().is_empty() {
            return Err(DomainError::InvalidField {
                field: "driver_name".into(),
                reason: "no puede estar vacío".into(),
            });
        }
        if cmd.track_id.trim().is_empty() {
            return Err(DomainError::InvalidField {
                field: "track_id".into(),
                reason: "no puede estar vacío".into(),
            });
        }
        if cmd.lap_ms < self.min_lap_ms {
            return Err(DomainError::InvalidLapTime {
                lap_ms: cmd.lap_ms,
                min_lap_ms: self.min_lap_ms,
            });
        }
        Ok(())
    }

    /// Registra una vuelta garantizando:
    /// 1. Invariante de tiempo mínimo (`lap_ms >= 40000 ms`).
    /// 2. Idempotencia por UUID (`id`): si ya existe, no duplica ni falla.
    pub async fn record_lap(&self, cmd: NewLapCommand) -> Result<RecordLapOutcome, DomainError> {
        self.validate_command(&cmd)?;

        // Paso 1 de idempotencia: verificar si el UUID ya fue procesado.
        if let Some(existing) = self.repo.find_lap_by_id(cmd.id).await? {
            return Ok(RecordLapOutcome::AlreadyExists(existing));
        }

        let now = Utc::now();
        let lap = Lap {
            id: cmd.id,
            driver_id: cmd.driver_id.trim().to_string(),
            driver_name: cmd.driver_name.trim().to_string(),
            track_id: cmd.track_id.trim().to_string(),
            lap_ms: cmd.lap_ms,
            recorded_at: cmd.recorded_at.unwrap_or(now),
            updated_at: now,
        };

        // Paso 2 de idempotencia: inserción protegida frente a concurrencia.
        let inserted = self.repo.insert_lap(&lap).await?;
        if inserted {
            Ok(RecordLapOutcome::Created(lap))
        } else {
            let existing = self
                .repo
                .find_lap_by_id(cmd.id)
                .await?
                .unwrap_or(lap);
            Ok(RecordLapOutcome::AlreadyExists(existing))
        }
    }

    /// Procesa un lote de vueltas pendientes provenientes de la app móvil offline-first.
    ///
    /// Regla de negocio: una vuelta inválida o duplicada dentro del lote NO debe
    /// abortar la sincronización de las demás vueltas válidas del jugador.
    pub async fn sync_batch(&self, commands: Vec<NewLapCommand>) -> BatchSyncSummary {
        let total = commands.len();
        let mut accepted = 0usize;
        let mut duplicates = 0usize;
        let mut rejected = 0usize;
        let mut results = Vec::with_capacity(total);

        for cmd in commands {
            let lap_id = cmd.id;
            match self.record_lap(cmd).await {
                Ok(RecordLapOutcome::Created(_)) => {
                    accepted += 1;
                    results.push(BatchItemResult {
                        id: lap_id,
                        status: BatchItemStatus::Created,
                        message: None,
                    });
                }
                Ok(RecordLapOutcome::AlreadyExists(_)) => {
                    duplicates += 1;
                    results.push(BatchItemResult {
                        id: lap_id,
                        status: BatchItemStatus::Duplicate,
                        message: Some("UUID ya registrado previamente (idempotente)".into()),
                    });
                }
                Err(err) => {
                    rejected += 1;
                    results.push(BatchItemResult {
                        id: lap_id,
                        status: BatchItemStatus::Rejected,
                        message: Some(err.to_string()),
                    });
                }
            }
        }

        BatchSyncSummary {
            total,
            accepted,
            duplicates,
            rejected,
            results,
        }
    }

    /// Calcula el leaderboard ordenado por mejor tiempo (`min(lap_ms)`) por piloto
    /// y asigna puntos estilo F1 (25, 18, 15, 12, 10, 8, 6, 4, 2, 1).
    ///
    /// Si `updated_after` está presente, primero calcula la clasificación global
    /// del circuito (para que las posiciones y puntos F1 sigan siendo exactos)
    /// y luego filtra únicamente las entradas actualizadas después de `updated_after`.
    pub async fn get_leaderboard(
        &self,
        track_id: Option<&str>,
        updated_after: Option<DateTime<Utc>>,
    ) -> Result<Vec<LeaderboardEntry>, DomainError> {
        let normalized_track = track_id
            .map(str::trim)
            .filter(|t| !t.is_empty());

        let laps = self.repo.list_laps(normalized_track).await?;

        // Agrupar por (track_id, driver_id) para obtener el mejor tiempo por piloto en cada pista.
        struct DriverAgg {
            driver_id: String,
            driver_name: String,
            track_id: String,
            best_lap_ms: i64,
            laps_count: usize,
            latest_updated_at: DateTime<Utc>,
        }

        let mut grouped: HashMap<(String, String), DriverAgg> = HashMap::new();

        for lap in laps {
            let key = (lap.track_id.clone(), lap.driver_id.clone());
            grouped
                .entry(key)
                .and_modify(|agg| {
                    agg.laps_count += 1;
                    if lap.lap_ms < agg.best_lap_ms {
                        agg.best_lap_ms = lap.lap_ms;
                    }
                    if lap.updated_at > agg.latest_updated_at {
                        agg.latest_updated_at = lap.updated_at;
                        agg.driver_name = lap.driver_name.clone();
                    }
                })
                .or_insert(DriverAgg {
                    driver_id: lap.driver_id,
                    driver_name: lap.driver_name,
                    track_id: lap.track_id,
                    best_lap_ms: lap.lap_ms,
                    laps_count: 1,
                    latest_updated_at: lap.updated_at,
                });
        }

        // Agrupar por pista para calcular posiciones y puntos F1 por circuito.
        let mut by_track: HashMap<String, Vec<DriverAgg>> = HashMap::new();
        for (_, agg) in grouped {
            by_track.entry(agg.track_id.clone()).or_default().push(agg);
        }

        let mut track_keys: Vec<String> = by_track.keys().cloned().collect();
        track_keys.sort();

        let mut entries = Vec::new();
        for t_key in track_keys {
            let mut drivers = by_track.remove(&t_key).unwrap_or_default();
            // Orden determinista: menor best_lap_ms primero; desempate por fecha y driver_id.
            drivers.sort_by(|a, b| {
                a.best_lap_ms
                    .cmp(&b.best_lap_ms)
                    .then_with(|| a.latest_updated_at.cmp(&b.latest_updated_at))
                    .then_with(|| a.driver_id.cmp(&b.driver_id))
            });

            for (idx, agg) in drivers.into_iter().enumerate() {
                let position = idx + 1;
                let entry = LeaderboardEntry {
                    position,
                    driver_id: agg.driver_id,
                    driver_name: agg.driver_name,
                    track_id: agg.track_id,
                    best_lap_ms: agg.best_lap_ms,
                    laps_count: agg.laps_count,
                    points: f1_points_for_position(position),
                    updated_at: agg.latest_updated_at,
                };

                if let Some(since) = updated_after {
                    if entry.updated_at > since {
                        entries.push(entry);
                    }
                } else {
                    entries.push(entry);
                }
            }
        }

        Ok(entries)
    }
}
