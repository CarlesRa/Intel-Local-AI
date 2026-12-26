# Architecture

## Backend paths

CPU, Intel GPU, and Intel NPU are independent backend paths. CPU inference is implemented and validated. The llama.cpp SYCL GPU backend is implemented and validated on the reference hardware. CPU/GPU hybrid execution has been tested, but comprehensive performance evaluation remains pending. OpenVINO synthetic inference and MobileNetV2 and ResNet-50 v1.12 ONNX inference have been validated experimentally on the NPU; this does not implement a project NPU backend or establish broad model support. The project does not claim automatic distribution of inference across CPU, GPU, and NPU.

## Host and containers

The host provides the Linux kernel, firmware, drivers, and access to the relevant device nodes. On the reference NPU system, Fedora 45 used the `intel_vpu` kernel driver for PCI device `8086:7d1d`; host firmware was installed, but no OpenVINO or Intel NPU user-space packages were installed on the host. The Ubuntu 24.04 oneAPI container supplied OpenVINO 2026.1.0, Intel Linux NPU driver 1.32.1, and Level Zero loader 1.27.0 (extracted inside the container). NPU access temporarily required enabling SELinux `container_use_devices`; it was returned to `off` after the test. Permanent activation is not recommended. GPU userspace remains in its oneAPI container as described in the [GPU guide](gpu-sycl-backend.md).

The validated reference system uses Fedora Linux 45, rootless Podman, and SELinux Enforcing. Fedora is the reference platform, while the architecture is intended to remain distribution-agnostic. Compatibility beyond the validated setup is not implied.

## Orchestration and validation limits

Podman is used to build and run the CPU and GPU containers. `compose.yaml` currently defines no services, so Compose orchestration is not configured. The GPU image includes a compiled `llama-server`, but its runtime operation and OpenAI-compatible GPU API integration have not been validated. Production readiness has not been established.

See the [CPU backend](cpu-backend.md), [GPU SYCL backend](gpu-sycl-backend.md), [GPU validation report](experiments/intel-gpu-validation.md), and [NPU validation report](experiments/intel-npu-validation.md).
