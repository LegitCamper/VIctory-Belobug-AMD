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
[[ $1 == runinprefix ]] || exit 0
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
has() { grep -qx -- "$1" "$work/capture"; }
run bash "$work/scripts/play.sh"
has 'VICTORY_BVH_BUILDER=0'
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
