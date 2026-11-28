# Windows port of scripts/play.sh without Proton: same defaults (gameplay build, Series X,
# ray tracing off, play.sh's VICTORY_* settings); environment overrides defaults.
#   scripts\play-sh.ps1 -GameDir <dir with game_scarlett_master.exe> [-Build gameplay|release|diag]
#       [-Safe] [-RT] [-Quality | -Fsr MODE] [-FrameGen] [-Warm | -WarmAll] [-- extra victory args]
# -Quality   2560x1440 output, native render scale; more GPU work.
# -Fsr MODE  SDR 4K, PC FSR quality/balanced/performance. -FrameGen needs it and VICTORY_FIDELITYFX_DIR.
# -Warm      translate the shader archive, build previously used pipelines, then exit (-WarmAll: every pipeline).
# GameDir falls back to GAME_DIR, then VICTORY_GAME_DIR.
# ponytail: keeps play.sh's settings, some of which work around Proton (VICTORY_PORT_CONSTANTS=0); override via env if needed.
param(
    [string]$GameDir = $(if ($env:GAME_DIR) { $env:GAME_DIR } else { $env:VICTORY_GAME_DIR }),
    [ValidateSet('gameplay', 'release', 'diag')][string]$Build = 'gameplay',
    [switch]$Safe,
    [switch]$RT,
    [switch]$Quality,
    [ValidateSet('quality', 'balanced', 'performance')][string]$Fsr,
    [switch]$FrameGen,
    [switch]$Warm,
    [switch]$WarmAll,
    [Parameter(ValueFromRemainingArguments)][string[]]$Rest = @()
)
$ErrorActionPreference = 'Stop'
function Set-Default($k, $v) { if (-not [Environment]::GetEnvironmentVariable($k)) { Set-Item "Env:$k" $v } }
function Fail($msg) { [Console]::Error.WriteLine($msg); exit 2 }

if ($RT) { Set-Default VICTORY_BVH_BUILDER 1 }
if ($WarmAll) { $Warm = $true }
if (-not $Fsr -and $env:VICTORY_FSR_4K -and $env:VICTORY_FSR_4K -ne '0') { $Fsr = $env:VICTORY_FSR_4K }
if ($Fsr) {
    if ($Fsr -notin 'quality', 'balanced', 'performance') { Fail 'Invalid FSR preset.' }
    if ($Quality) { Fail '-Fsr cannot be combined with -Quality.' }
    foreach ($k in 'VICTORY_OUTPUT', 'VICTORY_RENDER_SCALE', 'VICTORY_UPSCALER') {
        if ([Environment]::GetEnvironmentVariable($k)) { Fail "Unset $k when using -Fsr; the FSR preset owns these settings." }
    }
    $env:VICTORY_FSR_4K = $Fsr.ToLowerInvariant()
}
if ($FrameGen) { $env:VICTORY_FIDELITYFX_FRAMEGEN = '1' }
if ($env:VICTORY_FIDELITYFX_FRAMEGEN -and $env:VICTORY_FIDELITYFX_FRAMEGEN -notin '0', '1') { Fail 'VICTORY_FIDELITYFX_FRAMEGEN must be 0 or 1.' }
if ($env:VICTORY_FIDELITYFX_FRAMEGEN -eq '1' -and -not $Fsr) { Fail '-FrameGen requires -Fsr quality, balanced or performance.' }

if (-not $GameDir -or -not (Test-Path (Join-Path $GameDir 'game_scarlett_master.exe'))) {
    Write-Host "No game exe in '$GameDir'. Pass -GameDir or set GAME_DIR."; exit 1
}
$GameDir = (Resolve-Path $GameDir).Path
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$victory = Join-Path $root "target\$Build\victory.exe"
if (-not (Test-Path $victory)) {
    $features = @{ diag = ' --features diagnostics'; gameplay = ' --features gameplay'; release = '' }[$Build]
    Write-Host "No $victory. Build: cargo build --locked --profile $Build -p victory$features"; exit 1
}
if ($Build -eq 'release') { [Console]::Error.WriteLine('Release uses full logging. For lower CPU overhead, use -Build gameplay.') }

if ($Quality) { Set-Default VICTORY_OUTPUT 2560x1440; Set-Default VICTORY_RENDER_SCALE 1; Set-Default VICTORY_UPSCALER 6 }
if ($Build -eq 'gameplay') {
    Set-Default VICTORY_PANEL 0
    Set-Default VICTORY_LOG $(if ($env:RUST_LOG) { $env:RUST_LOG } else { 'warn' })
}
$defaults = [ordered]@{
    VICTORY_PIPELINE_WAIT_MS = 8; VICTORY_CARD_BUFFERS_MIN_KB = 64; VICTORY_PORT_CONSTANTS = 0
    VICTORY_PORT_GUARD = 0; VICTORY_SEND_CHANGED = 1; VICTORY_FAST_CORES = 0; VICTORY_WC_NO_BACK = 1
    VICTORY_PANEL = 1; VICTORY_PIPELINE_BOOK = 1
    VICTORY_TEXTURE_NO_WAIT = 1; VICTORY_RELAY = 2; VICTORY_WIDE_BACK = 1; VICTORY_CARD_REHASH_RUNS = 1
    VICTORY_JOIN_COPIES = 1; VICTORY_INDIRECT_WINDOW = 1; VICTORY_RELAY_COPY = 1; VICTORY_CARD_STEPS = 2
    VICTORY_INDIRECT_BATCH = 2; VICTORY_MAP_THREADS = 1; VICTORY_TITLE_PRIORITIES = 0; VICTORY_CARD_AWAKE = 1
    VICTORY_SHOW_AFTER = 1; VICTORY_BVH_BUILDER = 0; VICTORY_AMBIENT = 0.8
}
foreach ($k in $defaults.Keys) { Set-Default $k "$($defaults[$k])" }
if ($Build -eq 'diag') { Set-Default VICTORY_D3D12_DRED light }
if ($Safe) { Set-Default VICTORY_UNDER_WIDE 0; Set-Default VICTORY_LAND_ECHO 0 }
else { Set-Default VICTORY_THIN 1; Set-Default VICTORY_JOIN_PARTS 8; Set-Default VICTORY_UPLOAD_AHEAD 1 }
$env:VICTORY_GAME_DIR = $GameDir

Push-Location $root   # victory.toml is looked for here
try {
    if ($Warm) {
        $shaders = Join-Path $GameDir 'shaders.rpf'
        if (-not (Test-Path $shaders)) { Write-Host "Missing shader archive: $shaders"; exit 1 }
        & $victory shaders $shaders
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
        $warmArgs = if ($WarmAll) { @() } else { @('--used') }
        & $victory warm @warmArgs --jobs 2
    } else {
        & $victory run (Join-Path $GameDir 'game_scarlett_master.exe') --execute --console series-x @Rest
    }
    exit $LASTEXITCODE
} finally { Pop-Location }
