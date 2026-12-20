#!/usr/bin/env bash
set -euo pipefail

base_url=${BASE_URL:-http://127.0.0.1:${PORT:-8080}}
model_name=${MODEL_NAME:-Qwen2.5-0.5B-Instruct-Q4_K_M}
threads=${THREADS:-8}
context=${CTX_SIZE:-4096}
container=${CONTAINER_NAME:-intel-local-ai-cpu}
iterations=${BENCHMARK_ITERATIONS:-5}
warmup_count=${BENCHMARK_WARMUP:-1}
generation_limit=${BENCHMARK_MAX_TOKENS:-128}
output=${BENCHMARK_OUTPUT:-benchmarks/cpu-$(date -u +%Y%m%dT%H%M%SZ).json}
prompt='Explain why reproducible CPU benchmarks should record their environment.'

validate_uint() {
  local name=$1 value=$2 minimum=$3
  if [[ ! $value =~ ^[0-9]+$ ]] || (( value < minimum )); then
    printf '%s must be an integer greater than or equal to %s.\n' "$name" "$minimum" >&2
    exit 2
  fi
}
validate_uint THREADS "$threads" 1
validate_uint CTX_SIZE "$context" 1
validate_uint BENCHMARK_ITERATIONS "$iterations" 1
validate_uint BENCHMARK_WARMUP "$warmup_count" 0
validate_uint BENCHMARK_MAX_TOKENS "$generation_limit" 1
if ! command -v jq >/dev/null 2>&1 || ! command -v curl >/dev/null 2>&1; then
  printf 'Both jq and curl are required.\n' >&2
  exit 2
fi
mkdir -p "$(dirname "$output")"
if [[ -e $output ]]; then
  printf 'Benchmark output already exists: %s\n' "$output" >&2
  exit 2
fi

cpu_model=$(awk -F: '/model name/ {sub(/^[ \t]+/, "", $2); print $2; exit}' /proc/cpuinfo 2>/dev/null || true)
[[ -n $cpu_model ]] || cpu_model=unknown
logical_cpus=$(getconf _NPROCESSORS_ONLN 2>/dev/null || true)
[[ $logical_cpus =~ ^[0-9]+$ ]] || logical_cpus=null
llama_version_output=$(podman exec "$container" /usr/local/bin/llama-server --version 2>&1 || true)
version_line=${llama_version_output%%$'\n'*}
llama_version=unknown; llama_commit=unknown; llama_build_info=unknown; llama_compiler_info=unknown
if [[ $version_line == version:*\(build*,\ commit* ]]; then
  version_part=${version_line#version: }
  parsed_version=${version_part%% *}
  build_part=${version_part#*(build }; build_number=${build_part%%,*}
  commit_part=${version_part##*, commit }; parsed_commit=${commit_part%)}
  if [[ -n $parsed_version && -n $build_number && -n $parsed_commit ]]; then
    llama_version=$parsed_version; llama_commit=$parsed_commit; llama_build_info="build $build_number"
  fi
  compiler_line=${llama_version_output#*$'\n'}
  if [[ $compiler_line != "$llama_version_output" && -n $compiler_line ]]; then llama_compiler_info=${compiler_line%%$'\n'*}; fi
fi

work_dir=$(mktemp -d)
trap 'rm -rf "$work_dir"' EXIT
iterations_file=$work_dir/iterations.jsonl
: > "$iterations_file"
request() {
  local body_file=$1 elapsed_file=$2 http_file=$3
  local payload
  payload=$(jq -cn --arg model "$model_name" --arg prompt "$prompt" --argjson max_tokens "$generation_limit" \
    '{model:$model,messages:[{role:"user",content:$prompt}],max_tokens:$max_tokens,stream:false,cache_prompt:false}')
  if ! curl --silent --show-error --connect-timeout 10 --max-time 180 \
      --write-out '%{http_code}\n%{time_total}' "$base_url/v1/chat/completions" \
      -H 'Content-Type: application/json' -d "$payload" -o "$body_file" > "$http_file"; then
    return 1
  fi
  return 0
}

warmup_success=0
warmup_errors=()
for ((i=1; i<=warmup_count; i++)); do
  body=$work_dir/warmup-${i}.json; meta=$work_dir/warmup-${i}.http
  if request "$body" "$work_dir/warmup-${i}.elapsed" "$meta" && [[ $(head -n 1 "$meta") == 200 ]] && jq -e 'type == "object" and (.error == null)' "$body" >/dev/null 2>&1; then
    ((warmup_success+=1))
  else
    warmup_errors+=("Warm-up request ${i} failed or returned invalid JSON/HTTP status.")
  fi
done

failed_iterations=0
for ((i=1; i<=iterations; i++)); do
  body=$work_dir/iteration-${i}.json; meta=$work_dir/iteration-${i}.http
  error=null; prompt_tokens=null; generated_tokens=null; prompt_tps=null; generation_tps=null; prompt_ms=null; generation_ms=null; cache_tokens=null; elapsed=null
  if request "$body" "$work_dir/iteration-${i}.elapsed" "$meta"; then
    http_status=$(head -n 1 "$meta")
    elapsed_text=$(tail -n 1 "$meta")
    if [[ $elapsed_text =~ ^[0-9]+([.][0-9]+)?$ ]]; then elapsed=$elapsed_text; fi
    if [[ $http_status != 200 ]]; then error="HTTP status ${http_status:-unknown}"
    elif ! jq -e 'type == "object" and (.error == null)' "$body" >/dev/null 2>&1; then error='Malformed JSON or API error response'
    else
      prompt_tokens=$(jq -r '.usage.prompt_tokens // .timings.prompt_n // "null"' "$body")
      generated_tokens=$(jq -r '.usage.completion_tokens // .timings.predicted_n // "null"' "$body")
      prompt_tps=$(jq -r '.timings.prompt_per_second // "null"' "$body")
      generation_tps=$(jq -r '.timings.predicted_per_second // "null"' "$body")
      prompt_ms=$(jq -r '.timings.prompt_ms // "null"' "$body")
      generation_ms=$(jq -r '.timings.predicted_ms // "null"' "$body")
      cache_tokens=$(jq -r '.timings.cache_n // .usage.prompt_tokens_details.cached_tokens // "null"' "$body")
    fi
  else error='HTTP request failed'; fi
  if [[ $error != null ]]; then ((failed_iterations+=1)); fi
  jq -cn --argjson iteration "$i" --argjson prompt_tokens "$prompt_tokens" \
    --argjson generated_tokens "$generated_tokens" --argjson prompt_tps "$prompt_tps" \
    --argjson generation_tps "$generation_tps" --argjson prompt_ms "$prompt_ms" \
    --argjson generation_ms "$generation_ms" --argjson cache_tokens "$cache_tokens" \
    --argjson elapsed "$elapsed" --arg error "$error" \
    '{iteration:$iteration,status:(if $error == "null" then "ok" else "failed" end),error:(if $error == "null" then null else $error end),prompt_tokens:$prompt_tokens,generated_tokens:$generated_tokens,server_prompt_processing_tokens_per_second:$prompt_tps,server_generation_tokens_per_second:$generation_tps,server_prompt_processing_duration_ms:$prompt_ms,server_generation_duration_ms:$generation_ms,server_cache_tokens:$cache_tokens,client_observed_total_request_duration_seconds:$elapsed}' >> "$iterations_file"
done

jq -s --arg model "$model_name" --arg version "$llama_version" --arg commit "$llama_commit" \
  --arg build_info "$llama_build_info" --arg compiler_info "$llama_compiler_info" \
  --arg cpu "$cpu_model" --arg endpoint "$base_url" --arg prompt "$prompt" \
  --argjson logical_cpus "$logical_cpus" --argjson threads "$threads" --argjson context "$context" \
  --argjson count "$iterations" --argjson warmups "$warmup_count" --argjson max_tokens "$generation_limit" \
  --argjson warmup_success "$warmup_success" --argjson failed "$failed_iterations" \
  --arg warmup_errors "${warmup_errors[*]:-}" '
  def stats($key): ([.[].[$key] | select(type == "number")] | sort) as $v |
    if ($v|length)==0 then null else
      ($v|length) as $n | ($v|add / $n) as $mean |
      {mean:$mean,median:(if $n%2==1 then $v[($n/2|floor)] else (($v[($n/2|floor)-1]+$v[$n/2])/2) end),standard_deviation:(([$v[] | (. - $mean)*(. - $mean)]|add / $n)|sqrt),minimum:$v[0],maximum:$v[-1],samples:$n}
    end;
  . as $runs |
  {timestamp_utc:(now|strftime("%Y-%m-%dT%H:%M:%SZ")),environment:{model_label:$model,llama_cpp_version:$version,llama_cpp_commit:$commit,llama_cpp_build_info:$build_info,llama_cpp_compiler_info:$compiler_info,cpu_model:$cpu,logical_cpu_count:$logical_cpus,endpoint:$endpoint},benchmark_configuration:{configured_threads:$threads,context_size:$context,iterations_requested:$count,generation_limit_tokens:$max_tokens,prompt:$prompt},warm_up:{requests_requested:$warmups,requests_succeeded:$warmup_success,excluded_from_statistics:true,errors:(if $warmup_errors=="" then [] else ($warmup_errors|split("; ")) end)},measured_iterations:$runs,aggregate_statistics:{prompt_tokens:($runs|stats("prompt_tokens")),generated_tokens:($runs|stats("generated_tokens")),server_prompt_processing_tokens_per_second:($runs|stats("server_prompt_processing_tokens_per_second")),server_generation_tokens_per_second:($runs|stats("server_generation_tokens_per_second")),server_prompt_processing_duration_ms:($runs|stats("server_prompt_processing_duration_ms")),server_generation_duration_ms:($runs|stats("server_generation_duration_ms")),server_cache_tokens:($runs|stats("server_cache_tokens")),client_observed_total_request_duration_seconds:($runs|stats("client_observed_total_request_duration_seconds"))},methodology:{prompt_cache_requested:false,prompt_cache_note:"Each request explicitly sets the documented llama.cpp cache_prompt option to false. Server-reported cache token counts are still recorded to expose actual behavior.",server_metrics:"Prompt/generation token counts, speeds, durations, and cache tokens are reported by llama.cpp.",client_metrics:"Total request duration is measured by curl and includes client/network overhead.",limitations:"Time to first token and peak memory are not measured and remain null."}}' "$iterations_file" > "$output"
cat "$output"
if (( failed_iterations > 0 )); then printf '%s measured iteration(s) failed; see report: %s\n' "$failed_iterations" "$output" >&2; exit 1; fi
