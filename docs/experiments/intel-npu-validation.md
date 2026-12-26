# Experimental Intel NPU validation

This report records three distinct levels of NPU evidence on the reference system: device identification, a synthetic OpenVINO execution, and inference with real ONNX models. These results validate experimental NPU access and inference; they do not establish a general-purpose project NPU backend or broad model compatibility.

## Reference system and container stack

- Host: ASUS ExpertBook B5405CCA, Fedora 45, Intel Core Ultra 7 255H (Arrow Lake-H), Intel integrated GPU, rootless Podman, SELinux Enforcing.
- NPU: Intel AI Boost, PCI ID `8086:7d1d`, kernel driver `intel_vpu`. Host firmware was installed.
- Container: Ubuntu 24.04 oneAPI container. OpenVINO 2026.1.0, Intel Linux NPU driver 1.32.1, and Level Zero loader 1.27.0 (extracted inside the container) provided the tested user-space stack.
- No OpenVINO or Intel NPU user-space driver packages were installed on the host.

The host kernel driver, firmware, and device access are host responsibilities. OpenVINO, the Intel NPU user-space driver, and Level Zero loader used for inference were inside the container. NPU device access temporarily required enabling SELinux `container_use_devices`; the boolean was restored to `off` after testing. Permanent activation is not recommended.

## Validation evidence

1. **Device detection:** The NPU was identified as `NPU` (`Intel(R) AI Boost`) through OpenVINO in the container. This confirms runtime/device visibility only; detection by itself is not inference validation.
2. **Synthetic inference:** A small in-memory ReLU model compiled for `NPU` and executed successfully with OpenVINO 2026.1.0. This verifies a basic compile-and-execute path, not compatibility with a production model.
3. **Real ONNX inference:** `mobilenetv2-7.onnx` completed inference on the Intel NPU through OpenVINO. Output shape was `(1, 1000)`, with 1000 output values and top-five scores produced. One reported inference time was **0.0193 seconds (19.3 ms)**. This is a single observed measurement, not a benchmark; no statistical performance claim or direct CPU/GPU comparison is supported.

## Limits and project status

OpenVINO synthetic inference and ONNX inference with MobileNetV2 and ResNet-50 have now been validated experimentally on this reference system. ResNet-50 has 30 measured inference iterations; the earlier MobileNetV2 time remains a single observed measurement. These tests do not implement a project NPU backend, integrate with llama.cpp, establish broad model support, or demonstrate compatibility beyond the tested container and hardware. They are not a cross-device benchmark and do not establish production readiness. CPU, GPU, and NPU backend paths remain independent; automatic routing or distribution is not provided.

## Second model: ResNet-50 v1.12

ResNet-50 was selected because its residual-network architecture differs from MobileNetV2. The public [ONNX Model Zoo model card](https://huggingface.co/onnxmodelzoo/resnet50-v1-12) documents the model and preprocessing; its listed GitHub download URL returned HTTP 404 during this test. The model was downloaded successfully from the ONNX Model Zoo's [Hugging Face mirror](https://huggingface.co/onnxmodelzoo/resnet50-v1-12/resolve/main/resnet50-v1-12.onnx) (102,576,593 bytes).

ONNX metadata was read successfully in a disposable oneAPI container:

| Tensor | Name | Shape | Type |
| --- | --- | --- | --- |
| Input | `data` | `[N, 3, 224, 224]` | float32 |
| Output | `resnetv17_dense0_fwd` | `[N, 1000]` | float32 |

The model card describes normalized RGB image tensors in NCHW layout, with spatial dimensions at least 224; its reference preprocessing resizes the shortest side to 256, center-crops 224×224, scales channels using ImageNet mean and standard deviation, and transposes HWC to CHW. This test used deterministic synthetic random float32 data with the model's expected input shape. It validates compilation and execution only, not classification accuracy.

### Historical blocked attempt

An earlier attempt used the base image with `pip` OpenVINO and installed the NPU `.deb` packages inside a disposable container. OpenVINO listed only `CPU`; `/dev/accel/accel0` was absent. Explicit compilation failed looking for `libopenvino_intel_npu_compiler.so` in the Python package. That attempt did not test model compatibility. The successful run below used the recovered container setup and exposed the NPU device.

### Runtime and compilation

- Rootless Podman image: `localhost/intel-local-ai/npu-resnet:2026.1`.
- Base image: `intel/oneapi-toolkit:2026.1.0-devel-ubuntu24.04`.
- OpenVINO: `2026.1.0-21367-63e31528c62-releases/2026/1`.
- Intel Linux NPU user-space driver: `1.32.1`.
- Level Zero loader: `1.27.0`.
- NPU compiler: bundled with the OpenVINO 2026.1 installation and Intel NPU driver stack.
- Device access: `--device /dev/accel/accel0`.

The ONNX model initially failed NPU compilation because its batch dimension was dynamic and had no upper bound. Compilation succeeded after setting the batch dimension to one before compiling:

```python
model.reshape({model.input(0): [1, 3, 224, 224]})
```

### Inference results

One initial inference validated execution and output; it was followed by five warm-up iterations. Thirty subsequent iterations used the same deterministic input. Model loading and compilation are reported separately from inference latency.

| Measurement | Result |
| --- | ---: |
| Model loading | 0.098 s |
| NPU compilation | 0.516 s |
| Warm-up iterations | 5 |
| Measured iterations | 30 |
| Mean latency | 4.251 ms |
| Median latency | 4.020 ms |
| Minimum latency | 3.106 ms |
| Maximum latency | 6.227 ms |
| P95 latency | 6.092 ms |

Output validation succeeded with shape `[1, 1000]` and finite values. Final result: `RESNET-50 NPU INFERENCE: SUCCESS`.

These are measurements from one model on one NPU in this container setup. They are not directly compared with CPU or GPU results, and they do not establish general performance or classification accuracy.

### SELinux access

SELinux remained Enforcing. The host `container_use_devices` boolean was temporarily enabled for the rootless Podman run and explicitly restored afterward; the verified final state was `container_use_devices --> off`. Permanent activation is not recommended. No host OpenVINO or NPU compiler packages, host driver changes, device permission changes, privileged containers, or SELinux disablement were used.
