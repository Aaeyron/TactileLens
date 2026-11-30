# ==============================================================================
# TactileLens - Multi-Service Production Dockerfile for Render Free
# Combines:
# 1. Node.js 22 Express Backend (Public Gateway)
# 2. Python 3.11+ FastAPI AI Service (Internal Proxy on 127.0.0.1:8000)
# 3. Liblouis 3.38.0 built from the official release (/opt/liblouis)
# ==============================================================================

# ------------------------------------------------------------------------------
# Liblouis: the AI service needs the version it is tested with and the app
# bundles (3.38.0). Debian bookworm's liblouis-bin is older and its
# lou_translate has no --display-table, so every translation failed and
# scans came back without Braille.
# ------------------------------------------------------------------------------
FROM debian:bookworm-slim AS liblouis

ARG LIBLOUIS_VERSION=3.38.0
ARG LIBLOUIS_SHA256=afb26096b18b17f43e6055e6a79ce0058eb9dbdcdcc4597522dcd7f11915ec16

# m4 is needed by the tables step: make regenerates nl-chardefs.uti and
# nl-NL-g0.utb with m4 (they depend on the Makefile configure writes), and
# build-essential does not include it.
RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential \
    pkg-config \
    m4 \
    curl \
    ca-certificates \
    && rm -rf /var/lib/apt/lists/*

# One step per RUN, so a failed build names the step that failed.
WORKDIR /build
RUN curl -fsSL -o liblouis.tar.gz \
      "https://github.com/liblouis/liblouis/releases/download/v${LIBLOUIS_VERSION}/liblouis-${LIBLOUIS_VERSION}.tar.gz" \
    && echo "${LIBLOUIS_SHA256}  liblouis.tar.gz" | sha256sum -c - \
    && tar -xzf liblouis.tar.gz

WORKDIR /build/liblouis-${LIBLOUIS_VERSION}
RUN ./configure --prefix=/opt/liblouis --without-yaml --disable-static
RUN make -j2
RUN make install

# ------------------------------------------------------------------------------
# Application image
# ------------------------------------------------------------------------------
FROM node:22-bookworm-slim

# Prevent interactive prompts during apt installs
ENV DEBIAN_FRONTEND=noninteractive

# Install Python, venv and curl
RUN apt-get update && apt-get install -y --no-install-recommends \
    python3 \
    python3-pip \
    python3-venv \
    curl \
    ca-certificates \
    && rm -rf /var/lib/apt/lists/*

# Liblouis 3.38.0 (lou_translate, the library and its tables)
COPY --from=liblouis /opt/liblouis /opt/liblouis
RUN echo /opt/liblouis/lib > /etc/ld.so.conf.d/liblouis.conf && ldconfig

# Set up isolated Python virtual environment (PEP 668 compliant)
RUN python3 -m venv /opt/venv
ENV PATH="/opt/venv/bin:$PATH"

WORKDIR /app

# 1. Install Python dependencies
COPY ai_service/requirements.txt /app/ai_service/requirements.txt
RUN pip install --no-cache-dir -r /app/ai_service/requirements.txt

# 2. Install Node.js dependencies
COPY backend/package*.json /app/backend/
WORKDIR /app/backend
RUN npm ci --omit=dev

# 3. Copy application code
WORKDIR /app
COPY ai_service/ /app/ai_service/
COPY backend/ /app/backend/
COPY start.sh /app/start.sh

# Ensure storage directories exist and entrypoint is executable
RUN mkdir -p /app/backend/uploads/materials /app/ai_service/uploads && \
    chmod +x /app/start.sh

# Production default environment configuration
ENV NODE_ENV=production \
    PORT=5000 \
    PADDLEOCR_ENGINE=official_api \
    LIBLOUIS_ROOT=/opt/liblouis \
    LIBLOUIS_TRANSLATE=/opt/liblouis/bin/lou_translate \
    AI_SERVICE_URL=http://127.0.0.1:8000 \
    AI_SCAN_TIMEOUT_MS=92000 \
    PADDLEOCR_API_DEADLINE_SECONDS=85

# Fail the build, instead of deploying an image that returns scans without
# Braille, unless Liblouis gives the expected UEB and Nemeth cells.
RUN cd /app/ai_service && python3 -m services.braille.runtime_check

EXPOSE 5000

ENTRYPOINT ["/app/start.sh"]
