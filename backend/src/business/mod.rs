//! Capa de Negocio (`business/`).
//!
//! Regla arquitectónica estricta:
//! PROHIBIDO importar `axum` o `sqlx` dentro de cualquier archivo de este módulo.

pub mod models;
pub mod repository;
pub mod service;

#[cfg(test)]
mod tests;
