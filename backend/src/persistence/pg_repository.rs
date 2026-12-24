//! Capa de Persistencia (`persistence/`).
//!
//! ¿Por qué vive aquí?
//! Encapsula completamente `sqlx` y PostgreSQL implementando el trait
//! `RaceRepository` definido en `business/`. Si mañana cambiamos de motor
//! de base de datos, ni `business/` ni `presentation/` necesitan modificarse.

use async_trait::async_trait;
use chrono::{DateTime, Utc};
use sqlx::{FromRow, PgPool};
use uuid::Uuid;

use crate::business::models::{DomainError, Lap};
use crate::business::repository::RaceRepository;

/// Fila SQL mapeada desde PostgreSQL hacia la entidad de dominio `Lap`.
#[derive(Debug, FromRow)]
struct LapRow {
    id: Uuid,
    driver_id: String,
    driver_name: String,
    track_id: String,
    lap_ms: i64,
    recorded_at: DateTime<Utc>,
    updated_at: DateTime<Utc>,
}

impl From<LapRow> for Lap {
    fn from(row: LapRow) -> Self {
        Self {
            id: row.id,
            driver_id: row.driver_id,
            driver_name: row.driver_name,
            track_id: row.track_id,
            lap_ms: row.lap_ms,
            recorded_at: row.recorded_at,
            updated_at: row.updated_at,
        }
    }
}

/// Implementación concreta de `RaceRepository` sobre PostgreSQL.
#[derive(Clone)]
pub struct PgRaceRepository {
    pool: PgPool,
}

impl PgRaceRepository {
    pub fn new(pool: PgPool) -> Self {
        Self { pool }
    }

    /// Ejecuta el esquema inicial de tablas e índices de forma idempotente al iniciar.
    pub async fn run_migrations(&self) -> Result<(), sqlx::Error> {
        let sql = include_str!("../../migrations/001_init.sql");
        for statement in sql.split(';') {
            let trimmed = statement.trim();
            if !trimmed.is_empty() {
                sqlx::query(trimmed).execute(&self.pool).await?;
            }
        }
        Ok(())
    }
}

#[async_trait]
impl RaceRepository for PgRaceRepository {
    async fn find_lap_by_id(&self, id: Uuid) -> Result<Option<Lap>, DomainError> {
        let row = sqlx::query_as::<_, LapRow>(
            r#"
            SELECT id, driver_id, driver_name, track_id, lap_ms, recorded_at, updated_at
            FROM laps
            WHERE id = $1
            "#,
        )
        .bind(id)
        .fetch_optional(&self.pool)
        .await
        .map_err(|e| DomainError::Repository(e.to_string()))?;

        Ok(row.map(Into::into))
    }

    async fn insert_lap(&self, lap: &Lap) -> Result<bool, DomainError> {
        // `ON CONFLICT (id) DO NOTHING` complementa la idempotencia del servicio
        // protegiendo contra reintentos simultáneos del mismo UUID.
        let result = sqlx::query(
            r#"
            INSERT INTO laps (id, driver_id, driver_name, track_id, lap_ms, recorded_at, updated_at)
            VALUES ($1, $2, $3, $4, $5, $6, $7)
            ON CONFLICT (id) DO NOTHING
            "#,
        )
        .bind(lap.id)
        .bind(&lap.driver_id)
        .bind(&lap.driver_name)
        .bind(&lap.track_id)
        .bind(lap.lap_ms)
        .bind(lap.recorded_at)
        .bind(lap.updated_at)
        .execute(&self.pool)
        .await
        .map_err(|e| DomainError::Repository(e.to_string()))?;

        Ok(result.rows_affected() > 0)
    }

    async fn list_laps(&self, track_id: Option<&str>) -> Result<Vec<Lap>, DomainError> {
        let rows = match track_id {
            Some(track) => {
                sqlx::query_as::<_, LapRow>(
                    r#"
                    SELECT id, driver_id, driver_name, track_id, lap_ms, recorded_at, updated_at
                    FROM laps
                    WHERE track_id = $1
                    ORDER BY lap_ms ASC, updated_at ASC
                    "#,
                )
                .bind(track)
                .fetch_all(&self.pool)
                .await
            }
            None => {
                sqlx::query_as::<_, LapRow>(
                    r#"
                    SELECT id, driver_id, driver_name, track_id, lap_ms, recorded_at, updated_at
                    FROM laps
                    ORDER BY track_id ASC, lap_ms ASC, updated_at ASC
                    "#,
                )
                .fetch_all(&self.pool)
                .await
            }
        }
        .map_err(|e| DomainError::Repository(e.to_string()))?;

        Ok(rows.into_iter().map(Into::into).collect())
    }
}
