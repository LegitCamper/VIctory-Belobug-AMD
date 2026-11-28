#!/usr/bin/env bash
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/scripts" "$work/game" "$work/proton" \
  "$work/target/x86_64-pc-windows-msvc/gameplay" \
  "$work/target/x86_64-pc-windows-msvc/release"
cp "$root/scripts/play.sh" "$work/scripts/play.sh"
touch "$work/game/game_scarlett_master.exe" \
  "$work/target/x86_64-pc-windows-msvc/gameplay/victory.exe" \
  "$work/target/x86_64-pc-windows-msvc/release/victory.exe"
printf 'cs_5_1\n' > "$work/compiler.dll"
cat > "$work/proton/proton" <<'PROTON'
#!/usr/bin/env bash
if [[ $1 == run ]]; then
  system32=$STEAM_COMPAT_DATA_PATH/pfx/drive_c/windows/system32
  mkdir -p "$system32"
  printf 'stock loader\n' > "$system32/d3d12.dll"
  printf 'stock compiler\n' > "$system32/d3d12core.dll"
  exit 0
fi
{
  printf '%s\n' "$@"
  env | sort
} > "$TEST_CAPTURE"
PROTON
chmod +x "$work/proton/proton"
run() {
  env -i HOME="$work/home" PATH="$PATH" PROTON="$work/proton" \
    GAME_DIR="$work/game" D3DCOMPILER="$work/compiler.dll" \
    TEST_CAPTURE="$work/capture" "$@"
}
has() { grep -Fqx -- "$1" "$work/capture"; }
run bash "$work/scripts/play.sh"
has 'VICTORY_BVH_BUILDER=0'
has "VKD3D_SHADER_CACHE_PATH=Z:${work//\//\\}\\home\\.cache\\victory"
run VKD3D_SHADER_CACHE_PATH=0 bash "$work/scripts/play.sh"
has 'VKD3D_SHADER_CACHE_PATH=0'
has 'VICTORY_PORT_CONSTANTS=0'
has 'VICTORY_WC_NO_BACK=1'
has 'VICTORY_PANEL=0'
has 'series-x'
! has 'series-s'
run bash "$work/scripts/play.sh" --gameplay --fast --safe
has 'series-x'
! has 'series-s'
run bash "$work/scripts/play.sh" --gameplay --fast --quality
has 'series-x'
! has 'series-s'
has 'VICTORY_OUTPUT=2560x1440'
has 'VICTORY_RENDER_SCALE=1'
has "$work/target/x86_64-pc-windows-msvc/gameplay/victory.exe"
has 'VICTORY_LOG=warn'
run bash "$work/scripts/play.sh" --fast --release --quality 2> "$work/release-warning"
has "$work/target/x86_64-pc-windows-msvc/release/victory.exe"
has 'series-x'
has 'VICTORY_OUTPUT=2560x1440'
has 'VICTORY_RENDER_SCALE=1'
grep -q 'use --gameplay' "$work/release-warning"
run bash "$work/scripts/play.sh" --gameplay --quality --fast
has 'series-x'
! has 'series-s'
run VICTORY_OUTPUT=1920x1080 VICTORY_RENDER_SCALE=0.75 VICTORY_BVH_BUILDER=1 \
  bash "$work/scripts/play.sh" --gameplay --fast --quality
has 'VICTORY_OUTPUT=1920x1080'
has 'VICTORY_RENDER_SCALE=0.75'
has 'VICTORY_BVH_BUILDER=1'
run bash "$work/scripts/play.sh" --gameplay --fast --rt
has 'VICTORY_BVH_BUILDER=1'
run VICTORY_WC_NO_BACK=0 bash "$work/scripts/play.sh"
has 'VICTORY_WC_NO_BACK=0'
run VICTORY_FIDELITYFX_DIR="$work/sdk signedbin" bash "$work/scripts/play.sh" --fsr performance --framegen
has 'series-x'
! has 'series-s'
has 'VICTORY_FSR_4K=performance'
has 'VICTORY_FIDELITYFX_FRAMEGEN=1'
! grep -q '^VICTORY_OUTPUT=' "$work/capture"
! grep -q '^VICTORY_RENDER_SCALE=' "$work/capture"
grep -Fqx "VICTORY_FIDELITYFX_DIR=Z:${work//\//\\}\\sdk signedbin" "$work/capture"
run VICTORY_FSR_4K=balanced VICTORY_FIDELITYFX_FRAMEGEN=1 bash "$work/scripts/play.sh"
has 'series-x'
has 'VICTORY_FSR_4K=balanced'
for args in '--framegen' '--fsr' '--fsr invalid' '--fsr quality --aa' '--fsr quality --quality'; do
  read -r -a options <<< "$args"
  if run bash "$work/scripts/play.sh" "${options[@]}" 2>/dev/null; then
    echo "Expected invalid options to fail: $args" >&2; exit 1
  fi
done
if run VICTORY_OUTPUT=1920x1080 bash "$work/scripts/play.sh" --fsr balanced 2>/dev/null; then
  echo 'Expected conflicting FSR output override to fail.' >&2; exit 1
fi
runtime="$work/home/.local/share/victory/vkd3d-proton"
system32="$work/home/.local/share/victory/pfx/pfx/drive_c/windows/system32"
mkdir -p "$runtime"
printf 'fixed loader\n' > "$runtime/d3d12.dll"
printf 'fixed compiler\n' > "$runtime/d3d12core.dll"
run bash "$work/scripts/play.sh"
cmp "$runtime/d3d12.dll" "$system32/d3d12.dll"
cmp "$runtime/d3d12core.dll" "$system32/d3d12core.dll"
run VICTORY_VKD3D_DIR=0 bash "$work/scripts/play.sh"
grep -qx 'stock compiler' "$system32/d3d12core.dll"
run VICTORY_VKD3D_DIR="$runtime" bash "$work/scripts/play.sh"
cmp "$runtime/d3d12core.dll" "$system32/d3d12core.dll"
for invalid in "$work/missing-runtime" "$work/game"; do
  if run VICTORY_VKD3D_DIR="$invalid" bash "$work/scripts/play.sh" 2>/dev/null; then
    echo 'Expected missing VKD3D pair to fail.' >&2; exit 1
  fi
done
printf 'local compiler\n' > "$work/target/x86_64-pc-windows-msvc/gameplay/d3d12core.dll"
if run bash "$work/scripts/play.sh" 2>/dev/null; then
  echo 'Expected shadowed VKD3D runtime to fail.' >&2; exit 1
fi
rm "$work/target/x86_64-pc-windows-msvc/gameplay/d3d12core.dll"
touch "$work/game/shaders.rpf"
run bash "$work/scripts/play.sh" --warm
has 'warm'
has '--used'
run bash "$work/scripts/play.sh" --warm-all
has 'warm'
! has '--used'
for options in '--aa' '--aa --quality'; do
  read -r -a args <<< "$options"
  if run bash "$work/scripts/play.sh" --gameplay "${args[@]}" 2> "$work/aa-error"; then
    echo 'Expected Series S-only AA option to fail.' >&2
    exit 1
  fi
  grep -q 'Series S composition path' "$work/aa-error"
done
run GAME_DIR="$work/missing" bash "$work/scripts/play.sh" --help > "$work/help"
grep -q 'Defaults: local gameplay build, Series X' "$work/help"
printf 'Launcher checks passed. No game started.\n'
