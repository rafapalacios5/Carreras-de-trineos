//! Capa de Presentación (`presentation/`).
//!
//! Expone la API REST con Axum y delega toda regla de negocio a `business/`.

pub mod dto;
pub mod error;
pub mod handlers;
pub mod routes;
