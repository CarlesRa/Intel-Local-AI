#!/usr/bin/env bash
set -u

if [[ -t 1 && -z ${NO_COLOR:-} ]]; then
  RED=$'\033[31m'; GREEN=$'\033[32m'; YELLOW=$'\033[33m'; RESET=$'\033[0m'
else
  RED=; GREEN=; YELLOW=; RESET=
fi
status() {
  local state=$1 message=$2 color=$RESET
  case "$state" in OK) color=$GREEN;; WARNING) color=$YELLOW;; NOT\ DETECTED) color=$RED;; NOT\ INSTALLED) color=$YELLOW;; esac
  printf '%b[%s]%b %s\n' "$color" "$state" "$RESET" "$message"
}
section() { printf '\n## %s\n' "$1"; }
have() { command -v "$1" >/dev/null 2>&1; }
read_link_name() { local result; result=$(readlink "$1" 2>/dev/null) || return 1; basename "$result"; }

section 'System information'
if [[ -r /etc/os-release ]]; then . /etc/os-release; printf 'Distribution: %s\n' "${PRETTY_NAME:-${NAME:-Linux}}"; else status UNKNOWN 'Distribution information is unavailable.'; fi
printf 'Kernel: %s\nArchitecture: %s\n' "$(uname -r 2>/dev/null || printf unknown)" "$(uname -m 2>/dev/null || printf unknown)"
cpu_model=$(awk -F: '/model name/ {sub(/^[ \t]+/, "", $2); print $2; exit}' /proc/cpuinfo 2>/dev/null || true)
printf 'CPU model: %s\nLogical CPUs: %s\n' "${cpu_model:-unknown}" "$(getconf _NPROCESSORS_ONLN 2>/dev/null || printf unknown)"
if [[ -r /proc/meminfo ]]; then awk '/^MemTotal:/ {printf "Memory: %.1f GiB\n", $2/1048576}' /proc/meminfo; else status UNKNOWN 'Memory information is unavailable.'; fi
if [[ -f /.dockerenv || -f /run/.containerenv || -n ${container:-} ]]; then status WARNING 'Execution appears to be inside a container; device visibility may be restricted.'; elif [[ -r /proc/1/cgroup ]] && grep -Eq 'docker|containerd|kubepods|libpod|lxc' /proc/1/cgroup; then status WARNING 'Container environment detected from cgroups; device visibility may be restricted.'; else status OK 'No container marker detected.'; fi
if grep -qm1 -E '(hypervisor|KVM|VMware|VirtualBox|Microsoft Hv|Xen)' /proc/cpuinfo 2>/dev/null; then status WARNING 'Virtual machine or hypervisor signature detected.'; else status UNKNOWN 'Virtual machine status could not be determined.'; fi

section 'Detected hardware'
gpu_found=0; gpu_visibility=0; npu_found=0; npu_evidence=0; pci_visible=0; sys_accel_visible=0; dev_accel_visible=0
for dev in /sys/bus/pci/devices/*; do
  [[ -r $dev/vendor && -r $dev/class ]] || continue
  pci_visible=1; vendor=$(<"$dev/vendor"); class=$(<"$dev/class"); device=$(cat "$dev/device" 2>/dev/null || printf unknown)
  kind=; if [[ $vendor == 0x8086 && ${class:0:4} == 0x03 ]]; then kind=GPU; gpu_found=1; gpu_visibility=1; fi
  driver=unbound; driver=$(read_link_name "$dev/driver" 2>/dev/null || printf unbound)
  if [[ -n $kind ]]; then printf '%s: PCI %s:%s, class %s, driver %s\n' "$kind" "$vendor" "$device" "$class" "$driver"; fi
  if [[ $vendor == 0x8086 && ( $class == 0x120000 || $driver == intel_vpu ) ]]; then npu_found=1; npu_evidence=1; printf 'NPU candidate: PCI %s:%s, class %s, driver %s\n' "$vendor" "$device" "$class" "$driver"; fi
done
for node in /sys/class/accel/*; do
  [[ -e $node ]] || continue; sys_accel_visible=1; npu_evidence=1; npu_found=1
  sysdev=$(read_link_name "$node/device" 2>/dev/null || printf unknown); driver=$(read_link_name "$node/device/driver" 2>/dev/null || read_link_name "$node/device/driver/module" 2>/dev/null || printf unknown)
  printf 'NPU accelerator class %s: sysfs device %s, driver %s\n' "${node##*/}" "$sysdev" "$driver"
