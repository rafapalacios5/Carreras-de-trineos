# Stage 1: Compilación del binario Rust (optimizado para caché de dependencias)
FROM rust:1-slim-bookworm AS builder

WORKDIR /app

RUN apt-get update && apt-get install -y --no-install-recommends \
    pkg-config \
    libssl-dev \
    ca-certificates \
    && rm -rf /var/lib/apt/lists/*

COPY Cargo.toml ./
COPY migrations ./migrations
COPY src ./src

RUN cargo build --release

# Stage 2: Imagen mínima de ejecución
FROM debian:bookworm-slim AS runtime

RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    curl \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY --from=builder /app/target/release/carreras-trineos-backend /usr/local/bin/carreras-trineos-backend

ENV PORT=8080
ENV RUST_LOG=info,tower_http=info
EXPOSE 8080

CMD ["carreras-trineos-backend"]
