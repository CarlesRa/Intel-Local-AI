#!/usr/bin/env bash
set -euo pipefail
image=${IMAGE_NAME:-localhost/intel-local-ai/gpu-sycl:2026.1}
model_dir=${MODEL_DIR:-"$PWD/models"}
if (($# < 1)); then echo "Usage: $0 MODEL.gguf [llama-cli arguments...]" >&2; exit 2; fi
model=$1; shift
[[ -d $model_dir ]] || { echo "Model directory does not exist: $model_dir" >&2; exit 1; }
[[ -f $model_dir/$model ]] || { echo "Model does not exist: $model_dir/$model" >&2; exit 1; }
[[ -e /dev/dri/renderD128 ]] || { echo "Missing /dev/dri/renderD128" >&2; exit 1; }
exec podman run --rm --device /dev/dri/renderD128 \
  -v "${model_dir}:/models:ro,z" -e SYCL_DEVICE_FILTER=level_zero:gpu \
  "$image" -m "/models/$model" "$@"
