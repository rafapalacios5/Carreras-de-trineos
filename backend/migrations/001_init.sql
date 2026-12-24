-- Migración inicial de PostgreSQL para Carreras de Trineos.
-- La clave primaria `id UUID` refuerza en base de datos la idempotencia
-- definida en la capa de negocio (`business/`).

CREATE TABLE IF NOT EXISTS laps (
    id UUID PRIMARY KEY,
    driver_id TEXT NOT NULL,
    driver_name TEXT NOT NULL,
    track_id TEXT NOT NULL,
    lap_ms BIGINT NOT NULL CHECK (lap_ms > 0),
    recorded_at TIMESTAMPTZ NOT NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_laps_track_lap_ms
    ON laps (track_id, lap_ms ASC);

CREATE INDEX IF NOT EXISTS idx_laps_updated_at
    ON laps (updated_at ASC);
