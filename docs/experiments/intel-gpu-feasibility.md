# Intel integrated GPU inference feasibility

> **Historical report:** The conclusions and proposed proof-of-concept steps below predate the integrated SYCL backend and subsequent hardware validation. They preserve the earlier investigation and are not current setup instructions. See the [current GPU SYCL guide](../gpu-sycl-backend.md) and [GPU validation report](intel-gpu-validation.md).

## Scope and host findings

This report evaluates a local proof of concept (PoC), not a production GPU backend. The supplied reference-system description identifies an ASUS ExpertBook with an Intel Core Ultra 7 255H CPU platform and Intel integrated graphics, PCI ID `8086:7dd1`, Fedora 45, kernel `7.3.8-300.fc45.x86_64`, and `i915`. The original sandbox observation labeled the graphics device “Arrow Lake-P”; that is retained below as the reported graphics identification, distinct from the CPU platform's Arrow Lake-H designation. This report does not independently establish the graphics architecture name.

### Execution-context clarification

The earlier inspection was run inside the Codex Desktop execution sandbox, not an unrestricted host shell. Follow-up inspection identifies an isolated `container-other` context: `systemd-detect-virt --container` returns `container-other`, PID 1 is `codex`, the process has `NoNewPrivs: 1` and no effective capabilities, UID/GID maps expose only host UID 1000 mapped to namespace UID/GID 0, and `/dev` is mounted read-only. Thus host PCI inventory and Fedora package metadata are visible, while device nodes and process credentials are constrained by the sandbox. The session has no supported route to execute commands directly in the desktop host context; `hostnamectl` cannot connect to the system bus.

Therefore, the rows below are **sandbox observations**, not fresh host checks. The previously validated host results remain the reference host baseline, but this session cannot independently re-run them. In particular, absent `/dev/dri`, lack of `render` in process groups, SELinux `Disabled`, blank `clinfo`, and Podman runtime-path failure must not be interpreted as host regressions. `getent group render` lists `carlesramos` in the host group database, while the sandbox process supplementary groups are `1000` and `65534`, illustrating credential isolation.

| Check | Sandbox observation | Previously validated host description | Assessment |
| --- | --- | --- | --- |
| Branch and tree | `main`; clean before this report update | `main`; clean | Repository state confirmed |
| OS and kernel view | Fedora Linux 45 Workstation; kernel `7.3.8-300.fc45.x86_64`; hostname `fedora` | Same | Consistent, but visible through sandbox |
| PCI device | `00:02.0`, Intel Arrow Lake-P `[8086:7dd1]` | Same | Visible and consistent |
| Kernel driver | `lspci` says `i915`; both `i915` and `xe` modules appear loaded | `i915` | Binding is visible and consistent; module inventory is sandbox-visible host kernel state |
| DRM nodes | `/dev/dri` does not exist in this read-only sandbox `/dev` | `card1`, `renderD128` | Expected isolation; no conclusion about host device nodes |
| User groups | Sandbox process groups are `carlesramos`, `nobody`; `getent` database lists `carlesramos` in `render` | In `render` | Host database is consistent; sandbox process credentials do not inherit host supplemental group |
| SELinux | `getenforce`: `Disabled`; `/sys/fs/selinux/enforce` reports `1` | `Enforcing` | Sandbox view is internally inconsistent and cannot establish host SELinux mode |
| OpenCL | `clinfo -l` produced no platform/device output | OpenCL 3.0 detects the GPU | No inference about host OpenCL; device access is masked in sandbox |
| Intel components | Intel compute runtime, OpenCL, IGC and Level Zero runtime packages are visible in RPM database | OpenCL installed | Consistent package presence; runtime execution not testable here |
| Vulkan | Vulkan loader and Mesa Vulkan drivers are visible; `vulkaninfo` is absent | Not specified | GPU availability not tested |
| SYCL / oneAPI | `oneapi-level-zero` runtime visible; `sycl-ls` absent; no oneAPI DPC++ compiler/toolkit package found | Not specified | Level Zero runtime alone does not establish a working SYCL compiler/runtime stack |
| OpenVINO | No OpenVINO packages detected in visible RPM database | Not specified | Package absence in this inventory only |
| Podman | `podman` exists, but `podman info` cannot modify `/run/user/1000/libpod` due to read-only sandbox mapping; it also reports a stale pause PID | Rootless Podman 6.2.1 | Sandbox limitation; host Podman state/device passthrough not tested |

The project contains `models/qwen2.5-0.5b-instruct-q4_k_m.gguf` (~491 MB), plus larger Gemma 4 and Qwen4 GGUF files. The Qwen2.5 0.5B Q4_K_M model is the appropriate first target for low memory pressure, and llama.cpp is already the project's model runtime. Because this sandbox masks device access, its GPU checks do not confirm or refute host inference capability.

