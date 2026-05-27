#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$script_dir"

zig_version="${ZIG_VERSION:-0.16.0}"
target="${TARGET:-arm-linux-musleabihf}"
cpu="${CPU:-cortex_a7}"
optimize="${OPTIMIZE:-ReleaseSmall}"
engines="${ENGINES:-base}"
channels="${CHANNELS:-cli}"
static="${STATIC:-true}"
embedded_wasm3="${EMBEDDED_WASM3:-false}"
out_name="${OUT_NAME:-nullclaw-openwrt-armv7-cortex-a7}"
global_cache="${ZIG_GLOBAL_CACHE_DIR:-$script_dir/.zig-cache/global}"

zig_exe_name="zig"
if [[ "${OSTYPE:-}" == msys* || "${OSTYPE:-}" == cygwin* ]]; then
  zig_exe_name="zig.exe"
fi

resolve_zig() {
  local candidate="${ZIG:-zig}"
  if command -v "$candidate" >/dev/null 2>&1; then
    local candidate_path
    candidate_path="$(command -v "$candidate")"
    if [[ "$("$candidate_path" version)" == "$zig_version" ]]; then
      printf '%s\n' "$candidate_path"
      return
    fi
    printf 'Found %s, but nullclaw requires Zig %s; using pinned installer.\n' "$("$candidate_path" version)" "$zig_version" >&2
  fi

  if [[ "${INSTALL_ZIG:-1}" != "1" ]]; then
    printf 'Zig %s not found. Set ZIG=/path/to/zig or allow INSTALL_ZIG=1.\n' "$zig_version" >&2
    exit 1
  fi

  local path_file
  path_file="$(mktemp)"
  RUNNER_TEMP="${RUNNER_TEMP:-/tmp}" GITHUB_PATH="$path_file" bash "$script_dir/.github/scripts/install-zig.sh" "$zig_version" >&2

  local install_dir
  install_dir="$(tail -n 1 "$path_file")"
  rm -f "$path_file"

  if [[ -z "$install_dir" || ! -x "$install_dir/$zig_exe_name" ]]; then
    printf 'Failed to install Zig %s.\n' "$zig_version" >&2
    exit 1
  fi

  printf '%s\n' "$install_dir/$zig_exe_name"
}

zig_bin="$(resolve_zig)"
mkdir -p "$global_cache"

printf 'Building nullclaw for OpenWrt router target:\n'
printf '  zig:              %s (%s)\n' "$zig_bin" "$("$zig_bin" version)"
printf '  target:           %s\n' "$target"
printf '  cpu:              %s\n' "$cpu"
printf '  optimize:         %s\n' "$optimize"
printf '  static:           %s\n' "$static"
printf '  engines:          %s\n' "$engines"
printf '  channels:         %s\n' "$channels"
printf '  embedded_wasm3:   %s\n' "$embedded_wasm3"
printf '  global cache:     %s\n' "$global_cache"

ZIG_GLOBAL_CACHE_DIR="$global_cache" "$zig_bin" build \
  -Dtarget="$target" \
  -Dcpu="$cpu" \
  -Doptimize="$optimize" \
  -Dstatic="$static" \
  -Dengines="$engines" \
  -Dchannels="$channels" \
  -Dembedded_wasm3="$embedded_wasm3" \
  --summary all \
  "$@"

artifact="zig-out/bin/nullclaw"
named_artifact="zig-out/bin/$out_name"
cp "$artifact" "$named_artifact"
chmod +x "$named_artifact"

printf '\nOpenWrt artifact written to: %s\n' "$named_artifact"
if command -v file >/dev/null 2>&1; then
  file "$named_artifact"
fi
ls -lh "$named_artifact"
if command -v sha256sum >/dev/null 2>&1; then
  sha256sum "$named_artifact"
elif command -v shasum >/dev/null 2>&1; then
  shasum -a 256 "$named_artifact"
fi
