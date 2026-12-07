# === Qwen4-35B-A3B UD-IQ4_XS + Q8_0 PLE champ settings (Official Strata 0.2.28+) ===

# Adjust ONLY these two variables for other hardware if needed:
$VramReserveMiB = "1088"   # 12 GB display GPU: 1088 (1152 if heavy browser/apps open); 16-24 GB GPU: 768-1024
$PcieFrac       = "0.15"   # PCIe 4.0 x16 + fast DDR5 CPU: 0.15; slower CPU / PCIe 5.0: 0.20-0.25

$dataDir   = Join-Path $env:USERPROFILE "Documents\Strata"
$modelDir  = Join-Path $dataDir "models\qwen4-35b-a3b"
$packDir   = Join-Path $dataDir "packs\qwen4-35b-a3b-ud-iq4_xs"
$trunkPath = Join-Path $modelDir "trunk40-UD-IQ4_XS.gguf"
$plePath   = Join-Path $modelDir "Qwen4-35B-A3B-PLE-Q8_0.gguf"
$mmproj    = Join-Path $modelDir "mmproj-BF16.gguf"
$profilez   = Join-Path $modelDir "expert-profile-40x256.bin"
$mtpDir    = Join-Path $modelDir "mtp-rt"

$ctlDir    = (Get-ChildItem "$env:LOCALAPPDATA\Strata\components\control" -Directory |
              Sort-Object Name -Descending | Select-Object -First 1).FullName
$visionExe = (Get-ChildItem "$env:LOCALAPPDATA\Strata\components\shapes\q4_lite\engine" -Recurse -Filter "strata-vision.exe" |
              Sort-Object FullName -Descending | Select-Object -First 1).FullName
$vocabEn   = Join-Path $ctlDir "data\draft_vocab_en.bin"

$launchDir = Join-Path $env:LOCALAPPDATA "Strata\launch"
New-Item -ItemType Directory -Force $launchDir | Out-Null
$cfgPath   = Join-Path $launchDir "qwen4-ud-iq4_xs-256k-champion.json"
$logPath   = Join-Path $launchDir "qwen4-ud-iq4_xs-256k-champion.engine.log"

$baseArgs = @(
    "--pack", $packDir,
    "--native", $trunkPath,
    "--native-dense-gguf", $trunkPath,
    "--expert-profile", $profilez,
    "--expert-cache", "auto",
    "--prefill", "4096",
    "--kv", "int8",
    "--max-context", "262144",
    "--kv-resident", "16384",
    "--vision", $mmproj
)

$tunedArgs = @(
    "--vram-reserve-mib", $VramReserveMiB,
    "--pcie-frac", $PcieFrac,
    "--mtp-draft-vocab", $vocabEn,
    "--mtp-q4", "all",
    "--short-read", "128",
    "--ple-gguf", $plePath
)

$allArgs = $baseArgs + $tunedArgs

$cfg = [ordered]@{
    exe                  = "component:strata-q4-lite"
    args                 = $allArgs
    args_written         = $allArgs
    args_derived         = $allArgs
    user_args            = $tunedArgs
    cwd                  = $ctlDir
    tokenizer            = (Join-Path $packDir "tokenizer")
    model_name           = "qwen4-35b-a3b-ud-iq4_xs"
    arch                 = "qwen4exp_q4_lite"
    log                  = $logPath
    lib_dirs             = @()
    host                 = "127.0.0.1"
    port                 = 8080
    open_browser         = $false
    gpu                  = 0
    gpus_asked           = $true
    drafting             = "mtp"
    qwen4_mtp            = $mtpDir
    qwen4_mtp_mode       = "on"
    qwen4_mtp_spec       = 4
    effort               = "high"
    thinking             = "on"
    ui_thinking_written  = "on"
    shape_title          = "Qwen Qwen4-35B-A3B"
    ui_context_chosen    = $true
    ui_resource_baseline = @{}
    ui_resource_profile  = "performance"
    ui_vision_enabled    = $true
    ui_vision_device     = "yes"
    ui_vision_chosen     = $true
    state_epoch          = 1
    vision               = [ordered]@{
        exe        = $visionExe
        mmproj     = $mmproj
        model      = $trunkPath
        gpu        = $false
        max_tokens = 300
        threads    = 12
    }
}

# Stop any existing Strata instance, write UTF-8 (no BOM) config, and launch directly via server.py
strata launch --stop 2>$null
[System.IO.File]::WriteAllText($cfgPath, ($cfg | ConvertTo-Json -Depth 10), [System.Text.UTF8Encoding]::new($false))
Write-Host "Starting Qwen4 Champion from $cfgPath ..."
& "$ctlDir\python\python.exe" "$ctlDir\serve\server.py" --engine strata --config $cfgPath