## Confirmed capabilities and open questions

**Confirmed from upstream documentation:** llama.cpp's SYCL backend targets Intel GPUs, including built-in Arc GPUs and integrated GPUs in Core CPUs; its verified-device table names built-in Arc in Arrow Lake. Its Linux instructions describe a SYCL build and direct GGUF inference, and require Intel GPU drivers, oneAPI/DPC++ runtime, oneDPL, oneDNN and oneMKL. llama.cpp notes that integrated graphics share system memory and that devices below 80 execution units may be impractically slow. [llama.cpp SYCL documentation](https://github.com/ggml-org/llama.cpp/blob/master/docs/backend/SYCL.md)

**Not confirmed by the present host-accessible session:** actual SYCL device enumeration, successful SYCL build on Fedora 45, opening the render node from a rootless Podman container under enforcing SELinux, successful GPU kernel execution, model-layer offload, speedup over CPU, or mixed CPU/GPU behavior. The prior validated OpenCL result establishes device detection in that host context, but does not prove SYCL or LLM inference. In particular, do not infer inference from PCI detection.

## Runtime comparison

| Area | llama.cpp SYCL / oneAPI | OpenVINO GenAI |
| --- | --- | --- |
| Arrow Lake-P | Best documented match: llama.cpp explicitly lists Arrow Lake built-in Arc GPUs. The exact `8086:7dd1` / Core Ultra 7 255H combination is not separately named. | OpenVINO documents Intel processor graphics including Iris Xe/UHD/Arc families; the current documented OS matrix does not list Fedora 45. Exact SKU and this Fedora/kernel combination need a real test. |
| Fedora | Upstream SYCL docs list Linux and verified Fedora Silverblue 39, not Fedora 45. Source build on this host's Fedora 45 is plausible but unverified. | Current system requirements list Ubuntu, RHEL, openSUSE and Windows for GPU, not Fedora 45. Fedora 45 compatibility is consequently a larger uncertainty. |
| Container and rootless Podman | llama.cpp publishes SYCL container guidance; container needs compatible user-space oneAPI/Level Zero libraries and host `/dev/dri` access. Rootless Podman device permissions and SELinux labeling still need testing on this host. | Runtime can be packaged in a container, with host GPU driver/runtime and `/dev/dri` access required. Rootless Podman and SELinux details remain unverified. |
| Maturity / maintenance | Active upstream llama.cpp backend with documented Intel GPU support and a first-party Docker section. Directly matches the project's existing runtime and GGUF workflow. | Active GenAI project with simple CPU/GPU pipeline API. GPU runtime is established, but the GGUF frontend is preview and model/quantization support is version-dependent. |
| GGUF and quantization | Native GGUF path; existing Qwen2.5 Q4_K_M model is a natural candidate. SYCL support and kernel coverage still require actual inference. | Direct GGUF works for documented architectures; legacy reader supports llama, qwen2 and qwen3. The frontend preview supports more architectures and suggests Q4_0/Q8_0 for compatibility/performance. Q4_K_M support should not be assumed without testing. |
| Performance and memory | Layer offload can use shared system memory; total host RAM/bandwidth and GPU execution-unit count matter. Explicitly request GPU layers and inspect logs. No performance claim is made before measuring. | GPU placement is selected as a device in `LLMPipeline`; OpenVINO model conversion/compression can improve deployment but adds workflow. GGUF path avoids conversion for supported models, but frontend compatibility and memory footprint vary. |

