//! Pruebas unitarias puras de la capa `business/` usando un repositorio en memoria.
//!
//! Se ejecutan con `cargo test` SIN levantar PostgreSQL ni servidor HTTP.

use std::collections::HashMap;
use std::sync::Arc;

use async_trait::async_trait;
use chrono::{Duration, Utc};
use tokio::sync::RwLock;
use uuid::Uuid;

use crate::business::models::{
    f1_points_for_position, BatchItemStatus, DomainError, Lap, NewLapCommand, RecordLapOutcome,
    MIN_VALID_LAP_MS,
};
use crate::business::repository::RaceRepository;
use crate::business::service::RaceService;

/// Repositorio en memoria para probar `RaceService` de forma aislada y determinista.
#[derive(Default)]
struct InMemoryRaceRepository {
    laps: RwLock<HashMap<Uuid, Lap>>,
}

impl InMemoryRaceRepository {
    async fn len(&self) -> usize {
        self.laps.read().await.len()
    }
}

#[async_trait]
impl RaceRepository for InMemoryRaceRepository {
    async fn find_lap_by_id(&self, id: Uuid) -> Result<Option<Lap>, DomainError> {
        Ok(self.laps.read().await.get(&id).cloned())
    }

    async fn insert_lap(&self, lap: &Lap) -> Result<bool, DomainError> {
        let mut guard = self.laps.write().await;
        if guard.contains_key(&lap.id) {
            return Ok(false);
        }
        guard.insert(lap.id, lap.clone());
        Ok(true)
    }

    async fn list_laps(&self, track_id: Option<&str>) -> Result<Vec<Lap>, DomainError> {
        let guard = self.laps.read().await;
        Ok(guard
            .values()
            .filter(|lap| track_id.map_or(true, |t| lap.track_id == t))
            .cloned()
            .collect())
    }
}

fn sample_cmd(id: Uuid, driver_id: &str, driver_name: &str, track_id: &str, lap_ms: i64) -> NewLapCommand {
    NewLapCommand {
        id,
        driver_id: driver_id.into(),
        driver_name: driver_name.into(),
        track_id: track_id.into(),
        lap_ms,
        recorded_at: Some(Utc::now()),
    }
}

#[tokio::test]
async fn records_valid_lap_above_minimum_threshold() {
    let repo = Arc::new(InMemoryRaceRepository::default());
    let service = RaceService::new(repo.clone());
    let lap_id = Uuid::new_v4();

    let outcome = service
        .record_lap(sample_cmd(lap_id, "mateo_red", "Mateo Blitz", "glaciar_alpino", 48_520))
        .await
        .expect("vuelta válida debe registrarse");

    match outcome {
        RecordLapOutcome::Created(lap) => {
            assert_eq!(lap.id, lap_id);
            assert_eq!(lap.lap_ms, 48_520);
        }
        other => panic!("se esperaba Created, se obtuvo {other:?}"),
    }
    assert_eq!(repo.len().await, 1);
}

#[tokio::test]
async fn rejects_lap_below_minimum_ms_to_prevent_cheats() {
    let repo = Arc::new(InMemoryRaceRepository::default());
    let service = RaceService::new(repo.clone());

    let err = service
        .record_lap(sample_cmd(
            Uuid::new_v4(),
            "mateo_red",
            "Mateo Blitz",
            "glaciar_alpino",
            39_999,
        ))
        .await
        .expect_err("tiempo inferior a 40000 ms debe rechazarse");

    assert_eq!(
        err,
        DomainError::InvalidLapTime {
            lap_ms: 39_999,
            min_lap_ms: MIN_VALID_LAP_MS,
        }
    );
    assert_eq!(repo.len().await, 0);
}

#[tokio::test]
async fn enforces_idempotency_by_uuid_without_duplicating() {
    let repo = Arc::new(InMemoryRaceRepository::default());
    let service = RaceService::new(repo.clone());
    let same_id = Uuid::new_v4();

    let first = service
        .record_lap(sample_cmd(same_id, "lucas_green", "Lucas Drift", "bosque_nevado", 52_100))
        .await
        .unwrap();
    let second = service
        .record_lap(sample_cmd(same_id, "lucas_green", "Lucas Drift", "bosque_nevado", 52_100))
        .await
        .unwrap();

    assert!(matches!(first, RecordLapOutcome::Created(_)));
    assert!(matches!(second, RecordLapOutcome::AlreadyExists(_)));
    assert_eq!(repo.len().await, 1, "no debe duplicar el registro con el mismo UUID");
}

