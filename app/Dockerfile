# Container image for Google Cloud Run (also runs anywhere Docker does).
FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PORT=8080

WORKDIR /app

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY . .

# Cloud Run tells the container which port to listen on through $PORT.
CMD exec gunicorn --bind 0.0.0.0:$PORT --workers 2 --timeout 120 app:app