OpenVINO's current system requirements identify supported Intel GPU families and explicitly state that GPU drivers are separate from the toolkit; Fedora 45 is absent from the listed GPU operating systems. [OpenVINO system requirements](https://docs.openvino.ai/2026/about-openvino/release-notes-openvino/system-requirements.html) GenAI's GGUF documentation says direct loading is supported, while its frontend preview has architecture and quantization caveats. [OpenVINO GenAI GGUF guide](https://openvinotoolkit.github.io/openvino.genai/docs/guides/gguf/) The primary GenAI repository describes the library and dependency/install options. [openvino.genai repository](https://github.com/openvinotoolkit/openvino.genai)

## Recommended PoC

The original recommendation was to use **llama.cpp SYCL** in a separate experimental Containerfile. This recommendation has been superseded by the implementation documented in the [current GPU SYCL guide](../gpu-sycl-backend.md). Before current validation, the report recommended checking DRM access, render permissions, and the Level Zero/SYCL stack. Do not treat installed OpenCL as a substitute for oneAPI SYCL.

Suggested minimal build configuration (verify option names against the selected llama.cpp commit before implementation):

```sh
cmake -S . -B build \
  -DGGML_SYCL=ON \
  -DGGML_NATIVE=OFF \
  -DLLAMA_BUILD_TESTS=OFF
cmake --build build --config Release -j
```

Use upstream's supported Intel oneAPI base image/toolkit packages for the build/runtime rather than adding dependencies to `containers/cpu/`. Prefer pinning a specific llama.cpp commit and oneAPI version after a reproducible build is established. The experimental build should contain a SYCL-enabled `llama-server` and the matching Level Zero runtime libraries.

For rootless Podman, map only the render node initially, using the host node's numeric group ID (inspect with `stat -c '%g' /dev/dri/renderD128`) and preserve enforcing SELinux:

```sh
podman run --rm --name intel-gpu-poc \
  --device /dev/dri/renderD128 \
  --group-add "$(stat -c '%g' /dev/dri/renderD128)" \
  -p 127.0.0.1:8081:8080 \
  -v "$PWD/models:/models:ro" \
  intel-local-ai/gpu-sycl-poc:latest \
  -m /models/qwen2.5-0.5b-instruct-q4_k_m.gguf \
  --host 0.0.0.0 --port 8080 -ngl 99
```

If the runtime demonstrably requires `card1`, add that exact node after documenting why. Avoid `--privileged`, disabling SELinux, or broad device access. Start without `:Z` on the model mount because it is read-only and does not need relabeling; investigate only a concrete SELinux denial if one occurs. Rootless device mapping may be blocked by user namespace/device-cgroup policy even when Unix permissions permit access.

Health and inference checks:

```sh
curl --fail http://127.0.0.1:8081/health
curl --fail http://127.0.0.1:8081/v1/chat/completions \
  -H 'Content-Type: application/json' \
  -d '{"model":"qwen2.5-0.5b-instruct-q4_k_m.gguf","messages":[{"role":"user","content":"Reply with one short sentence about local inference."}],"max_tokens":48}'
```

Before interpreting output, require startup logs to enumerate the Intel GPU as a SYCL device and report model tensors/buffers on `SYCL0`; explicitly set the Level Zero device selector to the enumerated GPU (for example `ONEAPI_DEVICE_SELECTOR=level_zero:0`) and use `-ngl 99`. Monitor per-process GPU engine activity with `intel_gpu_top` during a sustained generation request, and compare with a CPU-only run of the same model/request. A successful response by itself is insufficient: require both SYCL allocation/offload logs and observed GPU activity. If no GPU activity appears, treat the test as failed or inconclusive rather than CPU fallback success.

## Dependencies, risks, and limitations

- Host: functioning Intel kernel driver, firmware, `/dev/dri/renderD128`, usable render permissions, and a compatible Level Zero GPU runtime. Validate device access from the host context; this sandbox does not expose host DRM nodes or host supplemental groups.
- Container build: Intel oneAPI DPC++/C++ compiler and SYCL runtime, oneDPL, oneDNN, oneMKL, Level Zero development/runtime components, plus ordinary CMake/compiler dependencies as required by the pinned llama.cpp revision. Current host package inventory includes Intel OpenCL and Level Zero runtime components but not the complete SYCL toolchain.
- SELinux: keep enforcing. Confirm the device mapping and read-only model bind mount work without relabeling; inspect AVC denials if they fail. The sandbox SELinux view is inconsistent and cannot validate host enforcement.
- Shared memory: the iGPU shares system RAM and bandwidth with the CPU and desktop. Keep the first model small, close memory-heavy workloads, and record free RAM, model buffer size, context, and GPU utilization. This model is about 0.5 GB on disk; runtime allocations are larger.
- Hybrid behavior: GPU layer offload may leave some operations on CPU, but do not assume automatic CPU/GPU scheduling or that a successful response proves GPU use. Record actual placement from logs and activity.
- Version drift: upstream documentation is rolling. Pin source/toolkit versions for the eventual experiment; the project CPU backend's pinned llama.cpp revision may not support the same current SYCL options and must not be changed.
- The Codex Desktop sandbox does not expose host DRM nodes or host supplemental groups, and does not permit direct host Podman/SELinux validation. No packages or host configuration were changed in this investigation.

## Upstream references

- [llama.cpp SYCL backend documentation](https://github.com/ggml-org/llama.cpp/blob/master/docs/backend/SYCL.md)
- [llama.cpp build documentation](https://github.com/ggml-org/llama.cpp/blob/master/docs/build.md)
- [llama.cpp repository](https://github.com/ggml-org/llama.cpp)
- [OpenVINO GenAI GGUF guide](https://openvinotoolkit.github.io/openvino.genai/docs/guides/gguf/)
- [OpenVINO GenAI text generation guide](https://openvinotoolkit.github.io/openvino.genai/docs/use-cases/text-generation/)
- [OpenVINO system requirements](https://docs.openvino.ai/2026/about-openvino/release-notes-openvino/system-requirements.html)
- [OpenVINO GenAI repository](https://github.com/openvinotoolkit/openvino.genai)
