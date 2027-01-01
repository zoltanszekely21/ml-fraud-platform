# Distroless Python base, minimal CVE surface.
FROM python:3.11-slim AS builder
WORKDIR /app
COPY pyproject.toml .
RUN pip install --no-cache-dir --target=/app/deps .

FROM gcr.io/distroless/python3-debian12:nonroot
WORKDIR /app
COPY --from=builder /app/deps /app/deps
COPY src/ /app/src/
ENV PYTHONPATH=/app/deps:/app/src
ENV PORT=8080
USER nonroot
EXPOSE 8080
ENTRYPOINT ["python", "-m", "scoring_api.main"]
