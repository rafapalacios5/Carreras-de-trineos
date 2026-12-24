//! Mapeo de errores de dominio (`DomainError`) a códigos HTTP (`axum`).
//!
//! ¿Por qué vive aquí?
//! El dominio desconoce códigos HTTP (400, 422, 500). Esta traducción
//! pertenece exclusivamente a la capa de Presentación.

use axum::http::StatusCode;
use axum::response::{IntoResponse, Response};
use axum::Json;

use crate::business::models::DomainError;
use crate::presentation::dto::ErrorResponse;

pub struct ApiError(pub DomainError);

impl From<DomainError> for ApiError {
    fn from(err: DomainError) -> Self {
        Self(err)
    }
}

impl IntoResponse for ApiError {
    fn into_response(self) -> Response {
        let (status, code) = match &self.0 {
            DomainError::InvalidLapTime { .. } => {
                (StatusCode::UNPROCESSABLE_ENTITY, "INVALID_LAP_TIME")
            }
            DomainError::InvalidField { .. } => (StatusCode::BAD_REQUEST, "INVALID_FIELD"),
            DomainError::Repository(_) => (StatusCode::INTERNAL_SERVER_ERROR, "REPOSITORY_ERROR"),
        };

        let body = Json(ErrorResponse {
            error: self.0.to_string(),
            code: code.to_string(),
        });

        (status, body).into_response()
    }
}
