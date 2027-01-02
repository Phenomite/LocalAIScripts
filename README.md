# Phenom LocalLLM

Less Slop and more an AI-fused repo, for best human-led AI excellence, QoL, and speed.

Needs RTX 3080 (8 GB VRAM), AMD RX 9k+ or better, 32+ GB RAM (96 GB recommended), and PCIe 4+ NVMe SSD:

1. Pre-flight (once):
    - Install latest CUDA 13+ <https://developer.nvidia.com/cuda-downloads>.
    - Dont have any cables plugged into GPU (keep GPU headless, use the motherboard Thunderbolt or DP/HDMI).
    - NVIDIA Control Panel 3D Settings: `CUDA Memory Fallback` -> `Prefer no fallback`, `Power Management Mode` -> `Prefer maximum performance`.
    - BIOS: Re-BAR on, XMP on, Intel 200S Boost On (ArrowLake+).
    - Windows:
        - `Balanced` power scheme in old control panel (yes actually).
        - Edit that and ensure PCIe Link State Power Management is Off.
        - In Win 11 Settings > System > Power > Power Mode `Best Performance`.
        - Win 11 Settings > System > Display > Graphics > Advanced > toggle `Hardware-accelerated GPU scheduling` Off.
        - Win 11 Settings > System > Display > Graphics > Custom settings > Apps used in tandem with AI should use `Power saving` instead of GPU.
2. Install (run in order from this folder):
    - Install Strata: `irm https://github.com/Niko1221/Strata/releases/latest/download/install.ps1 | iex`
    - Install Oh-my-pi chat harness: `0-INSTALL-OMP.bat`
    - (Optional) `1-COPY-MY-SETTINGS.bat`
        - Press Enter for default `RCO-IQ3_S` (or pick a lower/higher quant from `nokeepai`, `unsloth`, or `ISTA-DASLab`).
        - Download the prompted Hugging Face files into the folder it opens.
        - Press Enter to verify files and apply OMP, rules, skills, and Strata settings.
    - (Optional) copy my rules (admin terminal pointed inside this repo):

        ```powershell
        Get-ChildItem -LiteralPath .\rules -Filter *.md | ForEach-Object { $l = Join-Path "$HOME\.omp\agent\rules" $_.Name; if (Test-Path -LiteralPath $l) { Remove-Item -LiteralPath $l -Force }; New-Item -ItemType SymbolicLink -Path $l -Target $_.FullName | Out-Null }
        ```

        ```powershell
        Get-ChildItem -LiteralPath .\rules -Filter *.md | ForEach-Object { $l = Join-Path "$HOME\.gemini\config\rules" $_.Name; if (Test-Path -LiteralPath $l) { Remove-Item -LiteralPath $l -Force }; New-Item -ItemType SymbolicLink -Path $l -Target $_.FullName | Out-Null }
        ```

3. Run:
    - `StrataController.bat`
        - `Start Model`
        - `Start OMP`
    - Or CLI:
        - Start with `strata launch --preset qwen4-unbound-rco-iq3_s --no-tui`
        - Stop with `strata launch --stop`
    - GOTCHA: The Strata GUI does NOT see the `%LocalAppData%/Strata/launch-presets/` and wont have the speed optimisations, it uses the `%LocalAppData%/Strata/install/` folder instead.
