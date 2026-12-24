//! Handlers HTTP con Axum (`presentation/`).
//!
//! ¿Por qué vive aquí?
//! Solo parsea HTTP/JSON, delega al `RaceService` de `business/` y serializa
//! respuestas HTTP. Ninguna regla de validación de vueltas ni cálculo de puntos
//! F1 existe en estos handlers.

use axum::extract::{Query, State};
use axum::http::StatusCode;
use axum::Json;
use chrono::Utc;
use serde_json::{json, Value};

use crate::business::models::{BatchSyncSummary, NewLapCommand, RecordLapOutcome};
use crate::business::repository::RaceRepository;
use crate::business::service::RaceService;
use crate::presentation::dto::{
    CreateLapRequest, CreateLapResponse, LeaderboardQuery, LeaderboardResponse, SyncBatchRequest,
};
use crate::presentation::error::ApiError;

/// `GET /health` — Verificación de disponibilidad para Docker y la app móvil.
pub async fn health_check<R: RaceRepository>(
    State(service): State<RaceService<R>>,
) -> Json<Value> {
    Json(json!({
        "status": "ok",
        "service": "carreras-trineos-backend",
        "min_valid_lap_ms": service.min_lap_ms(),
        "server_time": Utc::now(),
    }))
}

/// `POST /laps` — Registra una vuelta individual de forma idempotente por UUID.
pub async fn post_lap<R: RaceRepository>(
    State(service): State<RaceService<R>>,
    Json(payload): Json<CreateLapRequest>,
) -> Result<(StatusCode, Json<CreateLapResponse>), ApiError> {
    let outcome = service.record_lap(NewLapCommand::from(payload)).await?;

    match outcome {
        RecordLapOutcome::Created(lap) => Ok((
            StatusCode::CREATED,
            Json(CreateLapResponse {
                idempotent_replay: false,
                lap,
            }),
        )),
        RecordLapOutcome::AlreadyExists(lap) => Ok((
            StatusCode::OK,
            Json(CreateLapResponse {
                idempotent_replay: true,
                lap,
            }),
        )),
    }
}

/// `POST /sync/batch` — Recibe un lote de vueltas pendientes desde el móvil offline-first.
pub async fn post_sync_batch<R: RaceRepository>(
    State(service): State<RaceService<R>>,
    Json(payload): Json<SyncBatchRequest>,
) -> Json<BatchSyncSummary> {
    let commands: Vec<NewLapCommand> = payload.laps.into_iter().map(Into::into).collect();
    let summary = service.sync_batch(commands).await;
    Json(summary)
}

/// `GET /leaderboard?track_id=...&updated_after=...` — Clasificación ordenada por mejor
/// tiempo y puntos estilo F1.
pub async fn get_leaderboard<R: RaceRepository>(
    State(service): State<RaceService<R>>,
    Query(query): Query<LeaderboardQuery>,
) -> Result<Json<LeaderboardResponse>, ApiError> {
    let entries = service
        .get_leaderboard(query.track_id.as_deref(), query.updated_after)
        .await?;

    Ok(Json(LeaderboardResponse {
        track_id: query.track_id,
        server_time: Utc::now(),
        count: entries.len(),
        entries,
    }))
}
