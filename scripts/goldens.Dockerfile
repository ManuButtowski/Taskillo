# Imagen para generar las referencias de los golden tests en Linux, con la misma
# versión de Flutter que la CI (.github/workflows/ci.yml). La etiqueta
# ghcr.io/cirruslabs/flutter:3.50.1 no existe (2026-12-10), así que se instala
# Flutter sobre Ubuntu (alternativa prevista en la tarea T002 de la spec 005).
FROM ubuntu:24.04

ARG FLUTTER_VERSION=3.50.1

RUN apt-get update \
 && apt-get install -y --no-install-recommends git curl unzip xz-utils ca-certificates \
 && rm -rf /var/lib/apt/lists/*

RUN git clone --depth 1 --branch "${FLUTTER_VERSION}" https://github.com/flutter/flutter.git /opt/flutter \
 && git config --global --add safe.directory /opt/flutter

ENV PATH="/opt/flutter/bin:${PATH}"

RUN flutter config --no-analytics \
 && flutter --version \
 && flutter precache --no-android --no-ios