#[tokio::test]
async fn sync_batch_handles_valid_duplicate_and_invalid_entries_independently() {
    let repo = Arc::new(InMemoryRaceRepository::default());
    let service = RaceService::new(repo.clone());

    let existing_id = Uuid::new_v4();
    let new_id_1 = Uuid::new_v4();
    let new_id_2 = Uuid::new_v4();
    let invalid_id = Uuid::new_v4();

    // Precargamos una vuelta para probar idempotencia en el lote.
    service
        .record_lap(sample_cmd(existing_id, "sofia_pink", "Sofia Frost", "volcan_helado", 50_000))
        .await
        .unwrap();

    let summary = service
        .sync_batch(vec![
            sample_cmd(existing_id, "sofia_pink", "Sofia Frost", "volcan_helado", 50_000),
            sample_cmd(new_id_1, "tobi_blue", "Tobi Turbo", "volcan_helado", 49_300),
            sample_cmd(invalid_id, "bruno_yellow", "Bruno Nitro", "volcan_helado", 12_000),
            sample_cmd(new_id_2, "valeria_purple", "Valeria Shadow", "volcan_helado", 47_800),
        ])
        .await;

    assert_eq!(summary.total, 4);
    assert_eq!(summary.accepted, 2);
    assert_eq!(summary.duplicates, 1);
    assert_eq!(summary.rejected, 1);
    assert_eq!(summary.results[0].status, BatchItemStatus::Duplicate);
    assert_eq!(summary.results[1].status, BatchItemStatus::Created);
    assert_eq!(summary.results[2].status, BatchItemStatus::Rejected);
    assert_eq!(summary.results[3].status, BatchItemStatus::Created);
    assert_eq!(repo.len().await, 3);
}

#[tokio::test]
async fn leaderboard_sorts_by_best_lap_and_awards_f1_points() {
    let repo = Arc::new(InMemoryRaceRepository::default());
    let service = RaceService::new(repo);

    // 12 pilotos en la misma pista con tiempos desordenados.
    let times_ms = [
        ("d05", "Piloto 5", 50_000),
        ("d01", "Piloto 1", 41_000),
        ("d03", "Piloto 3", 45_000),
        ("d02", "Piloto 2", 43_000),
        ("d04", "Piloto 4", 47_000),
        ("d06", "Piloto 6", 52_000),
        ("d07", "Piloto 7", 54_000),
        ("d08", "Piloto 8", 56_000),
        ("d09", "Piloto 9", 58_000),
        ("d10", "Piloto 10", 60_000),
        ("d11", "Piloto 11", 62_000),
        ("d12", "Piloto 12", 64_000),
    ];

    for (did, name, ms) in times_ms {
        service
            .record_lap(sample_cmd(Uuid::new_v4(), did, name, "glaciar_alpino", ms))
            .await
            .unwrap();
    }

    // Piloto 2 hace una segunda vuelta todavía más rápida (40 500 ms -> debe quedar 1ro).
    service
        .record_lap(sample_cmd(Uuid::new_v4(), "d02", "Piloto 2", "glaciar_alpino", 40_500))
        .await
        .unwrap();

    let board = service
        .get_leaderboard(Some("glaciar_alpino"), None)
        .await
        .unwrap();

    assert_eq!(board.len(), 12);
    assert_eq!(board[0].driver_id, "d02");
    assert_eq!(board[0].best_lap_ms, 40_500);
    assert_eq!(board[0].laps_count, 2);
    assert_eq!(board[0].position, 1);

    let expected_points = [25, 18, 15, 12, 10, 8, 6, 4, 2, 1, 0, 0];
    let actual_points: Vec<u32> = board.iter().map(|e| e.points).collect();
    assert_eq!(actual_points, expected_points);
    assert_eq!(f1_points_for_position(1), 25);
    assert_eq!(f1_points_for_position(11), 0);
}

#[tokio::test]
async fn leaderboard_filters_by_track_and_updated_after() {
    let repo = Arc::new(InMemoryRaceRepository::default());
    let service = RaceService::new(repo.clone());

    let older_time = Utc::now() - Duration::minutes(10);
    let cutoff = Utc::now() - Duration::minutes(5);
    let newer_time = Utc::now();

    repo.insert_lap(&Lap {
        id: Uuid::new_v4(),
        driver_id: "mateo_red".into(),
        driver_name: "Mateo Blitz".into(),
        track_id: "glaciar_alpino".into(),
        lap_ms: 46_000,
        recorded_at: older_time,
        updated_at: older_time,
    })
    .await
    .unwrap();

    repo.insert_lap(&Lap {
        id: Uuid::new_v4(),
        driver_id: "sofia_pink".into(),
        driver_name: "Sofia Frost".into(),
        track_id: "glaciar_alpino".into(),
        lap_ms: 48_000,
        recorded_at: newer_time,
        updated_at: newer_time,
    })
    .await
    .unwrap();

    repo.insert_lap(&Lap {
        id: Uuid::new_v4(),
        driver_id: "lucas_green".into(),
        driver_name: "Lucas Drift".into(),
        track_id: "bosque_nevado".into(),
        lap_ms: 45_000,
        recorded_at: newer_time,
        updated_at: newer_time,
    })
    .await
    .unwrap();

    let delta = service
        .get_leaderboard(Some("glaciar_alpino"), Some(cutoff))
        .await
        .unwrap();

    assert_eq!(delta.len(), 1);
    assert_eq!(delta[0].driver_id, "sofia_pink");
    // Mantiene su posición real (#2) y puntos F1 (18) respecto a Mateo (#1) en la pista.
    assert_eq!(delta[0].position, 2);
    assert_eq!(delta[0].points, 18);
}
