FROM python:3.11-slim

# System deps for bcrypt / building wheels
RUN apt-get update && apt-get install -y --no-install-recommends \
    gcc \
    python3-dev \
    libffi-dev \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

# Install Python deps first (better layer caching)
COPY requirements.txt .
RUN pip install --no-cache-dir --upgrade pip \
    && pip install --no-cache-dir -r requirements.txt

# Copy app
COPY . .

# Data volume for SQLite (persisted via Docker volume)
RUN mkdir -p /app/data

# Healthcheck — just check TCP port is listening (any HTTP status = healthy)
# Uses $PORT env (default 38237)
HEALTHCHECK --interval=30s --timeout=5s --retries=3 --start-period=30s \
    CMD sh -c 'python -c "import os,socket,sys; p=int(os.getenv(\"PORT\",\"38237\")); s=socket.socket(); s.settimeout(3); s.connect((\"127.0.0.1\", p)); sys.exit(0)"' || exit 1

EXPOSE 38237

# Apply DB migrations (best-effort, non-blocking) then start server.
# websocket_app.py is the canonical entry (re-exports backend.app.main).
CMD ["sh", "-c", "alembic upgrade head 2>/dev/null || echo 'alembic: no migrations or DB not ready'; python websocket_app.py"]
