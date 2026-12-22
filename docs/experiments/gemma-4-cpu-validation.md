# Experimental Gemma 4 CPU validation

This historical CPU comparison is separate from the later CPU/GPU measurements in the [Intel GPU validation report](intel-gpu-validation.md).

This report records an experimental compatibility and performance comparison for Gemma 4 E4B IT Q4_0 on two llama.cpp CPU runtimes. It does not recommend changing the stable runtime.

## Test method and configuration

Both runs used the same `gemma-4-E4B-it-Q4_0.gguf` model and the existing CPU benchmark script. Each run performed one successful warm-up request, excluded from statistics, followed by three measured requests with a 128-token generation limit. Prompt caching was requested off (`cache_prompt: false`). The benchmark records server-reported prompt and generation metrics; total request duration is measured by the client and includes request overhead.

| Setting | Value |
| --- | --- |
| CPU / architecture | Intel Core Ultra 7 255H / x86_64 |
| Logical CPUs | 16 |
| OS / container engine | Fedora Linux 45 / rootless Podman |
| Model / quantization | Gemma 4 E4B IT / Q4_0 |
| Context | 1024 |
| Threads / batch threads | 16 / 16 |
| Batch / micro-batch | 32 / 32 |
| Parallel slots / GPU layers | 1 / 0 |
| Measured iterations / warm-up | 3 / 1 |
| Generation limit | 128 tokens |

The recorded benchmark JSON files are the original results and remain unchanged:

- Experimental runtime: [`benchmarks/cpu-20261221T112814Z.json`](../../benchmarks/cpu-20261221T112814Z.json)
- Base CPU runtime: [`benchmarks/cpu-20261221T113215Z.json`](../../benchmarks/cpu-20261221T113215Z.json)

## Functional validation

Both runtimes loaded Gemma 4 E4B IT Q4_0 successfully, passed a server health check, and returned `4` for a simple arithmetic request.

With the experimental runtime, a longer initial request reached the token limit and returned an empty `content` field alongside reasoning content. This is an observed response behavior; the experiment does not establish that it is a runtime defect.

With the base runtime, the logs contained warnings about token metadata for `</s>` and `<|tool_response>`. The loader applied token handling adjustments and continued successfully. These warnings did not prevent the successful validation requests.

## Benchmark results

| Metric | Experimental `72a780e` | Base `53e4a1a` |
| --- | ---: | ---: |
| llama.cpp version | 1.1.0-dev | 1.2.0-dev |
| Compiler / build | GNU 12.2.0 / 1 | GNU 12.2.0 / 1 |
| Successful measured iterations | 3/3 | 3/3 |
| Mean prompt processing | 46.9797 tokens/s | 47.1017 tokens/s |
| Median prompt processing | 50.4571 tokens/s | 54.8809 tokens/s |
| Prompt processing standard deviation | 6.9774 tokens/s | 22.3929 tokens/s |
| Mean generation | 5.5904 tokens/s | 5.7301 tokens/s |
| Median generation | 5.5105 tokens/s | 5.7526 tokens/s |
| Generation standard deviation | 0.6458 tokens/s | 0.0875 tokens/s |
| Mean generation duration | 23,019.99 ms | 22,169.01 ms |
| Mean client-observed total request duration | 23.5931 s | 22.9781 s |

The base runtime's mean generation throughput was approximately 2.5% higher in this sample. That difference is too small to establish a meaningful performance advantage. Prompt-processing results varied substantially, especially in the base runtime's first iteration. Three measured iterations are insufficient for a definitive comparison.

## Limitations

- No peak memory or time-to-first-token measurements are available.
- The sample contains only three measured requests per runtime on one host and one model quantization.
- The observed empty `content` response and the base runtime's token metadata warnings require separate investigation before drawing broader conclusions.
- These results do not establish that either runtime is universally better or that all model configurations are compatible.

## Conclusions

Both runtimes successfully loaded and executed Gemma 4 E4B IT Q4_0 and completed all three measured benchmark iterations. Combined with the previous Qwen4 (`qwen4exp`) test, this provides evidence that the common CPU backend can execute at least two model architectures: Qwen4 (`qwen4exp`) and Gemma 4 (`gemma4`).

This experiment supports the project's architectural direction of using a common backend per hardware type rather than a separate backend per model. It does not establish universal model compatibility, and the small performance sample does not justify updating the stable CPU runtime.
