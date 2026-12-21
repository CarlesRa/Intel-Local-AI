# Intel Local AI

Intel Local AI is an open source project for running and managing local AI inference on Linux systems with Intel hardware, including laptops without a discrete GPU.

## Goals

- Support CPU, Intel integrated GPU, and Intel NPU as distinct inference backends.
- Use Podman, with rootless operation as the preferred setup.
- Keep kernel drivers and firmware on the host while placing inference applications and runtimes in containers.
- Start with Fedora as a reference platform while keeping the design distribution-independent.
- Detect real device and runtime availability without changing the host.

## Architecture

The host provides Linux, kernel drivers, firmware, and GPU/NPU device nodes. Future containers will provide CPU inference, GPU inference through a compatible backend such as SYCL, and NPU inference through a compatible runtime such as OpenVINO. Podman is the container runtime; Compose orchestration is planned for a later phase. See [docs/architecture.md](docs/architecture.md).

## Initial requirements

The hardware doctor requires Bash and a Linux host. Optional system tools are reported when present; no packages, network access, or root privileges are required. Podman, Intel GPU/NPU devices, and runtime tools are optional.

## Hardware doctor

Run the read-only diagnostic with:

```bash
./scripts/doctor.sh
```

It reports host details, Intel PCI devices and associated drivers, DRM and accelerator device access, available OpenCL/OpenVINO indicators, and Podman status. Missing optional hardware or tools does not make the diagnostic fail. GPU or NPU detection does not guarantee that a compatible inference backend is installed or functional. The script does not install packages, change drivers or settings, or launch containers.

## Development status

The CPU inference backend is the first functional inference implementation. GPU and NPU backends, model downloads performed by the project, and Compose orchestration are not implemented. See [docs/cpu-backend.md](docs/cpu-backend.md) for setup and usage.

## License

This project is licensed under the Apache License 2.0. See [LICENSE](LICENSE) for the full license text.
