#!/usr/bin/env bash
set -euo pipefail

image=${IMAGE_NAME:-intel-local-ai/cpu:latest}
container=${CONTAINER_NAME:-intel-local-ai-cpu}
model_dir=${MODEL_DIR:-"$PWD/models"}
host_port=${PORT:-8080}
bind_address=${BIND_ADDRESS:-127.0.0.1}

if [[ ! -d $model_dir ]]; then
  printf 'Model directory does not exist: %s\n' "$model_dir" >&2
  exit 1
fi
if [[ -z ${MODEL_PATH:-} ]]; then
  printf 'Set MODEL_PATH to a GGUF filename inside the mounted model directory.\n' >&2
  exit 1
fi
if [[ ! -f $model_dir/$MODEL_PATH ]]; then
  printf 'Model file does not exist: %s/%s\n' "$model_dir" "$MODEL_PATH" >&2
  exit 1
fi

podman run --rm --name "$container" --userns=keep-id \
  -p "${bind_address}:${host_port}:${PORT:-8080}" \
  -v "${model_dir}:/models:ro,Z" \
  -e MODEL_PATH="/models/${MODEL_PATH}" \
  -e HOST=0.0.0.0 -e PORT="${PORT:-8080}" \
  -e CTX_SIZE="${CTX_SIZE:-4096}" -e THREADS="${THREADS:-8}" \
  -e BATCH_SIZE="${BATCH_SIZE:-512}" "$image"
