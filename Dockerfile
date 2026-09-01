FROM python:3.11-slim

# Нужны для bcrypt
RUN apt-get update && apt-get install -y --no-install-recommends \
    gcc \
    python3-dev \
    libffi-dev \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY . .

# Создаем папку для базы, если её нет в репозитории
RUN mkdir -p /app/data

EXPOSE 1337

CMD ["python", "app.py"]