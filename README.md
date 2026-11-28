# VIctory on an RX 7900 XTX

A fork of [VIctory](https://github.com/Marvisak/VIctory), a compatibility layer
that runs an Xbox Series title natively on Windows from files the user supplies.

## The goal

**A stable 30 fps or more without ray tracing, then as high a frame rate and as
low frame times as the PC allows**, on an AMD RX 7900 XTX first and on PCs with
32 GB (later 16 GB) of RAM.

The way there is **porting, not emulating**: patching the title's renderer so it
behaves the way a PC renderer does, rather than having the layer watch and copy
the console's shared memory every frame. Shaders are translated ahead of time
into a versioned store that is kept between builds. Ray tracing stays optional
and off by default. The picture comes after the frame rate: texture pop-in and
lighting that is too bright or too dark when walking indoors are next in line.

**This repository contains no game files, code or assets.** You need your own
copy of the game. It is not affiliated with or endorsed by the game's developer
or publisher.

## Where it stands (2026-11-26)

The measurements below come from one Windows 11 PC with an Intel i9-12900K,
64 GB of system RAM and a Radeon RX 7900 XTX (24 GB of dedicated video memory).
Ray tracing was off for these runs.

| | |
|---|---|
| City street, Series S profile, renderer patches 1, 2, 5, 6 and 7 on | about 45 ms a frame (about 22 fps, 44.9 ms in run merge-5) |
| Same, patches 1, 2, 5 and 6 | 45.6 ms, p95 47 ms |
| Same, patches 1, 2 and 5 | 47.3 ms (about 21 fps), p95 49 ms |
| Series X profile, patches 1+2 | about 53 ms (about 19 fps) |
| Same scene before the patches | 57-75 ms (13-17 fps) |
| Shaders the title uses that translate | all of them (25,790 of 25,985; the rest are unused geometry shaders) |
| Memory | about 30 GB of private memory, 10.5 GB of VRAM: **64 GB of RAM recommended** for now |

It started at 280 ms a frame in the same scenes three days earlier. What sets
the frame now is the one thread that submits the title's work to the card
(about 40 ms); the card itself needs about 36 ms and now waits about 7 ms a frame with nothing queued.

### Reports from other GPUs

| GPU and build | What the contributor observed |
|---|---|
| Radeon RX 9060 XT (16 GB), `cd8dfc0` with local changes | In the same Series X interior at 1080p, the game averaged 19.8 fps with ray tracing off and 15.6 fps with it on. Indirect lighting showed white patches and dark smears. [Run settings and results](https://github.com/Belobug/VIctory-Belobug-AMD/issues/313) |
| GeForce RTX 3090 (24 GB), `a-publier@cd8dfc0` | The prison rendered. Two warm Series S runs averaged 545 and 532 ms per frame. The contributor reported 10.0 and 10.2 GB of VRAM in those runs. [Run settings and results](https://github.com/Belobug/VIctory-Belobug-AMD/issues/333) |
| Intel Arc B580 (12 GB), revision unreported | Startup and initial menu navigation worked. Further menu interaction slowed to about 0.7 fps before D3D12 device removal. [Crash report](https://github.com/Belobug/VIctory-Belobug-AMD/issues/98) |

The 10.5 GB of VRAM in the RX 7900 XTX table is the usage reported for that run.
Memory use and frame time depend on the scene and settings. The [ray-tracing notes](docs/fork-ray-tracing.md)
describe which lighting paths run and the remaining rendering issues.

### Renderer patches (off by default while they are tested)

| Switch | What it does |
|---|---|
| `VICTORY_PORT_CONSTANTS=1` | The title's 174 MB constants heap is read by the card where the title writes it: no uploads, no fills |
| `VICTORY_PORT_DESCRIPTORS=1` | The title's descriptor-table stores are patched (byte-checked) to report the slots they write, instead of a scan of ~600,000 slots a frame |
| `VICTORY_PORT_CBV=1` | Translated shaders read constant buffers in place as raw bytes (~22,000 fills a frame to none; -4.7 ms) |
| `VICTORY_PORT_GUARD=1` | The write guards' lock is shared by faults and refreshes, with a claim per 64 KiB block; the submission's planning runs beside it (title threads' waits 29 ms to ~2 ms a frame; -2 ms) |
| `VICTORY_PORT_JOURNAL=1` | The heaps' records are asked for at the title's submit, and the journal's notes are split into 64 parts with locks of their own (the submit thread's waits ~5 ms + 1 ms to ~0.3 ms; -1 to -3 ms) |

### Other switches

| Switch | What it does |
|---|---|
| `--console series-s` | The Series S profile: 1080p output, about 5 ms faster, a softer picture |
| `VICTORY_OUTPUT=1920x1080` | The title renders to that output size itself (Series X profile; about 16 ms less card time) |
| `VICTORY_FRAME_INTERVAL_MS=16.667` | Lets the title go above 30 fps (menus and videos reach 60; the game's clock stays right) |
| `VICTORY_AMBIENT_SETTLE` | How fast light settles after walking indoors (on by default, `250,3`; `0` turns it off) |
| `VICTORY_TEXTURE_STORE=1` | Converted textures kept between runs (about 8 ms a frame for now: off) |
| `VICTORY_KBM_GTA=1` | Optional GTA V PC-style keyboard and mouse mapping on the stand-in pad: `F2` or `` ` `` (`~`) toggles mouse-look and auto-hides the cursor while locked (`Esc`/`P`/focus loss unlocks and restores it), LMB/RMB = RT/LT, MMB/`C` = R3, `Shift` = A, `Space` = X, `R` = B, `F` = Y, `Tab` = LB, `Q` = RB, `Ctrl` = L3, `E` = D-pad Right, `V` = View. Tune with `VICTORY_MOUSE_SENS` (default `1.0`) and `VICTORY_MOUSE_INVERT_Y=1` (or pass via `scripts\play.ps1 -More @{VICTORY_KBM_GTA='1'}`) |

What is known to be wrong:

- Trees, signs and far objects flicker in the distance in some places.
- Lighting is too bright or too dark after walking indoors, until the title has
  run for a while; rooms with little direct light are too dark without `-RayTracing`.
- Textures of what just came into view appear late while the title streams.
- The first run of a new build stutters while the driver makes pipelines
  (`victory warm` makes them ahead).
- Recording a frame in the world makes the title's own watchdog end it.

## How to run it

You need Windows 10/11 x64, a CPU with AVX2, a Direct3D 12 GPU with shader
model 6.6 and mesh shaders, Rust (the toolchain is pinned), the MSVC build
tools, and your own dump of the title.

```powershell
git clone https://github.com/avatarmanz/VIctory-7900XTX
cd VIctory-7900XTX
copy victory.example.toml victory.toml      # then set your paths, outside this folder
cargo build --locked --profile diag -p victory --features diagnostics
scripts\play.ps1 -Exe <path of your copy's executable>
```

The launcher requests light device removal diagnostics (DRED) by default with
`-Build diag`. DRED requires `--features diagnostics`. For a release binary
built with that feature, request DRED with
`-Build release -More @{VICTORY_D3D12_DRED='light'}`.

`scripts\play.ps1 -Safe` leaves out the newest, faster ways; try it first when
something is wrong. `-RayTracing` turns the title's ray-traced indirect light on.

`scripts\play-sh.ps1 -GameDir <dir>` runs native Windows with `scripts/play.sh`'s
defaults (gameplay build, Series X, same switches as `-Quality`, `-Fsr`, `-Warm`).
Build with `cargo build --locked --profile gameplay -p victory --features gameplay`.

### Linux / Proton gameplay options

The experimental `bash scripts/play.sh` launcher uses the
optimized gameplay build and Series X. Ray-traced lighting defaults off;
`--rt` restores it. Explicit environment values override launcher defaults.
All launch defaults, including `VICTORY_WC_NO_BACK=1`, live in this checkout's
`scripts/play.sh`; binaries come from this checkout's `target` directory.
Caches, Proton prefix and saved games remain outside the checkout.
Build with `cargo xwin build --locked --profile gameplay -p victory --features gameplay --target x86_64-pc-windows-msvc`.
Run `bash scripts/play.sh --gameplay --quality` for quality with reduced CPU
logging overhead. `--release` selects a separate full-logging executable; rebuilding
gameplay does not update it. `--fast` is a compatibility flag, not a build selector.

- `--aa`: rejected because its FXAA uses the Series S display composition path.
  The launcher no longer selects Series S; use `--quality` for native 1440p.
- `--quality`: Series X, 2560x1440 output and native render scale using the
  title's own upscaler. Sharper input costs more GPU work; FPS is not guaranteed
  to improve. Override with `VICTORY_OUTPUT` and
  `VICTORY_RENDER_SCALE` if needed.
- Native 3440x1440 is not a supported title mode. Use 16:9 output without
  stretching; these options do not add ultrawide FOV or HUD support.
- `VICTORY_PORT_JOURNAL=1` is an experimental CPU-lock reduction to A/B against
  the same save and camera, not a default. Keep `VICTORY_PORT_CONSTANTS=0`:
  in-place constants produced a black scene on this RX 7900 XT / Proton setup.

Gameplay builds omit placed-texture diagnostic tracking (ported from
[VIctory-NVIDIA commit 5b36758982a2](https://github.com/trustno1-coder/VIctory-NVIDIA/commit/5b36758982a2))
and avoid worker dispatch for empty/single-item refresh batches. They also skip
per-copy timers and shared timing-counter updates when INFO logging is compiled
out; diagnostics retain those measurements. Refresh accounting uses a fixed
array instead of allocating a temporary vector. These remove
CPU work; measured gameplay FPS gains still require an equivalent-scene A/B.
Runtime-created placeholder holes are tracked explicitly, including on Proton
builds without the native region-information query used to cache them. Mapping,
private replacement and release invalidate that tracking; ordinary reservations
remain uncached. `VICTORY_KNOWN_HOLES=0` disables hole caching for comparison.
`bash scripts/test-play.sh` checks launcher defaults without starting the game.

Six quarantined compute pipelines reproduced a recursive dominator-analysis
stack overflow in Proton's older dxil-spirv compiler, not a missing FSR setting.
All six created successfully in isolated RX 7900 XT / RADV probes with
vkd3d-proton `00b6ef0575d762cac67c78c9933c05737a6e6bd8` rebuilt using
dxil-spirv `b540c8a2484eecc7c2155994c806bbd8a8706f41`.
This verifies pipeline creation, not correct rendering or all gameplay hangs.

For that compiler fix, place the matching **x64** `d3d12.dll` and `d3d12core.dll`
from the rebuilt VKD3D runtime in `~/.local/share/victory/vkd3d-proton`, or set
`VICTORY_VKD3D_DIR` to their directory. The Linux launcher installs both into
its prefix after Proton initialization; it never changes the Proton installation.
An incomplete explicit override or an app-local DLL that shadows it stops launch.
`VICTORY_VKD3D_DIR=0` uses Proton's stock runtime, restored during initialization.
Pipeline warm/quarantine fingerprints now include the loaded D3D12 DLL contents,
so a compiler change retries old failures without deleting `warm-bad.txt` or
disabling crash protection. Translated shader caches remain reusable.

`--warm` translates the shader archive and warms pipelines used in earlier runs.
`--warm-all` warms every recorded pipeline (about 94,000 on an RX 7900 XT took
about 18 minutes the first time). The vkd3d shader cache lives in
`VICTORY_CACHE_DIR`, outside the checkout; an explicit `VKD3D_SHADER_CACHE_PATH`
overrides it. Neither mode supplies missing translator stages: the 195 merged
geometry programs (stripped bitcode, used by no recorded pipeline) still need
geometry translation and host pipeline support.

Additional VIctory-NVIDIA performance ports cover #444 (dynamic descriptor
bitsets), #448 (dense active heap ranges), #285 (common indirect signatures),
#347 (cached handles and allocation reuse), #318 (batched refresh checks),
#145 (AVX2 copy-back comparisons), #181 (exact-view buffer recycling),
#283 (warm pipeline scheduling), #340 (pressure-aware sweep cadence), and
the safe portions of #207 and #390. The #390 render-target transition cache
is excluded because resource transitions outside that cache can invalidate it.
The #207 ordinary-reservation placeholder fallback and persistent negative
query caches are excluded; existing explicit placeholder tracking remains.
Pipeline priority changes synchronize worker identity with waiters, and recycled
buffers wait for queued as well as started GPU submissions.

Rescanning keeps the existing 16-part cycle and `VICTORY_TEXTURE_HASH_EVERY=8`.
The configurable heap-rescan interval is excluded because selection and eviction
must use the same partition count. `VICTORY_EXACT_POOL_MB=0` disables buffer
pooling; `VICTORY_PIPELINE_BOOST=0` disables waiter priority boosts;
`VICTORY_PIPELINE_SLOW=1` retains cold-cache throttling on warm libraries.
`VICTORY_SWEEP_EVERY_MS=1500` restores the previous forced-sweep cadence
(default: 15000 ms). These ports do not
establish an FPS gain: compare the same save, camera and gameplay build.

Focused ports from DexNom/VIctory `5f4c3df4` alternate texture retries with
new uploads and let texture reads proceed during unrelated memory remaps.
Remap protection includes entire temporarily unmapped views, including batch
destinations; existing Proton placeholder tracking is retained.
`VICTORY_RANGE_MAPPING=0` restores global exclusion for comparison.
`VICTORY_PARALLEL_PRELUDES=1` opts into worker recording of sufficiently large
batches of independent transition preludes. State planning and GPU submission
stay ordered. Repeated command lists, small batches, and preludes containing
uploads or depth-twin copies stay serial to preserve their snapshot ownership.
This switch defaults off. These ports do not establish a Linux FPS gain.

For PC FSR 4.1.2, set `[paths].fidelityfx_dir` in `victory.toml` or
`VICTORY_FIDELITYFX_DIR` to the folder containing AMD's signed
`amd_fidelityfx_upscaler_dx12.dll`. Use the DirectX 12 upscaler in
`Kits/FidelityFX/signedbin`. [AMD FSR SDK 2.4.0](https://github.com/GPUOpen-LibrariesAndSDKs/FidelityFX-SDK/tree/v2.4.0/Kits/FidelityFX/signedbin)

`scripts\play.ps1 -Exe <path> -Fsr4K quality` selects 2560×1440 input for
the retail 1.0.2.1 Series X 4K SDR profile. `balanced` selects 2258×1270
and `performance` selects 1920×1080. All three output 3840×2160. With
`victory run` directly, set `VICTORY_FSR_4K` to the preset name.
AMD's SDK offers FSR 4.1.2 for some cards only. Where it does not, the
newest FSR 3.1 it offers is used in its place and the log says so; its
picture differs from FSR 4's. Where it offers neither, the run stops
before the title starts and names the versions that were offered.
The log reports the provider at context creation and the actual input and
output sizes at the first successful temporal dispatch. The title profile
and PC FidelityFX bridge were ported from [DexNom/VIctory](https://github.com/DexNom/VIctory/commit/ab34a8b21477c94da2a6cf07249138e8bc84602e).

Render-XOR texture addressing is also ported from that snapshot, selecting
Series X or Series S pipe/bank equations with the console model. This enables
uploads and readbacks of single-layer, single-mip, single-sampled `SW_64KB_R_X`
(`Swizzle(27)`) 2D textures with 2-, 4-, or 8-byte uncompressed elements and no
additional base pipe XOR. Other XOR layouts remain unsupported. This fixes a
texture-copy gap, not the separate driver compiler hangs or all black materials.

### Experimental FSR 3 frame generation

The host can now use AMD's proxy swap chain to generate intermediate frames,
using depth, motion vectors, jitter, timing and camera values from each successful
PC upscale. It is **off by default** and works in gameplay, release and diagnostics
builds. This port has not yet been verified in gameplay on this fork; compilation
and launcher tests do not establish working interpolation or correct frame pacing.

Put both `amd_fidelityfx_upscaler_dx12.dll` and
`amd_fidelityfx_framegeneration_dx12.dll` from the same AMD SDK 2.4.0
`Kits/FidelityFX/signedbin` folder in `VICTORY_FIDELITYFX_DIR`. Keep the SDK's
companion files there too. The frame generator explicitly selects the built-in
FSR 3 provider, not the FSR 4 frame generator that needs additional camera matrices.
The upscaler independently selects its supported FSR 4.1.2 or FSR 3.1 provider.

Linux/Proton, from this checkout (existing Proton and compiler setup still applies):

```bash
cargo xwin build --locked --profile gameplay -p victory --features gameplay --target x86_64-pc-windows-msvc
VICTORY_FIDELITYFX_DIR=/absolute/path/to/Kits/FidelityFX/signedbin \
  bash scripts/play.sh --fsr performance --framegen
```

Windows, after building the selected profile:

```powershell
$env:VICTORY_FIDELITYFX_DIR = 'D:\FidelityFX\signedbin'
scripts\play.ps1 -Exe <path> -Fsr4K performance -FrameGeneration
```

`--fsr` selects Series X and the existing **3840x2160 SDR** profile; `performance`
uses a 1920x1080 input. Do not combine it with `--aa`, `--quality`, or inherited
output/render-scale/upscaler overrides. Direct runs require both
`VICTORY_FSR_4K=performance` and `VICTORY_FIDELITYFX_FRAMEGEN=1`.

Check the log for **`FidelityFX frame generation: generated frames`**, not merely
proxy creation or successful upscaling. Its `generated` counter records successful
SDK generation callbacks, not independently measured displayed FPS. Compare an
otherwise identical run with `VICTORY_FIDELITYFX_FRAMEGEN=0` (omit `--framegen`).
The one-time verification line uses warning level so gameplay builds retain it;
`hudless=true` confirms a matching pre-HUD snapshot was supplied. The Series X
HUD blend is recognized by its shader pair and the scene is copied before that
draw. AMD receives this HUD-less color for UI exclusion. Missing inputs, an
unrecognized HUD pass, or a mismatched presented texture suspend interpolation
instead of interpolating the HUD. This is not separate UI rendering; translucent
UI and later post-processing can still artifact. SDK errors are logged. Only
RGBA8 SDR swap chains are supported.
Serialized submissions (normally enabled by the launcher's `VICTORY_THIN=1`)
are required; `--safe` without inherited submission overrides skips interpolation.
Async FSR compute stays disabled, while DXGI
Present uses a stable sync interval of zero instead of toggling VSync with FG.
Generated frames do not increase simulation FPS or fix CPU bottlenecks.

Safeguards compared with [VIctory-NVIDIA at 64d4931b3dd9](https://github.com/trustno1-coder/VIctory-NVIDIA/tree/64d4931b3dd90305134512b805fc98f04119fb6e):
native host depth/motion descriptions, HUD copies restricted to recently
presented targets and one per command-list recording, and context reuse when
dynamic render resolution shrinks. These address integration differences, not
proof that black flashes are fixed. For a reproducible report, use
`VICTORY_TRIAL_LOG="$HOME/.cache/victory/framegen.log"` and compare the same scene
with `--framegen` omitted and `VICTORY_FIDELITYFX_FRAMEGEN=0`.

Core integration adapted from [AwkGrep256's frame-generation PR #1917](https://github.com/Marvisak/VIctory/pull/1917),
pinned at `a716e0493cb93f102ea62e3a8612b2114ff3a34f`, including its matched
pre-HUD capture with a fail-closed fallback. [SlaktarnVI](https://github.com/Slaktarn700/SlaktarnVI) is an alternative
Linux fork reporting in-game FSR plus frame generation on an RX 9070 XT; that is
an author report, not verification of this port or of RX 7900-series behavior.

On a hybrid-graphics PC, the runtime and offline pipeline checks prefer a
high-performance adapter with Shader Model 6.6. The runtime logs its adapter
name, PCI vendor and device IDs, and dedicated VRAM. Set
`VICTORY_D3D12_ADAPTER` to a zero-based DXGI index or part of the adapter's
name to select it explicitly. With the launcher, pass
`-More @{VICTORY_D3D12_ADAPTER='NVIDIA'}`.

Before the first run, ahead of time (both can be stopped and go on later):

```powershell
target\diag\victory.exe shaders <the shader archives>   # every shader translated, minutes
target\diag\victory.exe warm --used                     # pipelines earlier runs drew with, for a new driver or build
```

Commands, debugging switches and upstream's own description:
[docs/README-fxceless.md](docs/README-fxceless.md). Every `VICTORY_...` switch is
described in a comment where it is read.

## What is different here

In short; the reasons and the measurements are in [docs/findings.md](docs/findings.md).

- **List calls are written down, not carried out, on the title's threads**
  (`VICTORY_THIN`): eight threads of ours translate them.
- **Submissions are prepared by a thread of ours and joined**
  (`VICTORY_ASYNC_SUBMIT`, `VICTORY_JOIN_PARTS`), with what can be spread over
  threads spread: refreshes, compares (AVX2), descriptor records, landings.
- **What shaders wrote comes back beside the write guards**, by the dwords that
  changed, on a thread of its own (`VICTORY_RELAY`, `VICTORY_LAND`).
- **Buffer fills that need bytes still on the card are done on the card**
  (`VICTORY_CARD_STEPS`) instead of waiting for it.
- **The title's writes are caught more cheaply**: one view opened at a fault,
  blocks that rest, places in the title's code that look before they write.
- **Textures go up on a copy queue of their own** and a slot shows one only after
  its upload ran, which also ended a device loss that came every 15 minutes or so.
- **Boats float**: textures that shaders write and the title's CPU reads go back
  to title memory (from fxceless and Geckomacabre, on by default here).
- **Frame record and replay** with per-pass times and shader variants compared
  turn by turn ([docs/replay.md](docs/replay.md)).

## Credits

This is a tree of other people's work with more on top. The history is kept, and
commits taken from elsewhere name the commit and its author.

- **[VIctory](https://github.com/Marvisak/VIctory)** by Marvisak and its
  contributors: the loader, the runtime services, the Direct3D 12 back end and
  the shader recompiler.
- **[fxceless/victory-fork](https://github.com/fxceless/victory-fork)**: the fork
  this one started from, and the people whose pull requests it carries.
- **[DexNom/VIctory](https://github.com/DexNom/VIctory)**: ray tracing fixes,
  cube gradients, sparse textures.
- **[Belobug/VIctory-Belobug-AMD](https://github.com/Belobug/VIctory-Belobug-AMD)**:
  the ambient light idea, pipeline workers, and work by romainhedouin.
- **[FQY55kai/ZJOU-VICTORY](https://github.com/FQY55kai/ZJOU-VICTORY)**.
- **[myokex/victory-amd](https://github.com/myokex/victory-amd)**: the guard over
  every view of a page (with Spexivus, joroyt and tightfall), and Joshua Odom's
  reads into title memory.
- **Geckomacabre** and **cxy0072019-sketch**: the texture read-back.
- **[XCL](https://github.com/ivall/xcl)** (GPL-2.0-only) was read for how the same
  title behaves under another layer; no code of it is here.
- This fork's changes were made with [Claude Code](https://claude.com/claude-code).

## License

GPL-3.0-or-later, as VIctory. See [LICENSE](LICENSE); the one file that is not
covered is named in [docs/asset-policy.md](docs/asset-policy.md).
