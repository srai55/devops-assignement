# ---- Stage 1: build. Install the Python packages into a separate folder. ----
FROM python:3.12-alpine AS build
WORKDIR /build
COPY requirements.txt .
RUN pip install --no-cache-dir --prefix=/install -r requirements.txt

# ---- Stage 2: run. Copy only what is needed, so the image stays small. ----
FROM python:3.12-alpine
# A normal user with no password: the app must not run as root.
RUN addgroup -S app && adduser -S -G app app
WORKDIR /app
COPY --from=build /install /usr/local
COPY app.py .
USER app
EXPOSE 5000
ENV PYTHONUNBUFFERED=1
# Healthy only when the app can also reach the database.
HEALTHCHECK --interval=10s --timeout=5s --start-period=10s --retries=3 \
  CMD wget -qO- http://127.0.0.1:5000/api/ready || exit 1
# gunicorn is a production web server; logs go to stdout so "docker logs" shows them.
# --preload loads the app first, so a missing setting stops the container with exit code 1.
CMD ["gunicorn", "--preload", "--bind", "0.0.0.0:5000", "--workers", "2", "--access-logfile", "-", "app:app"]
