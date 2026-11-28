#!/usr/bin/env bash
# Linux/Proton launcher. Ray-traced lighting defaults off; --rt enables it.
#   scripts/play.sh [--diag|--release|--gameplay] [--safe] [--rt] [--quality|--fsr MODE] [--framegen] [--warm|--warm-all] [-- extra victory args]
#   --warm: translate the title's shader archive, build previously used pipelines, then exit.
#   Defaults: gameplay build, Series X with the Vice-Tay Proton benchmark settings.
# Env: GAME_DIR, PROTON (dir with `proton`), VICTORY_VKD3D_DIR, any VICTORY_* to override.
# ponytail: untested-upstream path; Windows + play.ps1 is the supported one.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
GAME_DIR=${GAME_DIR:-/mnt/Games/GTA6.Xbox.v1.0.2.1-CYBERLEEK}

safe=0 warm=0 warm_all=0 quality=0 aa=0 framegen=0 fsr= build=gameplay extra=()
while [[ $# -gt 0 ]]; do case $1 in
  --safe) safe=1; shift ;; --rt) export VICTORY_BVH_BUILDER=${VICTORY_BVH_BUILDER:-1}; shift ;;
  --release) build=release; shift ;;
  --diag) build=diag; shift ;;
  --gameplay) build=gameplay; shift ;;
  --warm) warm=1; shift ;;
  --warm-all) warm=1; warm_all=1; shift ;;
  --fast) shift ;;
  --aa) aa=1; shift ;;
  --quality) quality=1; shift ;;
  --fsr)
    case ${2:-} in quality|balanced|performance) fsr=$2 ;; *) echo '--fsr requires quality, balanced or performance.' >&2; exit 2 ;; esac
    shift 2 ;;
  --framegen) framegen=1; shift ;;
  --help|-h)
    printf '%s\n' \
      'Usage: scripts/play.sh [--quality | --fsr MODE] [--framegen] [--rt] [--safe] [--warm | --warm-all] [-- extra victory args]' \
      'Defaults: local gameplay build, Series X, ray tracing off.' \
      '  --aa       Unsupported: FXAA requires the Series S composition path.' \
      '  --quality  Series X, 2560x1440 output, native render scale; more GPU work.' \
      '  --fsr MODE Series X SDR 4K, PC FSR quality/balanced/performance.' \
      '  --framegen Experimental FSR 3 frame generation; requires --fsr MODE.' \
      '             Set VICTORY_FIDELITYFX_DIR to the SDK signedbin folder.' \
      '  --rt       Enable ray-traced lighting (slower).' \
      '  --warm     Translate shaders and warm previously used pipelines.' \
      '  --warm-all Translate shaders and warm every recorded pipeline.' \
      '  --gameplay Use optimized gameplay build (default, reduced logging).' \
      '  --release  Use separate release build with full logging.' \
      '  --diag     Use local diagnostics build (slower, detailed logging).' \
      '  VICTORY_VKD3D_DIR selects a matched x64 d3d12.dll/d3d12core.dll pair.' \
      '  Defaults to ~/.local/share/victory/vkd3d-proton when present; 0 uses Proton stock.' \
      'Environment overrides defaults. Native 3440x1440 is not supported.'
    exit 0 ;;
  --) shift; break ;; *) break ;; esac; done
((aa)) && { echo '--aa requires the Series S composition path; this launcher defaults to Series X. Use --quality for native 1440p.' >&2; exit 2; }
fsr=${fsr:-${VICTORY_FSR_4K:-}}
[[ $fsr == 0 ]] && fsr=
if [[ -n $fsr ]]; then
  case $fsr in quality|balanced|performance) ;; *) echo 'Invalid FSR preset.' >&2; exit 2 ;; esac
  ((aa || quality)) && { echo '--fsr cannot be combined with --aa or --quality.' >&2; exit 2; }
  for name in VICTORY_OUTPUT VICTORY_RENDER_SCALE VICTORY_UPSCALER; do
    [[ -z ${!name:-} ]] || { echo "Unset $name when using --fsr; the FSR preset owns these settings." >&2; exit 2; }
  done
  export VICTORY_FSR_4K=$fsr
fi
if ((framegen)); then export VICTORY_FIDELITYFX_FRAMEGEN=1; fi
case ${VICTORY_FIDELITYFX_FRAMEGEN:-0} in 0|1) ;; *) echo 'VICTORY_FIDELITYFX_FRAMEGEN must be 0 or 1.' >&2; exit 2 ;; esac
if [[ ${VICTORY_FIDELITYFX_FRAMEGEN:-0} == 1 && -z $fsr ]]; then
  echo '--framegen requires --fsr quality, balanced or performance.' >&2; exit 2
