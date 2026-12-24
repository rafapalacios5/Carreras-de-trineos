//! Punto de entrada del servidor HTTP.
//! Ensambla las 3 capas mediante inyección de dependencias:
//! `PgRaceRepository` (persistence) -> `RaceService` (business) -> `Router` (presentation).

use std::env;
use std::net::SocketAddr;
use std::sync::Arc;
use std::time::Duration;

use sqlx::postgres::PgPoolOptions;
use tracing_subscriber::EnvFilter;

use carreras_trineos_backend::business::service::RaceService;
use carreras_trineos_backend::persistence::pg_repository::PgRaceRepository;
use carreras_trineos_backend::presentation::routes::build_router;

#[tokio::main]
async fn main() -> Result<(), Box<dyn std::error::Error>> {
    dotenvy::dotenv().ok();

    tracing_subscriber::fmt()
        .with_env_filter(
            EnvFilter::try_from_default_env()
                .unwrap_or_else(|_| EnvFilter::new("info,tower_http=info")),
        )
        .init();

    let database_url = env::var("DATABASE_URL").unwrap_or_else(|_| {
        "postgres://postgres:postgres@localhost:5432/carreras_trineos".to_string()
    });
    let port: u16 = env::var("PORT")
        .ok()
        .and_then(|v| v.parse().ok())
        .unwrap_or(8080);

    tracing::info!("Conectando a PostgreSQL...");
    let pool = PgPoolOptions::new()
        .max_connections(10)
        .acquire_timeout(Duration::from_secs(10))
        .connect(&database_url)
        .await?;

    let repository = Arc::new(PgRaceRepository::new(pool));
    repository.run_migrations().await?;
    tracing::info!("Migraciones SQL verificadas.");

    let service = RaceService::new(repository);
    let app = build_router(service);

    let addr = SocketAddr::from(([0, 0, 0, 0], port));
    tracing::info!("Servidor Carreras de Trineos escuchando en http://{addr}");

    let listener = tokio::net::TcpListener::bind(addr).await?;
    axum::serve(listener, app).await?;

    Ok(())
}
