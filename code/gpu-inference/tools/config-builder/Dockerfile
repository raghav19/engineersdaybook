# config-builder as an image: the script and the locked packages. Flow: ../../justfile, recipe config
# uv 0.13.10, Python 3.13
FROM ghcr.io/astral-sh/uv:0.13.10-python3.13-trixie-slim@sha256:00e2b362982a5ce19eb3a51453ed76af92ccaaedccc0236fae83b27d994ae0f3
WORKDIR /app
COPY pyproject.toml uv.lock ./
RUN uv sync --locked
COPY config_builder.py ./
ENTRYPOINT ["/app/.venv/bin/python", "/app/config_builder.py"]