fi
[[ -f $GAME_DIR/game_scarlett_master.exe ]] || { echo "No game exe in $GAME_DIR"; exit 1; }

features=()
case $build in
  diag) features=(--features diagnostics) ;;
  gameplay) features=(--features gameplay) ;;
esac
exe=$root/target/x86_64-pc-windows-msvc/$build/victory.exe
[[ -f $exe ]] || { echo "No $exe. Build: cargo xwin build --locked --profile $build -p victory ${features[*]} --target x86_64-pc-windows-msvc"; exit 1; }
if [[ $build == release ]]; then
  echo 'Release uses full logging. For lower CPU overhead, use --gameplay; --quality works with either build.' >&2
fi
set_default() { [[ -n ${!1:-} ]] || export "$1=$2"; }
extra+=(--console series-x)
if ((quality)); then
  set_default VICTORY_OUTPUT 2560x1440
  set_default VICTORY_RENDER_SCALE 1
  set_default VICTORY_UPSCALER 6
fi
if [[ -x $HOME/.local/share/proton/GE-Proton11-14-viewtree/proton ]]; then
  set_default PROTON "$HOME/.local/share/proton/GE-Proton11-14-viewtree"
fi
if [[ $build == gameplay ]]; then
  set_default VICTORY_PANEL 0
  set_default VICTORY_LOG "${RUST_LOG:-warn}"
fi
# In-place constants left the 3D scene black on the RX 7900 XT under Proton.
for kv in VICTORY_PIPELINE_WAIT_MS=8 VICTORY_CARD_BUFFERS_MIN_KB=64 VICTORY_PORT_CONSTANTS=0 \
  VICTORY_PORT_GUARD=0 VICTORY_SEND_CHANGED=1 VICTORY_FAST_CORES=0 VICTORY_WC_NO_BACK=1 \
  VICTORY_PANEL=1 VICTORY_PIPELINE_BOOK=1 MESA_SHADER_CACHE_MAX_SIZE=10G; do set_default "${kv%%=*}" "${kv#*=}"; done
# Mesa checks driver-specific cache keys before accepting any compiled shader.
if [[ -w /mnt/Games/.cache/vice-tay/mesa ]]; then
  set_default MESA_SHADER_CACHE_DIR /mnt/Games/.cache/vice-tay/mesa
fi
PROTON=${PROTON:-$(ls -d ~/.local/share/proton/GE-Proton*-x86_64 | sort -V | tail -1)}
for kv in VICTORY_TEXTURE_NO_WAIT=1 VICTORY_RELAY=2 VICTORY_WIDE_BACK=1 VICTORY_CARD_REHASH_RUNS=1 \
  VICTORY_JOIN_COPIES=1 VICTORY_INDIRECT_WINDOW=1 VICTORY_RELAY_COPY=1 VICTORY_CARD_STEPS=2 \
  VICTORY_INDIRECT_BATCH=2 VICTORY_MAP_THREADS=1 VICTORY_TITLE_PRIORITIES=0 VICTORY_CARD_AWAKE=1 \
  VICTORY_SHOW_AFTER=1 VICTORY_BVH_BUILDER=0 VICTORY_AMBIENT=0.8; do set_default "${kv%%=*}" "${kv#*=}"; done
[[ $build == diag ]] && set_default VICTORY_D3D12_DRED light
if ((safe)); then set_default VICTORY_UNDER_WIDE 0; set_default VICTORY_LAND_ECHO 0
else set_default VICTORY_THIN 1; set_default VICTORY_JOIN_PARTS 8; set_default VICTORY_UPLOAD_AHEAD 1; fi

