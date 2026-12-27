# Intel GPU SYCL validation

This report records validated CPU, GPU, and hybrid inference on the project's reference hardware. The throughput figures are individual measurements, not statistically validated benchmarks.

## Reference system and software

- Hardware: ASUS ExpertBook B5405CCA, Intel Core Ultra 7 255H (Arrow Lake-H), Intel integrated graphics, Intel NPU present, 30 GiB RAM.
- Host: Fedora Linux 45, rootless Podman, SELinux Enforcing. The host provides kernel, firmware, drivers, Intel Compute Runtime, Level Zero, and device access.
- Container: Intel oneAPI Toolkit 2026.1 development image, SYCL compiler/runtime, and llama.cpp. oneAPI is not installed on the host.
- llama.cpp: release `v1.2.0`, commit `7b923e60af99239b876f33c192b736623ab573cf`, built with SYCL and oneDNN integration.

CPU, GPU, and NPU are independent backend paths. No automatic distribution across these devices is claimed. Fedora is the reference platform; the project architecture remains distribution-agnostic.

## Inference validation

Gemma 4 E4B Q4_0 inference was verified with CPU execution requested using `-ngl 0`, GPU execution requested using `-ngl 99`, and CPU/GPU hybrid execution tested using `-ngl 20`. GPU activity during GPU inference was confirmed with `intel_gpu_top`.

| Mode | Prompt processing | Generation |
| --- | ---: | ---: |
| CPU (`-ngl 0`) | 9.8 tokens/s | 9.3 tokens/s |
| GPU (`-ngl 99`) | 19.0 tokens/s | 9.0 tokens/s |

These are individual measurements using the same prompt and generation parameters. They do not establish a general performance advantage. Comprehensive repeatable benchmarking, including hybrid performance evaluation, remains pending.

## Current limits

- CPU inference is implemented and validated.
- Intel GPU SYCL inference is implemented and validated on this reference hardware.
- CPU/GPU hybrid execution has been tested; comprehensive performance evaluation is pending.
- Intel NPU OpenVINO validation is documented separately in the [NPU validation report](intel-npu-validation.md); it is an experimental inference path, not part of this llama.cpp GPU backend.
- `llama-server` is compiled, but runtime operation is not yet validated.
- OpenAI-compatible GPU API integration is not yet validated.
- Production readiness has not been established.

See the [GPU SYCL backend guide](../gpu-sycl-backend.md) for build and run commands and the [architecture](../architecture.md) for backend separation and host/container responsibilities.
