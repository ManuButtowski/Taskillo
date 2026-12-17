#!/usr/bin/env bash
# Genera (o comprueba) las imágenes de referencia de los golden tests de la app en
# Linux, la plataforma de la CI, con Docker y la misma versión de Flutter que
# .github/workflows/ci.yml. Nunca se generan en Windows (principio IX).
#
# Uso, desde la raíz del repositorio (Git Bash o Linux):
#   scripts/goldens.sh                 # regenera todas las referencias (--update-goldens)
#   scripts/goldens.sh --check         # solo compara, sin escribir nada, y además corre en Linux
#                                      # test/features/accesibilidad_test.dart (contraste y
#                                      # recortes dependen de las métricas de la letra)
#   scripts/goldens.sh test/goldens/tema_golden_test.dart   # un fichero concreto
#
# El repositorio se copia dentro del contenedor (sin .git, node_modules, .dart_tool ni
# build) para no pisar la configuración de Windows; algunos tests leen ficheros de fuera
# de apps/app (packages/contrato/casos, specs/). Al terminar se copian de vuelta solo
# los PNG nuevos de apps/app/test.
set -euo pipefail

FLUTTER_VERSION=3.50.1
IMAGE="taskillo-goldens:${FLUTTER_VERSION}"

cd "$(dirname "$0")/.."
# En Git Bash, Docker Desktop necesita la ruta de Windows (C:/...).
if ROOT=$(pwd -W 2>/dev/null); then :; else ROOT=$(pwd); fi

MODE=update
ARGS=()
for a in "$@"; do
  case "$a" in
    --check) MODE=check ;;
    *) ARGS+=("$a") ;;
  esac
done

if ! docker image inspect "$IMAGE" >/dev/null 2>&1; then
  echo "Construyendo $IMAGE (solo la primera vez)..."
  docker build -t "$IMAGE" --build-arg "FLUTTER_VERSION=${FLUTTER_VERSION}" \
    -f scripts/goldens.Dockerfile scripts
fi

MSYS_NO_PATHCONV=1 docker run --rm \
  -v "${ROOT}:/repo" \
  -v taskillo-goldens-pub-cache:/root/.pub-cache \
  -e MODE="$MODE" \
  -e HOST_UID="$(id -u)" -e HOST_GID="$(id -g)" \
  "$IMAGE" bash -c '
    set -euo pipefail
    mkdir -p /tmp/repo
    cd /repo
    tar --exclude=./.git --exclude=node_modules --exclude=.dart_tool \
        --exclude=./apps/app/build --exclude=./apps/app/windows \
        --exclude=./apps/app/android -cf - . | tar -xf - -C /tmp/repo
    cd /tmp/repo/apps/app
    touch /tmp/marca
    flutter pub get >/dev/null
    if [ "$MODE" = update ]; then
      flutter test --tags golden --update-goldens "$@"
      find test -name "*.png" -newer /tmp/marca -print \
        -exec cp --parents {} /repo/apps/app/ \;
      find test -name "*.png" -newer /tmp/marca \
        -exec chown "$HOST_UID:$HOST_GID" /repo/apps/app/{} \; 2>/dev/null || true
    else
      flutter test --tags golden "$@"
      # Guardia (CI del PR #13 y del PR #22): la pauta de contraste y los recortes con
      # letra grande dependen de las métricas de Linux; pasar en Windows no basta.
      if [ "$#" -eq 0 ]; then
        flutter test test/features/accesibilidad_test.dart
      fi
    fi
  ' goldens "${ARGS[@]+"${ARGS[@]}"}"
