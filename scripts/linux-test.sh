#!/usr/bin/env bash
# Ejecuta tests de la app en Linux (la plataforma de la CI) con Docker y la misma imagen que
# scripts/goldens.sh. Para los tests que dependen de las métricas de la letra (accesibilidad,
# contraste, recortes), que pueden pasar en Windows y fallar en la CI. No escribe nada en el
# repositorio.
#
# Uso, desde la raíz del repositorio (Git Bash o Linux):
#   scripts/linux-test.sh test/features/accesibilidad_test.dart
#   scripts/linux-test.sh test/features/social --plain-name "amigo"
set -euo pipefail

FLUTTER_VERSION=3.50.1
IMAGE="taskillo-goldens:${FLUTTER_VERSION}"

cd "$(dirname "$0")/.."
if ROOT=$(pwd -W 2>/dev/null); then :; else ROOT=$(pwd); fi

if [ "$#" -eq 0 ]; then
  echo "Uso: scripts/linux-test.sh <ficheros o carpetas de apps/app/test> [opciones de flutter test]" >&2
  exit 2
fi

if ! docker image inspect "$IMAGE" >/dev/null 2>&1; then
  echo "Construyendo $IMAGE (solo la primera vez)..."
  docker build -t "$IMAGE" --build-arg "FLUTTER_VERSION=${FLUTTER_VERSION}" \
    -f scripts/goldens.Dockerfile scripts
fi

MSYS_NO_PATHCONV=1 docker run --rm \
  -v "${ROOT}:/repo:ro" \
  -v taskillo-goldens-pub-cache:/root/.pub-cache \
  "$IMAGE" bash -c '
    set -euo pipefail
    mkdir -p /tmp/repo
    cd /repo
    tar --exclude=./.git --exclude=node_modules --exclude=.dart_tool \
        --exclude=./apps/app/build --exclude=./apps/app/windows \
        --exclude=./apps/app/android -cf - . | tar -xf - -C /tmp/repo
    cd /tmp/repo/apps/app
    flutter pub get >/dev/null
    flutter test --exclude-tags golden "$@"
  ' linux-test "$@"
