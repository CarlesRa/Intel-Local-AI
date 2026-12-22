# Experimental Intel GPU SYCL backend

This backend builds llama.cpp at pinned commit `53e4a1a6f88a40e9046d23f43b28e9d6c32b8ee` in Intel's oneAPI 2026.1 development image. It uses `icx`/`icpx`, enables SYCL and oneDNN integration, and provides `llama-cli` and `llama-server`. The CPU backend and shared `models/` store remain independent. Models are never copied into the image.

## Host requirements

Linux with rootless Podman, Intel GPU kernel/runtime support, `/dev/dri/renderD128`, and permission to access that render node. The validated setup used Fedora 45, Intel Compute Runtime and Level Zero on the host, with SELinux enforcing. No oneAPI host installation, driver changes, privileged mode, or host configuration changes are required.

## Build and run

From repository root, build once:

```bash
podman build -f containers/gpu-sycl/Containerfile -t localhost/intel-local-ai/gpu-sycl:2026.1 .
```

Check device discovery:

```bash
./scripts/run-gpu-sycl.sh qwen2.5-0.5b-instruct-q4_k_m.gguf --list-devices
```

Request all eligible layers on GPU and generate a short response:

```bash
./scripts/run-gpu-sycl.sh qwen2.5-0.5b-instruct-q4_k_m.gguf -ngl 99 -p 'Explain local inference in one sentence.' -n 64
```

Review llama.cpp logs for SYCL device selection and layer buffer/allocation messages showing layers assigned to the GPU. Device visibility alone does not establish offloading; successful SYCL compilation does not establish successful GPU inference. Treat inference as validated only after this model executes and logs confirm GPU layer allocation. The server binary is available in the image for direct Podman invocation when needed.

The helper reuses the built image and does not rebuild. Override `IMAGE_NAME` or `MODEL_DIR` as needed. Additional arguments are passed to `llama-cli`.

## Model storage and SELinux

The helper mounts the repository model directory at `/models` read-only and uses Podman's shared SELinux label option `:z`. This permits rootless containers to share access to the model directory while SELinux stays enforcing. Keep the model in the single shared host store; the image contains no model files.

## Limitations

This is experimental and validated only as a toolchain build on the stated reference environment. Compatibility with other GPUs, drivers, and models is not established. GPU discovery and actual offload must be checked on the target host; performance and inference correctness are not claimed until model execution is confirmed.