done
for node in /dev/accel/*; do
  [[ -e $node ]] || continue; dev_accel_visible=1; npu_evidence=1; npu_found=1
  access=NO; [[ -r $node && -w $node ]] && access=YES
  printf 'NPU device node %s: present, current-user read/write access %s\n' "$node" "$access"
done
if ((npu_found)); then status OK 'NPU hardware/device evidence detected.'; elif [[ -d /sys/bus/pci/devices && -d /sys/class/accel ]]; then status 'NOT DETECTED' 'No NPU evidence found in visible PCI or accelerator sysfs.'; else status UNKNOWN 'NPU hardware detection is incomplete because relevant sysfs views are unavailable.'; fi

section 'Kernel drivers'
for module in i915 xe intel_vpu; do
  if [[ -d /sys/module/$module ]]; then status OK "$module kernel module is loaded."; elif have lsmod && lsmod 2>/dev/null | awk '{print $1}' | grep -qx "$module"; then status OK "$module kernel module is loaded."; elif have modinfo && modinfo "$module" >/dev/null 2>&1; then status 'NOT DETECTED' "$module module is available but not loaded."; else status UNKNOWN "$module module status is unavailable or the module is not installed."; fi
done
if [[ -d /sys/module/intel_vpu ]]; then npu_driver=loaded; else npu_driver=not-loaded-or-unknown; fi
status "$([[ $npu_driver == loaded ]] && printf OK || printf UNKNOWN)" "NPU driver status: $npu_driver."

section 'Device access'
for path in /dev/dri/card* /dev/dri/renderD*; do [[ -e $path ]] || continue; access=NO; [[ -r $path && -w $path ]] && access=YES; details=$(stat -c '%G %a' "$path" 2>/dev/null || printf unknown); printf '%s: present, current-user read/write access %s (group/mode %s)\n' "$path" "$access" "$details"; done
if [[ -d /dev/dri ]]; then status OK 'DRM device directory is visible.'; else status UNKNOWN 'DRM device directory is unavailable; GPU device visibility may be restricted.'; fi
if ((dev_accel_visible)); then status OK 'NPU device node is present.'; elif ((sys_accel_visible)); then status WARNING 'NPU sysfs device exists but no /dev/accel node is visible.'; else status UNKNOWN 'No /dev/accel node is visible; this does not prove NPU hardware is absent.'; fi

section 'Runtime availability'
if have clinfo; then if clinfo -l 2>/dev/null | grep -qi intel; then status OK 'Intel OpenCL platform reported; this does not establish SYCL or inference readiness.'; else status WARNING 'clinfo is installed but no Intel OpenCL platform was confirmed.'; fi; else status 'NOT INSTALLED' 'clinfo is not installed.'; fi
if have benchmark_app || have benchmark_app_openvino || (have ldconfig && ldconfig -p 2>/dev/null | grep -q libopenvino); then status WARNING 'OpenVINO component detected; NPU inference compatibility is not verified.'; else status 'NOT INSTALLED' 'OpenVINO tools/libraries were not detected.'; fi
if have sycl-ls; then status WARNING 'sycl-ls is installed; compatible GPU inference is not verified.'; else status 'NOT INSTALLED' 'sycl-ls is not installed; SYCL availability is unknown.'; fi
for tool in vainfo intel_gpu_top; do if have "$tool"; then status OK "$tool is installed."; else status 'NOT INSTALLED' "$tool is not installed."; fi; done

section 'Container environment'
if have podman; then
  podman_version=$(podman --version 2>/dev/null | awk '{print $3}')
  if [[ -n $podman_version ]]; then status OK "Podman version: $podman_version."; else status UNKNOWN 'Podman version query failed.'; fi
  rootless=$(podman info --format '{{.Host.Security.Rootless}}' 2>/dev/null) || rootless=
  case $rootless in true) status OK 'Podman rootless mode: enabled.';; false) status WARNING 'Podman rootless mode: disabled.';; *) status UNKNOWN 'Podman rootless status could not be queried.';; esac
  if have podman-compose; then status OK 'Compose provider available: podman-compose.'; elif podman compose --help >/dev/null 2>&1; then status OK 'Compose provider available through podman compose.'; elif podman info >/dev/null 2>&1; then status 'NOT INSTALLED' 'No Podman Compose provider detected.'; else status UNKNOWN 'Compose provider availability could not be checked.'; fi
else status 'NOT INSTALLED' 'Podman is not installed.'; fi
if have getenforce; then selinux=$(getenforce 2>/dev/null) || selinux=; if [[ -n $selinux ]]; then printf 'SELinux: %s\n' "$selinux"; else status UNKNOWN 'SELinux status query failed.'; fi; elif [[ -r /sys/fs/selinux/enforce ]]; then case $(cat /sys/fs/selinux/enforce 2>/dev/null) in 1) printf 'SELinux: Enforcing\n';; 0) printf 'SELinux: Permissive\n';; *) status UNKNOWN 'SELinux status is unavailable.';; esac; else status UNKNOWN 'SELinux status could not be determined.'; fi

section 'Capability summary'
status OK 'CPU inference: potentially available; a compatible runtime still needs validation.'
if ((gpu_found)); then status WARNING 'Intel GPU inference: hardware detected; SYCL or llama.cpp backend readiness is not established.'; elif ((pci_visible)); then status 'NOT DETECTED' 'No Intel GPU found in visible PCI devices.'; else status UNKNOWN 'GPU detection is incomplete because PCI devices are unavailable.'; fi
if ((npu_found)); then status WARNING 'Intel NPU inference: hardware evidence detected; OpenVINO/device compatibility is not established.'; elif ((pci_visible || sys_accel_visible)); then status 'NOT DETECTED' 'No NPU evidence found in visible PCI or accelerator sysfs.'; else status UNKNOWN 'NPU detection is incomplete because hardware interfaces are unavailable.'; fi
exit 0
