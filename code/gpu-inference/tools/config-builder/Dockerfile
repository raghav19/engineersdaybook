# config-builder as one binary in a distroless image. Flow: ../../justfile, recipe config
# Build: uv 0.13.10 and Python 3.13. PyInstaller and the packages come from uv.lock.
FROM ghcr.io/astral-sh/uv:0.13.10-python3.13-trixie-slim@sha256:00e2b362982a5ce19eb3a51453ed76af92ccaaedccc0236fae83b27d994ae0f3 AS build
# PyInstaller reads the libraries of the binary with objdump.
RUN apt-get update && apt-get install -y --no-install-recommends binutils && rm -rf /var/lib/apt/lists/*
WORKDIR /src
COPY pyproject.toml uv.lock config_builder.py ./
RUN uv run --locked --group build pyinstaller --onefile --name config-builder config_builder.py

# Run: glibc and the binary. No shell, no Python, no package manager.
FROM gcr.io/distroless/cc-debian13@sha256:d3060f1f46d2e4b2e11b5dfc1244df4402ec9f3e3cc2ecca5eae6bd1ee76890a
COPY --from=build /src/dist/config-builder /config-builder
ENTRYPOINT ["/config-builder"]