4. BONUS (Maya Nemochonk Nano):
    - Clone [Project-Maya](https://github.com/mw00/project-maya) to `Documents\GitHub\project-maya` (important location for using my scripts below);
    - Open `Documents\GitHub\project-maya` right-click Open Terminal > `.\START-MAYA.bat --setup`;
    - Follow the steps to use Nemochonk.
    - Copy this repo's bin folder to your `C:\Users\<user>\.local\bin`;
        - This gives you the ability to type `maya start` directly anywhere.

## My benchmarks

System: RTX 3080 Ti EVGA Ultra 12 GB (headless), Core Ultra 7 270K Plus, 96 GB 6000CL34 DDR5, SN8100 NVMe

Tune: Afterburner 850mV core/pwr curve 2000mhz max, +250mhz memory, 100% power limit.

> The values here default to 16k ctx prefill and decode bench runs. Strata has more granularity on its bench.

### Qwen

- **Niko Strata - Qwen4-35B-A3B Unbound v1.4 RCO-IQ3_S + Q8_0 N-gram + CPU Vision** (DFlash2 EN, applied by `3-COPY-MY-SETTINGS.bat`):
  - Decode: `223-278` (`242` mean / `310` burst & code) tok/s (min-max of short+4k+16k)
  - 4k prefill: `4242-4450` tok/s (min-max)
  - 16k prefill: `5415-5484` tok/s (min-max)
- **Niko Strata - Qwen3.8FN IQ3_XXS** (Dflash2 EN):
  - `~75-83` tok/s decode, `~1470-1505` (`4k`) / `~1820` (`16k`) tok/s prefill.

### Mistral 5 Nemochonk Nano

- **Maya (2.0) - Small / IQ2_M (my custom CreeJee subspace patches for Maya in `bin/patches`)**
  - `~105` tok/s decode, `~1560` prefill.
- **Niko Strata (Engine 0.1.101)- IQ2_XS ([Unified CreeJee](https://huggingface.co/CreeJee/NemoChonk-Nano-95B-A7B-Unified-GGUF))**
  - `~102` tok/s decode, `~3000` prefill.

### DeepSeek 4.1 Flash 1214

- **Maya (1.2.32) - IQ2_XXS + Q6 n-gram + CPU Vision** (DSpark XS2):
  - `~27-35` tok/s decode, `1500` tok/s prefill.

## Configs

### Qwen38FN

<details>

#### Single requests - Dflash2

```json
// Roaming - launch-presets/*.json:
"draft_vocab": "en",
"drafting": "dflash2",
"extra": {
    "STRATA_HC_REQ8": "1"
},

// Local - launch/*.json:
"drafting": "dflash2",
"user_args": [
    "--vram-reserve-mib",
    "960",
    "--kv-resident",
    "20480",
    "--short-read",
    "128",
    "--mtp-draft-vocab",
    "C:\\Users\\Bob\\Documents\\Strata\\mtp\\rt\\draft_vocab_en.bin",
    "--pool-affinity",
    "all",
    "--pool-workers",
    "23",
    "--host-core",
    "last",
    "--pcie-frac",
    "0.25",
    "--spec",
    "6",
    "--draft-conf",
    "0.5"
],
```

#### Parallel requests - MTP

```json
// Roaming - launch-presets/*.json:
"draft_vocab": "en",
"drafting": null,
"extra": {
    "STRATA_HC_REQ8": "1"
},

// Local - launch/*.json:
"drafting": "mtp",
"user_args": [
    "--vram-reserve-mib",
    "960",
    "--kv-resident",
    "20480",
    "--short-read",
    "128",
    "--mtp-q4",
    "all",
    "--mtp-hnorm",
    "stream",
    "--mtp-draft-vocab",
    "C:\\Users\\Bob\\AppData\\Local\\Strata\\components\\control\\0.1.70\\data\\draft_vocab_en.bin",
    "--pool-affinity",
    "all",
    "--pool-workers",
    "23",
    "--host-core",
    "last",
    "--pcie-frac",
    "0.25",
    "--spec",
    "4",
    "--spec-min-p",
    "0.7"
],
```

</details>

### Maya `DS41 1017`

<details>

```json
 "args": [
  "--max-context", "262144",
  "--prefill-chunk", "4096",
  "--reserve-mib", "384",
  "--tp", "1",
  "--threads", "on",
  "--cpu-threads", "20",
  "--experts", "5",
  "--dspark", "on",
  "--dspark-conf", "0.15",
  "--vision", "off",
  "--parallel", "1",
  "--mmap-experts", "on",
  "--ssd-cache", "auto",
  "--ssd-policy", "lfu"
 ],
 "env": {
  "MAYA_DS4_STREAM": "0",
  "DS4_STREAM_WIN": "0",
  "DS4_LAND": "0",
  "DS4_STREAM_ZC": "0",
  "MAYA_VRAM_LATE_MB": "0",
  "MAYA_DS4_DRAFT_VRAM": "0",
  "MAYA_DS4_MARKOV_Q8": "1",
  "MAYA_DS4_ROUTER_BF16": "1",
  "MAYA_DS4_HC_FUSE": "2",
  "MAYA_DS4_ROUTE_FUSE": "2",
  "MAYA_DS4_DECODE_TRIM": "15",
  "DS4_DSPARK_SAMPLE": "1",
  "MAYA_DS4_DRAFT_COST": "1",
  "DS4_RING_MB": "64",
  "DS4_LANE_SPIN_US": "50",
  "DS4_STORE_ROOM_GB": "8",
  "DS4_STORE_UNBUFFERED": "1",
  "DS4_STORE_THREADS": "16",
  "DS4_EG_ZONE_KB": "4096",
  "MAYA_DS4_SLOT_KEEP": "1",
  "MAYA_DS4_SLOT_CAP": "8",
  "MAYA_DS4_SLOT_RAM_GB": "1",
  "MAYA_DS4_SLOT_GB": "32",
  "MAYA_DS4_RESTORE_POINTS": "6",
  "MAYA_DS4_KEEP_THINKING": "1"
 },

 "sampling": {
  "temperature": 0.9,
  "top_p": 0.95
 },
```

</details>
