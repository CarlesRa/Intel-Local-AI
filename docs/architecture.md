# Architecture

## Host

The Linux host provides the kernel, firmware, Intel drivers, and GPU/NPU device nodes. Drivers and firmware remain host responsibilities; containers do not install or modify them.

## Containers

Future inference applications will be separated by backend:

- CPU inference.
- Intel GPU inference, with a compatible backend such as SYCL.
- Intel NPU inference, with a compatible runtime such as OpenVINO.

These are separate backend paths. The project does not assume that one inference can automatically distribute operations across CPU, GPU, and NPU.

## Orchestration

Podman is the planned container runtime, with rootless operation preferred and SELinux left enabled. Compose orchestration may be introduced in a later phase. No inference services are defined yet.
