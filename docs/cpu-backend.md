# CPU inference backend

This backend is the project's implemented and validated CPU path. Project-wide backend status, including GPU and NPU, is summarized in the [architecture](architecture.md).

This backend builds the CPU-only `llama-server` from the official [ggml-org/llama.cpp](https://github.com/ggml-org/llama.cpp) repository. The Containerfile pins release tag `b13504` and disables native host-specific compilation plus CUDA, SYCL, Vulkan, HIP, Metal, OpenCL, CANN, RPC, MUSA, WebGPU, and BLAS. The build uses portable x86-64 compilation with OpenMP. It does not expose host devices or require privileged mode.

## Prerequisites

- Linux x86_64, Podman, and network access during the image build.
- A local GGUF model file.
- Sufficient memory for the selected model and context. The 0.5B Q4_K_M model is a small initial test model; larger contexts consume more memory.

## Model

The suggested model is `Qwen/Qwen2.5-0.5B-Instruct-GGUF`, file `qwen2.5-0.5b-instruct-q4_k_m.gguf`, from the [Qwen Hugging Face repository](https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct-GGUF). Its repository identifies the model license as Apache-2.0. Review the model card and license before use or redistribution. Download it manually; the image build never downloads models. For example, with the Hugging Face CLI installed separately:

```bash
mkdir -p models
hf download Qwen/Qwen2.5-0.5B-Instruct-GGUF qwen2.5-0.5b-instruct-q4_k_m.gguf --local-dir models
```

## Build and run

Build the image from the repository root:

```bash
podman build -f containers/cpu/Containerfile -t intel-local-ai/cpu:latest .
```

Run the server with the included helper. The model directory is mounted read-only and `:Z` gives its content a private SELinux label when relabeling is needed. This changes labels on the selected model directory; use a dedicated directory and omit `,Z` if its labeling is managed externally.

```bash
MODEL_DIR="$PWD/models" MODEL_PATH=qwen2.5-0.5b-instruct-q4_k_m.gguf ./scripts/run-cpu.sh
```

Defaults are `BIND_ADDRESS=127.0.0.1`, `PORT=8080`, `CTX_SIZE=4096`, `THREADS=8`, and `BATCH_SIZE=512`. The Podman published port is bound to `127.0.0.1` by default, so the endpoint is available at `http://127.0.0.1:8080` on the host and is not published on other host interfaces. The server binds to `0.0.0.0` inside the container so Podman's forwarding can reach it. Changing `BIND_ADDRESS` to a non-loopback address can expose the service to other machines reachable through that interface. `MODEL_DIR` selects the host directory, `MODEL_PATH` its GGUF filename, and `PORT` the host and server port. `THREADS`, `CTX_SIZE`, and `BATCH_SIZE` configure llama-server. Override `IMAGE_NAME` or `CONTAINER_NAME` to select the image or container name. The server runs as an unprivileged user, with no host device mappings.

## API

The OpenAI-compatible chat endpoint is `POST http://127.0.0.1:8080/v1/chat/completions`. Check server health at `GET http://127.0.0.1:8080/health`.

```bash
curl http://127.0.0.1:8080/v1/chat/completions \
  -H 'Content-Type: application/json' \
  -d '{"model":"Qwen2.5-0.5B-Instruct-Q4_K_M","messages":[{"role":"user","content":"Give a one sentence explanation of local inference."}],"max_tokens":96}'
```

Stop the foreground server with Ctrl-C. The helper uses `--rm`, so Podman removes its container when it exits. To remove the built image, run `podman rmi intel-local-ai/cpu:latest`.

## Benchmark

With the server running and `curl`, `jq`, and Podman available, run:

```bash
MODEL_NAME=Qwen2.5-0.5B-Instruct-Q4_K_M THREADS=8 CTX_SIZE=4096 BENCHMARK_ITERATIONS=5 BENCHMARK_WARMUP=1 ./scripts/benchmark-cpu.sh
```

The script sends one warm-up request by default (excluded from statistics), then five measured requests with the same prompt and generation limit. Set `BENCHMARK_WARMUP` and `BENCHMARK_ITERATIONS` to change those counts; `BENCHMARK_MAX_TOKENS` sets the generation limit (default 128). It validates all numeric settings and writes a uniquely timestamped JSON file under `benchmarks/` without overwriting an existing file. Failed measured requests are represented with an error and null metrics; the script writes the report and exits unsuccessfully if any measured iteration failed.

Each request explicitly sets llama.cpp's documented `cache_prompt` request option to `false`. The report also records server-reported cache token counts for every request so actual behavior remains visible. The JSON separates environment metadata, benchmark configuration, warm-up results, individual iterations, aggregates, and methodology notes. Aggregates include arithmetic mean, median, population standard deviation, minimum, maximum, and sample count for each available numeric metric; null values are excluded. Server-reported metrics include prompt/generated token counts, prompt/generation speeds and durations, and cache tokens. Client-observed total request duration comes from `curl` and includes network and request overhead. Time to first token and peak memory are not measured and remain null.

The report records the manually supplied model label (including quantization when correctly named), llama.cpp version, commit, build number, and compiler/build line queried from the running container, plus host CPU model and logical CPU count, configured threads/context, endpoint, prompt, and timestamp. The script does not inspect GGUF metadata, so the model label is not independently verified. If version querying fails, version fields are `unknown`. Do not compare results unless model file, quantization, llama.cpp version, prompt, context, thread count, and host conditions are recorded.

## Limitations

This backend uses CPU inference only. GPU/NPU acceleration, automatic routing, model management, authentication, TLS, and multi-user hardening are not provided. The host port is local-only by default; explicitly changing `BIND_ADDRESS` can expose the service on a network interface. Benchmark fields that cannot be measured through the single HTTP request remain null rather than being estimated.
