# Architecture

## Backend paths

CPU, Intel GPU, and Intel NPU are independent backend paths. CPU inference is implemented and validated. The llama.cpp SYCL GPU backend is implemented and validated on the reference hardware. CPU/GPU hybrid execution has been tested, but comprehensive performance evaluation remains pending. NPU inference is not yet validated. The project does not claim automatic distribution of inference across CPU, GPU, and NPU.

## Host and containers

The host provides the Linux kernel, firmware, drivers, Intel Compute Runtime, Level Zero, and access to the relevant device nodes. Containers provide backend-specific development tools and inference runtimes. For the validated SYCL setup, the container provides Intel oneAPI development tools, the SYCL compiler/runtime, and llama.cpp; oneAPI is not installed on the host.

The validated reference system uses Fedora Linux 45, rootless Podman, and SELinux Enforcing. Fedora is the reference platform, while the architecture is intended to remain distribution-agnostic. Compatibility beyond the validated setup is not implied.

## Orchestration and validation limits

Podman is used to build and run the CPU and GPU containers. `compose.yaml` currently defines no services, so Compose orchestration is not configured. The GPU image includes a compiled `llama-server`, but its runtime operation and OpenAI-compatible GPU API integration have not been validated. Production readiness has not been established.

See the [CPU backend](cpu-backend.md), [GPU SYCL backend](gpu-sycl-backend.md), and [GPU validation report](experiments/intel-gpu-validation.md).
