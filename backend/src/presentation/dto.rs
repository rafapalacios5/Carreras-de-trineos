//! DTOs HTTP de la capa de Presentación (`presentation/`).
//!
//! ¿Por qué vive aquí?
//! Desacopla el contrato JSON de red (query params, sobres de respuesta HTTP)
//! de las estructuras internas del dominio (`business/`).

use chrono::{DateTime, Utc};
use serde::{Deserialize, Serialize};
use uuid::Uuid;

use crate::business::models::{Lap, LeaderboardEntry, NewLapCommand};

/// Payload JSON de `POST /laps` y elementos de `POST /sync/batch`.
#[derive(Debug, Clone, Deserialize)]
pub struct CreateLapRequest {
    pub id: Uuid,
    pub driver_id: String,
    pub driver_name: String,
    pub track_id: String,
    pub lap_ms: i64,
    pub recorded_at: Option<DateTime<Utc>>,
}

impl From<CreateLapRequest> for NewLapCommand {
    fn from(req: CreateLapRequest) -> Self {
        Self {
            id: req.id,
            driver_id: req.driver_id,
            driver_name: req.driver_name,
            track_id: req.track_id,
            lap_ms: req.lap_ms,
            recorded_at: req.recorded_at,
        }
    }
}

/// Respuesta HTTP de `POST /laps` indicando explícitamente si fue creación o replay idempotente.
#[derive(Debug, Serialize)]
pub struct CreateLapResponse {
    pub idempotent_replay: bool,
    pub lap: Lap,
}

/// Payload JSON de `POST /sync/batch`.
#[derive(Debug, Deserialize)]
pub struct SyncBatchRequest {
    pub laps: Vec<CreateLapRequest>,
}

/// Query params de `GET /leaderboard?track_id=...&updated_after=...`.
#[derive(Debug, Deserialize)]
pub struct LeaderboardQuery {
    pub track_id: Option<String>,
    pub updated_after: Option<DateTime<Utc>>,
}

/// Respuesta HTTP de `GET /leaderboard`.
#[derive(Debug, Serialize)]
pub struct LeaderboardResponse {
    pub track_id: Option<String>,
    pub server_time: DateTime<Utc>,
    pub count: usize,
    pub entries: Vec<LeaderboardEntry>,
}

/// Respuesta estándar de error HTTP.
#[derive(Debug, Serialize)]
pub struct ErrorResponse {
    pub error: String,
    pub code: String,
}
