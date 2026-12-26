# Intel Local AI

Intel Local AI explores local inference on Linux systems with Intel hardware, including laptops without a discrete GPU. Fedora is the reference platform; the long-term architecture remains distribution-agnostic.

## Project status

- **CPU:** llama.cpp CPU inference is implemented and validated.
- **Intel GPU:** llama.cpp SYCL inference is implemented and validated on the reference hardware.
- **CPU/GPU hybrid:** tested; comprehensive performance evaluation is pending.
- **Intel NPU:** OpenVINO synthetic inference plus MobileNetV2 and ResNet-50 v1.12 ONNX inference are validated experimentally on the reference system; an independent general-purpose NPU backend is not implemented.
- **GPU server/API:** `llama-server` is compiled, but runtime operation and OpenAI-compatible GPU API integration are not yet validated.
- **Production readiness:** not established.

CPU, GPU, and NPU are independent backend paths. The project does not claim automatic distribution of inference across these devices. See [architecture](docs/architecture.md), the [CPU backend](docs/cpu-backend.md), and the [GPU SYCL backend](docs/gpu-sycl-backend.md). Validation evidence is recorded in the [GPU report](docs/experiments/intel-gpu-validation.md) and [NPU report](docs/experiments/intel-npu-validation.md).

## Architecture

The host provides the Linux kernel, firmware, drivers, and device access. Containers provide backend development tools and inference runtimes. GPU oneAPI and NPU OpenVINO/user-space components were tested in containers; neither was installed on the host. NPU access temporarily required the SELinux `container_use_devices` boolean, which was restored to off after testing. See [architecture](docs/architecture.md) for details.

## Hardware doctor

The read-only diagnostic requires Bash and Linux:

```bash
./scripts/doctor.sh
```

It reports host details, Intel PCI devices and associated drivers, DRM and accelerator device access, available OpenCL/OpenVINO indicators, and Podman status. Hardware or runtime detection does not establish inference readiness. The script does not install packages, change drivers or settings, or launch containers.

## Orchestration

Podman is used to run the backends. Compose orchestration is not configured; `compose.yaml` currently defines no services.

## License

This project is licensed under the Apache License 2.0. See [LICENSE](LICENSE) for the full license text.
