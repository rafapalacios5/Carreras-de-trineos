//! Biblioteca raíz del backend de Carreras de Trineos.
//!
//! Arquitectura estricta de 3 capas:
//! - `presentation`: HTTP / Axum / DTOs.
//! - `business`: Dominio puro, `RaceService`, trait `RaceRepository` y pruebas unitarias.
//! - `persistence`: Implementación `PgRaceRepository` con `sqlx` y PostgreSQL.

pub mod business;
pub mod persistence;
pub mod presentation;