winpath() { local r; r=$(realpath -m "$1"); echo "Z:${r//\//\\}"; }
if [[ ${VICTORY_FIDELITYFX_DIR:-} == /* ]]; then
  export VICTORY_FIDELITYFX_DIR=$(winpath "$VICTORY_FIDELITYFX_DIR")
fi
export VICTORY_GAME_DIR=$(winpath "$GAME_DIR")
export VICTORY_CACHE_DIR=${VICTORY_CACHE_DIR:-$(winpath "$HOME/.cache/victory")}
export VICTORY_DATA_DIR=${VICTORY_DATA_DIR:-$(winpath "$HOME/.local/share/victory/data")}
mkdir -p ~/.cache/victory ~/.local/share/victory/data ~/.local/share/victory/pfx
set_default VKD3D_SHADER_CACHE_PATH "$VICTORY_CACHE_DIR"
export STEAM_COMPAT_DATA_PATH=${STEAM_COMPAT_DATA_PATH:-$HOME/.local/share/victory/pfx}
export STEAM_COMPAT_CLIENT_INSTALL_PATH=${STEAM_COMPAT_CLIENT_INSTALL_PATH:-$HOME/.local/share/victory}
export PROTON_USE_XALIA=0
# Pad: host gives no read access to the pad's evdev node (/dev/input/eventN, root:input 0660),
# but its /dev/hidraw node is readable. Make SDL talk to the Xbox pad over hidraw.
: "${PROTON_PREFER_SDL:=1}" "${SDL_JOYSTICK_HIDAPI:=1}" "${SDL_JOYSTICK_HIDAPI_XBOX:=1}"
export PROTON_PREFER_SDL SDL_JOYSTICK_HIDAPI SDL_JOYSTICK_HIDAPI_XBOX
# Wine's builtin d3dcompiler_47 lacks InterlockedOr/isnan/cs_5_1: VIctory's helper shaders fail and draws drop
# (black screen). Needs a Windows 10 SDK d3dcompiler_47 (the 2010 DirectX SDK one has no cs_5_1).
# ponytail: path is this machine's; set D3DCOMPILER to another Windows Kits\10\Redist\D3D\x64 copy if moved.
d3dc=${D3DCOMPILER:-"/var/mnt/Games/.xvalkyrie-dev/msvc/Windows Kits/10/Redist/D3D/x64/d3dcompiler_47.dll"}
[[ -f $d3dc ]] && grep -q cs_5_1 "$d3dc" || { echo "Need Windows 10 SDK d3dcompiler_47.dll: set D3DCOMPILER"; exit 1; }
cp "$d3dc" "${exe%/*}/"
# runinprefix skips Proton's per-launch DXGI and vkd3d DLL selection.
export WINEDLLOVERRIDES="dxgi,d3d12,d3d12core=n;d3dcompiler_47=n,b${WINEDLLOVERRIDES:+;$WINEDLLOVERRIDES}"
log=${VICTORY_TRIAL_LOG:-$HOME/.cache/victory/run.log}
if ((warm)); then
  [[ -f $GAME_DIR/shaders.rpf ]] || { echo "Missing shader archive: $GAME_DIR/shaders.rpf" >&2; exit 1; }
  log=$HOME/.cache/victory/warm.log
fi
cd "$root"
# run prepares or updates the prefix. runinprefix preserves console output,
# exit status and argument boundaries without passing title arguments to cmd.
"$PROTON/proton" run 'C:\windows\system32\cmd.exe' /c exit
vkd3d=${VICTORY_VKD3D_DIR:-$HOME/.local/share/victory/vkd3d-proton}
if [[ $vkd3d != 0 && ( -d $vkd3d || -n ${VICTORY_VKD3D_DIR:-} ) ]]; then
  for dll in d3d12.dll d3d12core.dll; do
    [[ -s $vkd3d/$dll ]] || { echo "Missing VKD3D runtime: $vkd3d/$dll" >&2; exit 1; }
    [[ ! -e ${exe%/*}/$dll ]] || { echo "App-local $dll shadows VICTORY_VKD3D_DIR; remove it before selecting this runtime." >&2; exit 1; }
  done
  for dll in d3d12.dll d3d12core.dll; do
    cp --remove-destination "$vkd3d/$dll" "$STEAM_COMPAT_DATA_PATH/pfx/drive_c/windows/system32/$dll"
  done
  echo "VKD3D runtime: $vkd3d" >&2
fi
: > "$log"
tail -n +1 -f "$log" & tail_pid=$!
trap 'kill "$tail_pid" 2>/dev/null || true' EXIT
if ((warm)); then
  warm_args=(--used)
  ((warm_all)) && warm_args=()
  {
    "$PROTON/proton" runinprefix "$exe" shaders "$(winpath "$GAME_DIR/shaders.rpf")" &&
    "$PROTON/proton" runinprefix "$exe" warm "${warm_args[@]}" --jobs 2
  } >> "$log" 2>&1
else
  "$PROTON/proton" runinprefix "$exe" run "$(winpath "$GAME_DIR/game_scarlett_master.exe")" \
    --execute "${extra[@]}" "$@" >> "$log" 2>&1
fi
