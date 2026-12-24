//! Capa de Persistencia (`persistence/`).
//!
//! Contiene adaptadores de base de datos (`sqlx` / PostgreSQL) que implementan
//! los traits definidos en `business/`.

pub mod pg_repository;
