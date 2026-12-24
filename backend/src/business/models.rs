//! Modelos de dominio e invariantes puras de negocio.
//!
//! ¿Por qué vive aquí?
//! Esta capa (`business`) es el núcleo independiente de frameworks:
//! NO importa `axum` ni `sqlx`. Así la lógica de telemetría, validaciones
//! y puntuación F1 puede probarse en milisegundos sin HTTP ni PostgreSQL.

use chrono::{DateTime, Utc};
use serde::{Deserialize, Serialize};
use thiserror::Error;
use uuid::Uuid;

/// Tiempo mínimo válido por vuelta (40 000 ms = 40 segundos).
/// Vive en `business/` porque es una regla de integridad del dominio
/// (anti-trampas / anti-corrupción de telemetría), independiente de HTTP o BD.
pub const MIN_VALID_LAP_MS: i64 = 40_000;

/// Tabla oficial de puntos estilo Fórmula 1 para el Top 10.
/// Vive en `business/` porque define la regla de clasificación del campeonato.
pub const F1_POINTS_TABLE: [u32; 10] = [25, 18, 15, 12, 10, 8, 6, 4, 2, 1];

/// Devuelve los puntos F1 correspondientes a una posición (1-indexada).
pub fn f1_points_for_position(position: usize) -> u32 {
    if position == 0 {
        return 0;
    }
    F1_POINTS_TABLE
        .get(position - 1)
        .copied()
        .unwrap_or(0)
}

/// Entidad principal de una vuelta registrada.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Lap {
    pub id: Uuid,
    pub driver_id: String,
    pub driver_name: String,
    pub track_id: String,
    pub lap_ms: i64,
    pub recorded_at: DateTime<Utc>,
    pub updated_at: DateTime<Utc>,
}

/// Comando de entrada para registrar una vuelta nueva desde cualquier canal
/// (endpoint HTTP individual, lote de sincronización offline o prueba unitaria).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct NewLapCommand {
    pub id: Uuid,
    pub driver_id: String,
    pub driver_name: String,
    pub track_id: String,
    pub lap_ms: i64,
    pub recorded_at: Option<DateTime<Utc>>,
}

/// Resultado explícito de intentar registrar una vuelta respetando idempotencia por UUID.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub enum RecordLapOutcome {
    /// La vuelta era nueva y se persistió correctamente.
    Created(Lap),
    /// El UUID ya existía: no se duplicó el registro y se devuelve el original.
    AlreadyExists(Lap),
}

/// Estado por elemento al procesar un lote offline en `POST /sync/batch`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum BatchItemStatus {
    Created,
    Duplicate,
    Rejected,
}

/// Detalle por vuelta dentro de una sincronización por lote.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct BatchItemResult {
    pub id: Uuid,
    pub status: BatchItemStatus,
    pub message: Option<String>,
}

/// Resumen completo del procesamiento de un lote offline.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct BatchSyncSummary {
    pub total: usize,
    pub accepted: usize,
    pub duplicates: usize,
    pub rejected: usize,
    pub results: Vec<BatchItemResult>,
}

/// Entrada de la tabla de clasificación (Leaderboard) ordenada por mejor vuelta y puntos F1.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct LeaderboardEntry {
    pub position: usize,
    pub driver_id: String,
    pub driver_name: String,
    pub track_id: String,
    pub best_lap_ms: i64,
    pub laps_count: usize,
    pub points: u32,
    pub updated_at: DateTime<Utc>,
}

/// Errores propios de la capa de negocio.
/// La capa de presentación traduce estos errores a códigos HTTP (422, 400, 500),
/// manteniendo el dominio desacoplado de HTTP.
#[derive(Debug, Error, Clone, PartialEq, Eq)]
pub enum DomainError {
    #[error("Tiempo de vuelta inválido ({lap_ms} ms): debe ser al menos {min_lap_ms} ms")]
    InvalidLapTime { lap_ms: i64, min_lap_ms: i64 },

    #[error("Campo inválido '{field}': {reason}")]
    InvalidField { field: String, reason: String },

    #[error("Error de persistencia: {0}")]
    Repository(String),
}
