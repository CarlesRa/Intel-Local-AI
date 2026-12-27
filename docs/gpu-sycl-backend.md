# Intel GPU SYCL backend

This implemented backend builds llama.cpp release `v1.2.0` at pinned commit `7b923e60af99239b876f33c192b736623ab573cf` in `intel/oneapi-toolkit:2026.1.0-devel-ubuntu24.04`. It uses `icx`/`icpx`, enables SYCL and oneDNN integration, and builds `llama-cli` and `llama-server`. Models remain in the shared host `models/` directory and are not copied into the image.

## Host and container requirements

The validated reference setup is Fedora Linux 45 on an ASUS ExpertBook B5405CCA with Intel Core Ultra 7 255H (Arrow Lake-H), 30 GiB RAM, Intel integrated graphics, and an Intel NPU experimentally validated with OpenVINO (see the [NPU report](experiments/intel-npu-validation.md)). The host provides kernel, firmware, drivers, Intel Compute Runtime, Level Zero, and `/dev/dri` device access. The container provides oneAPI development tools, SYCL compiler/runtime, and llama.cpp; oneAPI is not installed on the host. Rootless Podman and SELinux Enforcing were validated on this system. This does not establish compatibility with other hardware or distributions.

## Build and run

From the repository root, build using the canonical image tag (also the runner default):

```bash
podman build -f containers/gpu-sycl/Containerfile -t localhost/intel-local-ai/gpu-sycl:2026.1 .
```

Check device discovery:

```bash
./scripts/run-gpu-sycl.sh qwen2.5-0.5b-instruct-q4_k_m.gguf --list-devices
```

Run with all eligible layers requested on GPU:

```bash
./scripts/run-gpu-sycl.sh qwen2.5-0.5b-instruct-q4_k_m.gguf -ngl 99 -p 'Explain local inference in one sentence.' -n 64
```

The helper reuses the built image and does not rebuild. `IMAGE_NAME` and `MODEL_DIR` can be overridden. It requires `MODEL_DIR` to contain the named model and `/dev/dri/renderD128` to exist. It maps that render node, mounts the model directory at `/models` read-only with Podman's shared SELinux label option `:z`, and passes remaining arguments to `llama-cli`.

Inference was validated on the reference system, with GPU offload requested using `-ngl 99` and GPU activity confirmed using `intel_gpu_top`. For the recorded individual CPU/GPU measurements and their limitations, see the [GPU validation report](experiments/intel-gpu-validation.md). CPU/GPU hybrid execution was also tested with `-ngl 20`; comprehensive performance evaluation remains pending.

The image also contains `llama-server`, but its runtime operation and OpenAI-compatible GPU API integration have not been validated. CPU, GPU, and NPU are independent backend paths; automatic distribution across them is not claimed. Production readiness has not been established.

## Related documentation

- [Architecture and project status](architecture.md)
- [CPU backend](cpu-backend.md)
- [Historical GPU feasibility investigation](experiments/intel-gpu-feasibility.md)
