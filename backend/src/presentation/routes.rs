//! Enrutador HTTP (`axum::Router`) de la capa de Presentación.

use axum::routing::{get, post};
use axum::Router;
use tower_http::cors::CorsLayer;
use tower_http::trace::TraceLayer;

use crate::business::repository::RaceRepository;
use crate::business::service::RaceService;
use crate::presentation::handlers::{get_leaderboard, health_check, post_lap, post_sync_batch};

pub fn build_router<R: RaceRepository + 'static>(service: RaceService<R>) -> Router {
    Router::new()
        .route("/health", get(health_check::<R>))
        .route("/laps", post(post_lap::<R>))
        .route("/sync/batch", post(post_sync_batch::<R>))
        .route("/leaderboard", get(get_leaderboard::<R>))
        .with_state(service)
        .layer(CorsLayer::permissive())
        .layer(TraceLayer::new_for_http())
}
