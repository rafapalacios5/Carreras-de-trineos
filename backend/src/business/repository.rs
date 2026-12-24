//! Contrato (trait) del repositorio en la capa de negocio.
//!
//! ¿Por qué el trait vive en `business/` y NO en `persistence/`?
//! Por el Principio de Inversión de Dependencias (DIP):
//! la capa de negocio define *qué* operaciones de almacenamiento necesita,
//! y `persistence/` implementa ese contrato usando PostgreSQL (`sqlx`).
//! Esto permite inyectar un repositorio en memoria en `cargo test` sin BD real.

use async_trait::async_trait;
use chrono::{DateTime, Utc};
use uuid::Uuid;

use crate::business::models::{DomainError, Lap};

#[async_trait]
pub trait RaceRepository: Send + Sync {
    /// Busca una vuelta por su UUID único (soporte de idempotencia).
    async fn find_lap_by_id(&self, id: Uuid) -> Result<Option<Lap>, DomainError>;

    /// Inserta una vuelta nueva.
    /// Retorna `Ok(true)` si se insertó, o `Ok(false)` si el UUID ya existía
    /// (defensa contra condiciones de carrera concurrentes).
    async fn insert_lap(&self, lap: &Lap) -> Result<bool, DomainError>;

    /// Obtiene vueltas filtrando opcionalmente por circuito.
    async fn list_laps(&self, track_id: Option<&str>) -> Result<Vec<Lap>, DomainError>;

    /// Obtiene vueltas actualizadas después de un instante dado (para consultas incrementales).
    async fn list_laps_updated_after(
        &self,
        track_id: Option<&str>,
        updated_after: DateTime<Utc>,
    ) -> Result<Vec<Lap>, DomainError> {
        let all = self.list_laps(track_id).await?;
        Ok(all
            .into_iter()
            .filter(|lap| lap.updated_at > updated_after)
            .collect())
    }
}
