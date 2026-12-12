@echo off
setlocal EnableExtensions
title Copy OMP and Strata Settings

set "SETTINGS_SELF=%~f0"
set "SETTINGS_ROOT=%~dp0"
set "SETTINGS_ARGS=%*"
set "PS_EXE="

for /f "delims=" %%I in ('where.exe pwsh.exe 2^>nul') do call :ProbePs "%%~I"
if not defined PS_EXE for /d %%D in ("%ProgramFiles%\PowerShell\*") do call :ProbePs "%%~fD\pwsh.exe"
if not defined PS_EXE call :ProbePs "%LOCALAPPDATA%\Microsoft\WindowsApps\Microsoft.PowerShell_8wekyb3d8bbwe\pwsh.exe"
if not defined PS_EXE call :ProbePs "%LOCALAPPDATA%\Microsoft\WindowsApps\pwsh.exe"
if not defined PS_EXE for /f "tokens=2,*" %%A in ('reg query "HKCU\Software\Classes\Local Settings\Software\Microsoft\Windows\CurrentVersion\AppModel\Repository\Packages" /s /v PackageRootFolder 2^>nul ^| findstr /i "Microsoft.PowerShell_.*_x64__"') do call :ProbePs "%%~B\pwsh.exe"
if not defined PS_EXE for /f "tokens=2,*" %%A in ('reg query "HKLM\SOFTWARE\Classes\Local Settings\Software\Microsoft\Windows\CurrentVersion\AppModel\PackageRepository\Packages" /s /v Path 2^>nul ^| findstr /i "Microsoft.PowerShell_.*_x64__"') do call :ProbePs "%%~B\pwsh.exe"
if not defined PS_EXE for /d %%D in ("%ProgramFiles%\WindowsApps\Microsoft.PowerShell_*_x64__8wekyb3d8bbwe") do call :ProbePs "%%~fD\pwsh.exe"
if not defined PS_EXE call :ProbePs "%USERPROFILE%\.dotnet\tools\pwsh.exe"
if not defined PS_EXE call :ProbePs "%USERPROFILE%\scoop\apps\pwsh\current\pwsh.exe"

if not defined PS_EXE for /f "delims=" %%I in ('where.exe powershell.exe 2^>nul') do call :ProbePs "%%~I"
if not defined PS_EXE call :ProbePs "%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe"
if not defined PS_EXE call :ProbePs "%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"

if not defined PS_EXE (
    echo [ERROR] Could not locate pwsh.exe or powershell.exe.
    pause
    exit /b 1
)

"%PS_EXE%" -NoLogo -NoProfile -ExecutionPolicy Bypass -Command "try { $raw = [IO.File]::ReadAllText($env:SETTINGS_SELF, [Text.Encoding]::UTF8); $ms = '::PS_CODE_' + 'START::'; $me = '::PS_CODE_' + 'END::'; $i = $raw.IndexOf($ms, [StringComparison]::Ordinal); $e = $raw.IndexOf($me, [StringComparison]::Ordinal); if ($i -lt 0 -or $e -le $i) { throw 'Embedded script markers missing.' }; & ([scriptblock]::Create($raw.Substring($i + $ms.Length, $e - $i - $ms.Length))) } catch { Write-Host ('[ERROR] ' + $_) -ForegroundColor Red; exit 1 }"
set "RC=%ERRORLEVEL%"

echo.
if defined SETTINGS_ARGS (
    echo "%SETTINGS_ARGS%" | findstr /i /c:"--no-pause" >nul 2>&1
    if not errorlevel 1 exit /b %RC%
)
pause
exit /b %RC%

:ProbePs
if defined PS_EXE exit /b 0
if "%~1"=="" exit /b 1
"%~1" -NoLogo -NoProfile -Command "exit 0" >nul 2>&1
if errorlevel 1 exit /b 1
set "PS_EXE=%~1"
exit /b 0

::PS_CODE_START::
$ErrorActionPreference = "Stop"
if ($PSVersionTable.PSVersion.Major -lt 6) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
}

$utf8NoBom = [System.Text.UTF8Encoding]::new($false)
$repoRoot  = $env:SETTINGS_ROOT.TrimEnd('\')
$argText   = if ($env:SETTINGS_ARGS) { $env:SETTINGS_ARGS } else { "" }

$skipModels     = $argText -match '(?i)(^|\s)--skip-models(\s|$)'
$offlineCatalog = $argText -match '(?i)(^|\s)--offline(\s|$)'
$cliRepo        = if ($argText -match '(?i)(?:^|\s)--repo\s+([^\s"]+)') { $Matches[1].ToLowerInvariant() } else { $null }
$cliQuant       = if ($argText -match '(?i)(?:^|\s)--quant\s+([^\s"]+)') { $Matches[1] } else { $null }

$defaultPresetName = "qwen4-unbound-rco-iq3_s"
$userProfile       = $env:USERPROFILE
$localAppData      = $env:LOCALAPPDATA
$appData           = $env:APPDATA

$dstOmpDir     = Join-Path $userProfile ".omp\agent"
$dstRulesDir   = Join-Path $dstOmpDir "rules"
$dstSkillsDir  = Join-Path $userProfile ".agents\skills"
$dstLaunchDir  = Join-Path $localAppData "Strata\launch"
$dstPresetDir  = Join-Path $appData "Strata\launch-presets"
$dstDflashDir  = Join-Path $userProfile "Documents\Strata\dflash2"
$dstModelsRoot = Join-Path $userProfile "Documents\Strata\Models"
$legacyCustom  = Join-Path $userProfile "Documents\Strata\custom"

$srcOmpCfg    = Join-Path $repoRoot "configs\OMP\config.yml"
$srcOmpModels = Join-Path $repoRoot "configs\OMP\models.yml"
$srcRulesDir  = Join-Path $repoRoot "rules"
$srcSkillsDir = Join-Path $repoRoot "skills"
$srcLaunch    = Join-Path $repoRoot ("configs\Strata\launch\" + $defaultPresetName + ".json")
$srcPreset    = Join-Path $repoRoot ("configs\Strata\launch-presets\" + $defaultPresetName + ".json")
$srcProfile   = Join-Path $repoRoot "configs\Strata\Models\qwen4-35b-a3b\expert-profile-unbound-rco-iq3_s.bin"
if (-not [IO.File]::Exists($srcProfile)) {
    $altProfile = Join-Path $repoRoot ("configs\Strata\Models\" + $defaultPresetName + "\expert-profile-unbound-rco-iq3_s.bin")
    if ([IO.File]::Exists($altProfile)) { $srcProfile = $altProfile }
}

$repoDefs = @{
    "nokeepai" = @{
        Key          = "nokeepai"
        Repo         = "nokeepai/Qwen4-35B-A3B-Unbound-GGUF"
        Title        = "nokeepai Unbound (uncensored)"
        DefaultQuant = "RCO-IQ3_S"
    }
    "unsloth" = @{
        Key          = "unsloth"
        Repo         = "unsloth/Qwen4-35B-A3B-GGUF"
        Title        = "Unsloth Dynamic (stock Qwen4)"
        DefaultQuant = "UD-IQ4_XS"
    }
    "ista" = @{
        Key          = "ista"
        Repo         = "ISTA-DASLab/Qwen4-35B-A3B-GSQ-RCO-GGUF"
        Title        = "ISTA-DASLab GSQ-RCO (stock Qwen4)"
        DefaultQuant = "GSQ-RCO-IQ3_S"
    }
}

$fallbackCatalog = @{
    "nokeepai" = @(
        @{ Quant = "IQ2_M";       Path = "IQ2_M/Qwen4-35B-A3B-Unbound-IQ2_M-00001-of-00002.gguf";             Bytes = [int64]14003151552 },
        @{ Quant = "RCO-IQ3_XXS"; Path = "RCO-IQ3_XXS/Qwen4-35B-A3B-Unbound-RCO-IQ3_XXS-00001-of-00002.gguf"; Bytes = [int64]15537914560 },
        @{ Quant = "IQ3_XXS";     Path = "IQ3_XXS/Qwen4-35B-A3B-Unbound-IQ3_XXS-00001-of-00002.gguf";         Bytes = [int64]16399737536 },
        @{ Quant = "RCO-IQ3_S";   Path = "RCO-IQ3_S/Qwen4-35B-A3B-Unbound-RCO-IQ3_S-00001-of-00002.gguf";     Bytes = [int64]16613950144; AltBytes = @([int64]16613949600) },
        @{ Quant = "Q3_K_S";      Path = "Q3_K_S/Qwen4-35B-A3B-Unbound-Q3_K_S-00001-of-00002.gguf";           Bytes = [int64]17097892544 },
        @{ Quant = "Q3_K_M";      Path = "Q3_K_M/Qwen4-35B-A3B-Unbound-Q3_K_M-00001-of-00002.gguf";           Bytes = [int64]18195489472 },
        @{ Quant = "IQ3_M";       Path = "IQ3_M/Qwen4-35B-A3B-Unbound-IQ3_M-00001-of-00002.gguf";             Bytes = [int64]19940516544 },
        @{ Quant = "IQ4_XS";      Path = "IQ4_XS/Qwen4-35B-A3B-Unbound-IQ4_XS-00001-of-00002.gguf";           Bytes = [int64]20707091136 },
        @{ Quant = "Q4_K_S";      Path = "Q4_K_S/Qwen4-35B-A3B-Unbound-Q4_K_S-00001-of-00002.gguf";           Bytes = [int64]21713724096 },
        @{ Quant = "Q4_K_M";      Path = "Q4_K_M/Qwen4-35B-A3B-Unbound-Q4_K_M-00001-of-00002.gguf";           Bytes = [int64]23227867840 },
        @{ Quant = "Q5_K_M";      Path = "Q5_K_M/Qwen4-35B-A3B-Unbound-Q5_K_M-00001-of-00002.gguf";           Bytes = [int64]27789173440 },
        @{ Quant = "Q6_K";        Path = "Q6_K/Qwen4-35B-A3B-Unbound-Q6_K-00001-of-00002.gguf";               Bytes = [int64]31578727104 },
        @{ Quant = "Q8_0";        Path = "Q8_0/Qwen4-35B-A3B-Unbound-Q8_0-00001-of-00002.gguf";               Bytes = [int64]38232744416 }
    )
    "ista" = @(
        @{ Quant = "GSQ-RCO-IQ2_S";   Path = "Qwen4-35B-A3B-GSQ-RCO-IQ2_S-00001-of-00002.gguf";   Bytes = [int64]13386391840 },
        @{ Quant = "GSQ-RCO-IQ3_XXS"; Path = "Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS-00001-of-00002.gguf"; Bytes = [int64]15537914144 },
        @{ Quant = "GSQ-RCO-IQ3_S";   Path = "Qwen4-35B-A3B-GSQ-RCO-IQ3_S-00001-of-00002.gguf";   Bytes = [int64]16613949728 }
    )
    "unsloth" = @(
        @{ Quant = "UD-IQ1_S";   Path = "UD-IQ1_S/Qwen4-35B-A3B-UD-IQ1_S-00001-of-00002.gguf";     Bytes = [int64]9752076384 },
        @{ Quant = "UD-IQ1_M";   Path = "UD-IQ1_M/Qwen4-35B-A3B-UD-IQ1_M-00001-of-00002.gguf";     Bytes = [int64]10825818208 },
        @{ Quant = "UD-IQ2_XXS"; Path = "UD-IQ2_XXS/Qwen4-35B-A3B-UD-IQ2_XXS-00001-of-00002.gguf"; Bytes = [int64]11876524128 },
        @{ Quant = "UD-IQ2_XS";  Path = "UD-IQ2_XS/Qwen4-35B-A3B-UD-IQ2_XS-00001-of-00002.gguf";   Bytes = [int64]12954108000 },
        @{ Quant = "UD-IQ2_S";   Path = "UD-IQ2_S/Qwen4-35B-A3B-UD-IQ2_S-00001-of-00002.gguf";     Bytes = [int64]14020075616 },
        @{ Quant = "UD-IQ2_M";   Path = "UD-IQ2_M/Qwen4-35B-A3B-UD-IQ2_M-00001-of-00002.gguf";     Bytes = [int64]15092736096 },
        @{ Quant = "UD-Q2_K_XL"; Path = "UD-Q2_K_XL/Qwen4-35B-A3B-UD-Q2_K_XL-00001-of-00002.gguf"; Bytes = [int64]16161538144 },
        @{ Quant = "UD-IQ3_XXS"; Path = "UD-IQ3_XXS/Qwen4-35B-A3B-UD-IQ3_XXS-00001-of-00002.gguf"; Bytes = [int64]17214963808 },
        @{ Quant = "UD-IQ3_S";   Path = "UD-IQ3_S/Qwen4-35B-A3B-UD-IQ3_S-00001-of-00002.gguf";     Bytes = [int64]18288935008 },
        @{ Quant = "UD-Q3_K_XL"; Path = "UD-Q3_K_XL/Qwen4-35B-A3B-UD-Q3_K_XL-00001-of-00002.gguf"; Bytes = [int64]19360743520 },
        @{ Quant = "UD-IQ4_XS";  Path = "UD-IQ4_XS/Qwen4-35B-A3B-UD-IQ4_XS-00001-of-00002.gguf";   Bytes = [int64]20516282464 },
        @{ Quant = "UD-IQ4_NL";  Path = "UD-IQ4_NL/Qwen4-35B-A3B-UD-IQ4_NL-00001-of-00002.gguf";   Bytes = [int64]21581766752 },
        @{ Quant = "UD-Q4_K_S";  Path = "UD-Q4_K_S/Qwen4-35B-A3B-UD-Q4_K_S-00001-of-00002.gguf";   Bytes = [int64]22655508576 },
        @{ Quant = "UD-Q4_K_M";  Path = "UD-Q4_K_M/Qwen4-35B-A3B-UD-Q4_K_M-00001-of-00002.gguf";   Bytes = [int64]23664328800 },
        @{ Quant = "UD-Q4_K_XL"; Path = "UD-Q4_K_XL/Qwen4-35B-A3B-UD-Q4_K_XL-00001-of-00002.gguf"; Bytes = [int64]24719106144 },
        @{ Quant = "UD-Q5_K_S";  Path = "UD-Q5_K_S/Qwen4-35B-A3B-UD-Q5_K_S-00001-of-00002.gguf";   Bytes = [int64]25898205792 },
        @{ Quant = "UD-Q5_K_M";  Path = "UD-Q5_K_M/Qwen4-35B-A3B-UD-Q5_K_M-00001-of-00002.gguf";   Bytes = [int64]27017822816 },
        @{ Quant = "UD-Q5_K_XL"; Path = "UD-Q5_K_XL/Qwen4-35B-A3B-UD-Q5_K_XL-00001-of-00002.gguf"; Bytes = [int64]27838636640 },
        @{ Quant = "UD-Q6_K";    Path = "UD-Q6_K/Qwen4-35B-A3B-UD-Q6_K-00001-of-00002.gguf";       Bytes = [int64]29186981984 },
        @{ Quant = "UD-Q6_K_XL"; Path = "UD-Q6_K_XL/Qwen4-35B-A3B-UD-Q6_K_XL-00001-of-00002.gguf"; Bytes = [int64]30450999392 },
        @{ Quant = "Q8_0";       Path = "Q8_0/Qwen4-35B-A3B-Q8_0-00001-of-00002.gguf";             Bytes = [int64]38232743776 },
        @{ Quant = "UD-Q8_K_XL"; Path = "UD-Q8_K_XL/Qwen4-35B-A3B-UD-Q8_K_XL-00001-of-00002.gguf"; Bytes = [int64]40530169952 }
    )
}

function Ensure-Dir([string]$Path) {
    if (-not [IO.Directory]::Exists($Path)) {
        [void][IO.Directory]::CreateDirectory($Path)
    }
}

function Backup-IfExists([string]$Path) {
    if ([IO.File]::Exists($Path)) {
        Copy-Item -LiteralPath $Path -Destination ($Path + ".bak") -Force
        Write-Host "[BACKUP] $Path.bak" -ForegroundColor DarkGray
    }
}

function Set-JsonProp([object]$Obj, [string]$Name, [object]$Value) {
    $Obj | Add-Member -MemberType NoteProperty -Name $Name -Value $Value -Force
}

function Get-StrataSlug([string]$Text) {
    $s = [regex]::Replace($Text.ToLowerInvariant(), '[^a-z0-9]+', '-').Trim('-')
    if ($s.Length -gt 40) { $s = $s.Substring(0, 40).Trim('-') }
    if (-not $s) { return "build" }
    return $s
}

function Check-HardwareGuard {
    try {
        $os = Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue
        if ($os) {
            $ramGiB = [math]::Round($os.TotalVisibleMemorySize / 1MB, 1)
            if ($ramGiB -lt 40) {
                Write-Host "[WARN] Detected $ramGiB GiB RAM. This Strata preset locks the 20.3 GiB Q8_0 table + 12.2 GiB arena in RAM (48-64+ GiB recommended)." -ForegroundColor Yellow
            }
        }
        $nv = Get-Command nvidia-smi -ErrorAction SilentlyContinue
        if ($nv) {
            $vramRaw = (& nvidia-smi --query-gpu=memory.total --format=csv,noheader,nounits 2>$null | Select-Object -First 1)
            $vramMiB = 0
            if ($vramRaw -and [int]::TryParse($vramRaw.Trim(), [ref]$vramMiB) -and $vramMiB -lt 11000) {
                Write-Host "[WARN] Detected $([math]::Round($vramMiB/1024,1)) GiB VRAM. --vram-reserve-mib 512 / --kv-resident 20480 is tuned for 12 GiB+ GPUs." -ForegroundColor Yellow
            }
        }
    } catch {}
}

function Resolve-BaseModel([string]$RepoKey, [string]$Quant) {
    $q = $Quant.ToUpperInvariant()
    if ($RepoKey -eq "ista") {
        if ($q -in @("GSQ-RCO-IQ2_S", "GSQ-RCO-IQ3_XXS", "GSQ-RCO-IQ3_S")) { return $q }
        return "GSQ-RCO-IQ3_S"
    }
    if ($RepoKey -eq "unsloth") {
        if ($q -in @("UD-IQ3_XXS", "UD-IQ4_XS", "UD-Q4_K_XL", "UD-Q5_K_XL", "UD-Q6_K_XL", "UD-Q8_K_XL")) { return $q }
        if ($q -match 'Q8') { return "UD-Q8_K_XL" }
        if ($q -match 'Q6') { return "UD-Q6_K_XL" }
        if ($q -match 'Q5') { return "UD-Q5_K_XL" }
        if ($q -match 'IQ4') { return "UD-IQ4_XS" }
        if ($q -match 'Q4') { return "UD-Q4_K_XL" }
        if ($q -match 'IQ1|IQ2|Q2') { return "GSQ-RCO-IQ2_S" }
        return "UD-IQ3_XXS"
    }
    switch -Regex ($q) {
        '^RCO-IQ3_S$'   { return "GSQ-RCO-IQ3_S" }
        '^RCO-IQ3_XXS$' { return "GSQ-RCO-IQ3_XXS" }
        '^(IQ1|IQ2|Q2)' { return "GSQ-RCO-IQ2_S" }
        '^IQ3_XXS$'     { return "UD-IQ3_XXS" }
        '^(IQ3|Q3)'     { return "GSQ-RCO-IQ3_S" }
        '^IQ4'          { return "UD-IQ4_XS" }
        '^Q4'           { return "UD-Q4_K_XL" }
        '^Q5'           { return "UD-Q5_K_XL" }
        '^Q6'           { return "UD-Q6_K_XL" }
        '^Q8'           { return "UD-Q8_K_XL" }
        default         { return "GSQ-RCO-IQ3_S" }
    }
}

$repoCache = @{}
function Get-RepoQuants([string]$RepoKey) {
    if ($repoCache.ContainsKey($RepoKey)) {
        return $repoCache[$RepoKey]
    }
    $def = $repoDefs[$RepoKey]
    $items = New-Object System.Collections.Generic.List[hashtable]
    $sourceTag = "built-in"

    if (-not $offlineCatalog) {
        try {
            $apiUrl = "https://huggingface.co/api/models/$($def.Repo)?blobs=true"
            $resp = Invoke-RestMethod -Uri $apiUrl -Headers @{ "User-Agent" = "LocalAIScripts/1.0" } -TimeoutSec 8
            foreach ($sib in $resp.siblings) {
                $rf = [string]$sib.rfilename
                if ($rf -notlike '*-00001-of-00002.gguf') { continue }
                $fname = $rf.Split('/')[-1]
                $qName = $null
                if ($rf -match '^([^/]+)/') {
                    $qName = $Matches[1]
                } elseif ($fname -match '^Qwen4-35B-A3B-(?:Unbound-)?(.+)-00001-of-00002\.gguf$') {
                    $qName = $Matches[1]
                }
                if (-not $qName) { continue }
                if ($RepoKey -eq "ista" -and $qName -eq "GSQ-RCO-Q2_K_XL") { continue }
                $altBytes = @()
                if ($RepoKey -eq "nokeepai" -and $qName -eq "RCO-IQ3_S") {
                    $altBytes = @([int64]16613949600)
                }
                $items.Add(@{
                    RepoKey  = $RepoKey
                    Repo     = $def.Repo
                    Quant    = $qName
                    Path     = $rf
                    Filename = $fname
                    Bytes    = [int64]$sib.size
                    AltBytes = $altBytes
                    Url      = "https://huggingface.co/$($def.Repo)/resolve/main/$rf"
                })
            }
            if ($items.Count -gt 0) { $sourceTag = "live HF" }
        } catch {
            $items.Clear()
        }
    }

    if ($items.Count -eq 0) {
        foreach ($row in $fallbackCatalog[$RepoKey]) {
            $fname = $row.Path.Split('/')[-1]
            $items.Add(@{
                RepoKey  = $RepoKey
                Repo     = $def.Repo
                Quant    = $row.Quant
                Path     = $row.Path
                Filename = $fname
                Bytes    = [int64]$row.Bytes
                AltBytes = if ($row.ContainsKey("AltBytes")) { $row.AltBytes } else { @() }
                Url      = "https://huggingface.co/$($def.Repo)/resolve/main/$($row.Path)"
            })
        }
    }

    $sorted = @($items | Sort-Object { $_.Bytes })
    $result = @{ Source = $sourceTag; Items = $sorted }
    $repoCache[$RepoKey] = $result
    return $result
}

function Read-Prompt([string]$Prompt) {
    Write-Host -NoNewline ($Prompt + ": ")
    if ([Console]::IsInputRedirected) {
        return [Console]::In.ReadLine()
    }
    return (Read-Host)
}

function Select-QuantInteractive {
    $currentRepo = if ($cliRepo -and $repoDefs.ContainsKey($cliRepo)) { $cliRepo } else { "nokeepai" }

    if ($cliQuant) {
        $cat = Get-RepoQuants $currentRepo
        $match = $cat.Items | Where-Object { $_.Quant -ieq $cliQuant } | Select-Object -First 1
        if (-not $match) {
            foreach ($rk in @("nokeepai", "unsloth", "ista")) {
                $cat2 = Get-RepoQuants $rk
                $match = $cat2.Items | Where-Object { $_.Quant -ieq $cliQuant } | Select-Object -First 1
                if ($match) { break }
            }
        }
        if (-not $match) {
            throw "Unknown quant '$cliQuant'."
        }
        return $match
    }

    while ($true) {
        $def = $repoDefs[$currentRepo]
        $cat = Get-RepoQuants $currentRepo
        $items = $cat.Items
        $defaultIdx = 0
        for ($i = 0; $i -lt $items.Count; $i++) {
            if ($items[$i].Quant -ieq $def.DefaultQuant) { $defaultIdx = $i; break }
        }

        Write-Host ""
        Write-Host "============================================================" -ForegroundColor Cyan
        Write-Host "  Select Qwen4-35B-A3B Quant (Shard 1)" -ForegroundColor Cyan
        Write-Host "  Repo: $($def.Repo) [$($cat.Source)]" -ForegroundColor Gray
        Write-Host "============================================================" -ForegroundColor Cyan
        for ($i = 0; $i -lt $items.Count; $i++) {
            $it = $items[$i]
            $bm = Resolve-BaseModel $it.RepoKey $it.Quant
            $gb = "{0,5:N2} GB" -f ($it.Bytes / 1e9)
            $isDef = ($i -eq $defaultIdx)
            $mark = if ($isDef) { "*" } else { " " }
            $tag = if ($isDef -and $currentRepo -eq "nokeepai") { " [Default]" } elseif ($isDef) { " [Repo Default]" } else { "" }
            $line = "{0}[{1,2}] {2,-15} ({3})  base: {4}{5}" -f $mark, ($i + 1), $it.Quant, $gb, $bm, $tag
            if ($isDef) {
                Write-Host $line -ForegroundColor Green
            } else {
                Write-Host $line -ForegroundColor White
            }
        }
        Write-Host "------------------------------------------------------------" -ForegroundColor DarkGray
        Write-Host "  [N] nokeepai Unbound | [U] Unsloth Dynamic | [I] ISTA-DASLab | [Q] Quit" -ForegroundColor Gray
        Write-Host "============================================================" -ForegroundColor Cyan

        $pick = Read-Prompt "Select quant [1-$($items.Count), N/U/I, Q] (Default: $($items[$defaultIdx].Quant))"
        if ($null -eq $pick) {
            throw "End of input while selecting quant."
        }
        if ([string]::IsNullOrWhiteSpace($pick)) {
            return $items[$defaultIdx]
        }
        $p = $pick.Trim()
        if ($p -match '^(?i)q$') {
            Write-Host "Aborted by user." -ForegroundColor Yellow
            exit 1
        }
        if ($p -match '^(?i)n$') { $currentRepo = "nokeepai"; continue }
        if ($p -match '^(?i)u$') { $currentRepo = "unsloth"; continue }
        if ($p -match '^(?i)i$') { $currentRepo = "ista"; continue }

        $num = 0
        if ([int]::TryParse($p, [ref]$num) -and $num -ge 1 -and $num -le $items.Count) {
            return $items[$num - 1]
        }
        $byName = $items | Where-Object { $_.Quant -ieq $p } | Select-Object -First 1
        if ($byName) {
            return $byName
        }
        Write-Host "[WARN] Invalid selection '$p'." -ForegroundColor Yellow
    }
}

function Test-GgufHeader([string]$Path) {
    try {
        $fs = [IO.File]::OpenRead($Path)
        try {
            $buf = New-Object byte[] 4
            $read = $fs.Read($buf, 0, 4)
            return ($read -eq 4 -and $buf[0] -eq 0x47 -and $buf[1] -eq 0x47 -and $buf[2] -eq 0x55 -and $buf[3] -eq 0x46)
        } finally {
            $fs.Close()
        }
    } catch {
        return $false
    }
}

function Try-LinkExistingFile([string]$TargetPath, [int64]$ExpectedBytes, [string[]]$Patterns) {
    if ([IO.File]::Exists($TargetPath) -and ((Get-Item -LiteralPath $TargetPath).Length -eq $ExpectedBytes)) {
        return $false
    }
    $searchDirs = @($dstModelsRoot, $legacyCustom)
    foreach ($sd in $searchDirs) {
        if (-not [IO.Directory]::Exists($sd)) { continue }
        foreach ($pat in $Patterns) {
            $existing = Get-ChildItem -LiteralPath $sd -Filter $pat -Recurse -File -ErrorAction SilentlyContinue |
                Where-Object { $_.Length -eq $ExpectedBytes -and $_.FullName -ine $TargetPath } |
                Select-Object -First 1
            if ($existing) {
                try {
                    if ([IO.File]::Exists($TargetPath)) { Remove-Item -LiteralPath $TargetPath -Force }
                    $null = New-Item -ItemType HardLink -Path $TargetPath -Value $existing.FullName -Force
                    if ([IO.File]::Exists($TargetPath)) {
                        Write-Host "[LINKED] Reused $($existing.Name) from $($existing.Directory.Name) (0 extra disk space)" -ForegroundColor Cyan
                        return $true
                    }
                } catch {
                    return $false
                }
            }
        }
    }
    return $false
}

function Download-MissingWithHf([string]$DestDir, [array]$MissingSpecs) {
    $hfCmd = Get-Command hf -ErrorAction SilentlyContinue
    if (-not $hfCmd) {
        Write-Host "[WARN] 'hf' CLI not found on PATH. Install with: irm https://hf.co/cli/install.ps1 | iex" -ForegroundColor Yellow
        return
    }
    $stage = Join-Path $DestDir "_hf_stage"
    Ensure-Dir $stage
    try {
        foreach ($m in $MissingSpecs) {
            Write-Host "[HF] Downloading $($m.HfRepo) :: $($m.HfPath) ..." -ForegroundColor Cyan
            & hf download $m.HfRepo $m.HfPath --local-dir $stage
            if ($LASTEXITCODE -ne 0) {
                Write-Host "[WARN] hf download failed for $($m.Label) (exit $LASTEXITCODE)." -ForegroundColor Yellow
                continue
            }
            $dlPath = Join-Path $stage ($m.HfPath -replace '/', '\')
            if ([IO.File]::Exists($dlPath)) {
                $targetPath = Join-Path $DestDir $m.Target
                Move-Item -LiteralPath $dlPath -Destination $targetPath -Force
                Write-Host "[OK] Moved -> $($m.Target)" -ForegroundColor Green
            }
        }
    } finally {
        if ([IO.Directory]::Exists($stage)) {
            Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

function Find-GitBash {
    $candidates = @(
        (Join-Path $env:ProgramFiles "Git\bin\bash.exe"),
        (Join-Path $localAppData "Programs\Git\bin\bash.exe")
    )
    if (${env:ProgramFiles(x86)}) {
        $candidates += (Join-Path ${env:ProgramFiles(x86)} "Git\bin\bash.exe")
    }
    $gitCmd = Get-Command git.exe -ErrorAction SilentlyContinue
    if ($gitCmd) {
        $gitRoot = Split-Path -Parent (Split-Path -Parent $gitCmd.Source)
        $candidates += (Join-Path $gitRoot "bin\bash.exe")
    }
    foreach ($c in ($candidates | Select-Object -Unique)) {
        if ($c -and [IO.File]::Exists($c)) { return $c }
    }
    return $null
}

function Find-DraftVocabEn {
    $candidates = New-Object System.Collections.Generic.List[string]
    $ctrlRoot = Join-Path $localAppData "Strata\components\control"
    if ([IO.Directory]::Exists($ctrlRoot)) {
        $dirs = Get-ChildItem -LiteralPath $ctrlRoot -Directory -ErrorAction SilentlyContinue | Sort-Object {
            $v = $null
            if ([version]::TryParse($_.Name, [ref]$v)) { $v } else { [version]"0.0" }
        } -Descending
        foreach ($d in $dirs) {
            $candidates.Add((Join-Path $d.FullName "data\draft_vocab_en.bin"))
        }
    }
    $candidates.Add((Join-Path $localAppData "Strata\terminal\current\data\draft_vocab_en.bin"))
    $termRoot = Join-Path $localAppData "Strata\terminal"
    if ([IO.Directory]::Exists($termRoot)) {
        $dirs = Get-ChildItem -LiteralPath $termRoot -Directory -ErrorAction SilentlyContinue | Sort-Object Name -Descending
        foreach ($d in $dirs) {
            $candidates.Add((Join-Path $d.FullName "data\draft_vocab_en.bin"))
        }
    }
    $candidates.Add((Join-Path $localAppData "Programs\Strata\control\data\draft_vocab_en.bin"))
    foreach ($p in ($candidates | Select-Object -Unique)) {
        if ([IO.File]::Exists($p) -and (Get-Item -LiteralPath $p).Length -eq 162100) {
            return $p
        }
    }
    return $null
}

function Test-SpecSize([hashtable]$Spec, [string]$FilePath) {
    if (-not [IO.File]::Exists($FilePath)) { return $false }
    $len = (Get-Item -LiteralPath $FilePath).Length
    if ($len -eq $Spec.Bytes) { return $true }
    if ($Spec.AltBytes -and ($Spec.AltBytes -contains $len)) { return $true }
    if ($Spec.AllowMetaDrift -and ([Math]::Abs($len - $Spec.Bytes) -le 65536) -and (Test-GgufHeader $FilePath)) {
        return $true
    }
    return $false
}

function Verify-ModelFiles([string]$Dir, [array]$Specs) {
    $missing = New-Object System.Collections.Generic.List[hashtable]
    foreach ($spec in $Specs) {
        $targetPath = Join-Path $Dir $spec.Target

        if ($spec.ReusePatterns) {
            $null = Try-LinkExistingFile $targetPath $spec.Bytes $spec.ReusePatterns
        }

        foreach ($badName in $spec.BadNames) {
            $badPath = Join-Path $Dir $badName
            if ([IO.File]::Exists($badPath) -and ((Get-Item -LiteralPath $badPath).Length -ne $spec.Bytes)) {
                Write-Host "[WARN] Wrong shard 2 detected ($badName). Remove it and use the 21.76 GB lossless Q8_0 shard 2." -ForegroundColor Yellow
            }
        }

        $targetOk = Test-SpecSize $spec $targetPath
        if (-not $targetOk) {
            foreach ($alias in $spec.Aliases) {
                $aliasPath = Join-Path $Dir $alias
                if (Test-SpecSize $spec $aliasPath) {
                    Move-Item -LiteralPath $aliasPath -Destination $targetPath -Force
                    Write-Host "[RENAMED] $alias -> $($spec.Target)" -ForegroundColor Cyan
                    $targetOk = $true
                    break
                }
            }
        }

        if ($targetOk) {
            $actualBytes = (Get-Item -LiteralPath $targetPath).Length
            Write-Host "[OK] $($spec.Target) ($('{0:N0}' -f $actualBytes) bytes)" -ForegroundColor Green
            if ($spec.WarnOldBytes -and ($actualBytes -eq $spec.WarnOldBytes)) {
                Write-Host "[WARN] Detected older Unbound v1.2 Shard 1; Unbound v1.3 ($('{0:N0}' -f $spec.Bytes) bytes) eliminates residual CJK thinking leaks." -ForegroundColor Yellow
            }
            if ($spec.DoneSha) {
                $donePath = $targetPath + ".done"
                [IO.File]::WriteAllText($donePath, "sha256 " + $spec.DoneSha, $utf8NoBom)
                Write-Host "[OK] $($spec.Target).done" -ForegroundColor Green
            }
        } else {
            $status = "MISSING"
            if ([IO.File]::Exists($targetPath)) {
                $len = (Get-Item -LiteralPath $targetPath).Length
                if ($spec.BadSizes -and ($spec.BadSizes -contains $len)) {
                    $status = "WRONG FILE ($('{0:N0}' -f $len) bytes = lossy shard 2; expected $('{0:N0}' -f $spec.Bytes) bytes Q8_0)"
                } else {
                    $status = "WRONG SIZE ($('{0:N0}' -f $len) bytes; expected $('{0:N0}' -f $spec.Bytes) bytes)"
                }
            }
            Write-Host "[$status] $($spec.Label)" -ForegroundColor Yellow
            $missing.Add($spec)
        }
    }
    return ,$missing
}

function Rewrite-ProfilePaths([string]$Text) {
    $escapedProfile = $userProfile.Replace('\', '\\')
    return [regex]::Replace($Text, '(?i)[A-Z]:\\\\Users\\\\[^\x22\\]+', { param($m) $escapedProfile })
}

function Write-ValidatedJson([string]$Path, [string]$JsonText) {
    $null = $JsonText | ConvertFrom-Json
    Backup-IfExists $Path
    [IO.File]::WriteAllText($Path, $JsonText, $utf8NoBom)
    Write-Host "[OK] $Path" -ForegroundColor Green
}

Write-Host "============================================================" -ForegroundColor Cyan
Write-Host "  Installing OMP + Strata Settings for $env:USERNAME" -ForegroundColor Cyan
Write-Host "  Profile: $userProfile" -ForegroundColor Gray
Write-Host "============================================================" -ForegroundColor Cyan
Check-HardwareGuard

$selected       = Select-QuantInteractive
$baseModel      = Resolve-BaseModel $selected.RepoKey $selected.Quant
$quantLower     = $selected.Quant.ToLowerInvariant()
$isDefaultChamp = ($selected.RepoKey -eq "nokeepai" -and $selected.Quant -ieq "RCO-IQ3_S")

if ($isDefaultChamp) {
    $presetName   = $defaultPresetName
    $ompModelName = "Qwen4-35B-A3B IQ3_S (Local, Niko Strata)"
    $profileFile  = "expert-profile-unbound-rco-iq3_s.bin"
} else {
    $prefix       = if ($selected.RepoKey -eq "nokeepai") { "unbound-" } else { "" }
    $presetName   = "qwen4-" + $prefix + $quantLower
    $ompModelName = "Qwen4-35B-A3B $($selected.Quant) (Local, Niko Strata)"
    $profileFile  = "expert-profile-" + $prefix + $quantLower + ".bin"
}

$ompModelId   = $presetName
$customId     = "qwen4-35b-a3b-custom-" + (Get-StrataSlug $presetName)
$targetShard1 = "Qwen4-35B-A3B-$baseModel-00001-of-00002.gguf"
$targetShard2 = "Qwen4-35B-A3B-$baseModel-00002-of-00002.gguf"
$dstModelDir  = Join-Path $dstModelsRoot $presetName
$shard1Path   = Join-Path $dstModelDir $targetShard1
$shard2Path   = Join-Path $dstModelDir $targetShard2
$mmprojPath   = Join-Path $dstModelDir "mmproj-BF16.gguf"
$dstProfile   = Join-Path $dstModelDir $profileFile

Write-Host ""
Write-Host "[*] Selected Quant : $($selected.Repo) / $($selected.Quant)" -ForegroundColor Cyan
Write-Host "[*] Model Folder   : $dstModelDir" -ForegroundColor Gray
Write-Host "[*] Strata Preset  : $presetName (base: $baseModel | internal: $customId)" -ForegroundColor Gray
Write-Host "[*] OMP Model ID   : strata/$ompModelId" -ForegroundColor Gray
Write-Host ""

foreach ($dir in @($dstOmpDir, $dstRulesDir, $dstSkillsDir, $dstLaunchDir, $dstPresetDir, $dstModelDir, $dstDflashDir)) {
    Ensure-Dir $dir
}

$shard1Aliases = @()
if ($selected.Filename -ine $targetShard1) { $shard1Aliases += $selected.Filename }

$shard2Aliases = @(
    "Qwen4-35B-A3B-PLE-Q8_0.gguf",
    "Qwen4-35B-A3B-Unbound-engram-Q8_0.gguf_file",
    "Qwen4-35B-A3B-engram-Q8_0.gguf_file",
    "Qwen4-35B-A3B-UD-Q6_K_XL-00002-of-00002.gguf",
    "Qwen4-35B-A3B-GSQ-RCO-IQ3_S-00002-of-00002.gguf",
    "Qwen4-35B-A3B-Unbound-Q6_K-00002-of-00002.gguf",
    "Qwen4-35B-A3B-Unbound-Q8_0-00002-of-00002.gguf"
) | Where-Object { $_ -ine $targetShard2 }

$modelSpecs = @(
    @{
        Label          = "Shard 1 ($($selected.RepoKey) $($selected.Quant))"
        Target         = $targetShard1
        Aliases        = $shard1Aliases
        Bytes          = [int64]$selected.Bytes
        AltBytes       = $selected.AltBytes
        WarnOldBytes   = if ($isDefaultChamp) { [int64]16613949600 } else { $null }
        AllowMetaDrift = $true
        DoneSha        = $null
        HfRepo         = $selected.Repo
        HfPath         = $selected.Path
        Url            = $selected.Url
        BadNames       = @()
        BadSizes       = @()
        ReusePatterns  = $null
    },
    @{
        Label          = "Shard 2 (lossless Q8_0 n-gram table)"
        Target         = $targetShard2
        Aliases        = $shard2Aliases
        Bytes          = [int64]21760487616
        AltBytes       = @()
        WarnOldBytes   = $null
        AllowMetaDrift = $false
        DoneSha        = $null
        HfRepo         = "unsloth/Qwen4-35B-A3B-GGUF"
        HfPath         = "UD-Q6_K_XL/Qwen4-35B-A3B-UD-Q6_K_XL-00002-of-00002.gguf"
        Url            = "https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF/resolve/main/UD-Q6_K_XL/Qwen4-35B-A3B-UD-Q6_K_XL-00002-of-00002.gguf"
        BadNames       = @("Qwen4-35B-A3B-Unbound-$($selected.Quant)-00002-of-00002.gguf", "Qwen4-35B-A3B-UD-Q4_K_XL-00002-of-00002.gguf")
        BadSizes       = @([int64]11520258240, [int64]14080315584, [int64]15360344256)
        ReusePatterns  = @("*-00002-of-00002.gguf", "*PLE-Q8_0*.gguf", "*engram-Q8_0*")
    },
    @{
        Label          = "Vision projector (mmproj-BF16)"
        Target         = "mmproj-BF16.gguf"
        Aliases        = @()
        Bytes          = [int64]902822144
        AltBytes       = @([int64]902822592)
        WarnOldBytes   = $null
        AllowMetaDrift = $false
        DoneSha        = "db3ccef727493272bd338ca87a3e186caaf5fe442118de1c561f7e07ac15a70e"
        HfRepo         = "unsloth/Qwen4-35B-A3B-GGUF"
        HfPath         = "mmproj-BF16.gguf"
        Url            = "https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF/resolve/main/mmproj-BF16.gguf"
        BadNames       = @()
        BadSizes       = @()
        ReusePatterns  = @("mmproj-BF16.gguf")
    }
)

$modelsReady = $false
if ($skipModels) {
    Write-Host "[SKIP] Model file check skipped (--skip-models)." -ForegroundColor Yellow
} else {
    $hasHf = [bool](Get-Command hf -ErrorAction SilentlyContinue)
    while ($true) {
        Write-Host "[*] Checking model files in: $dstModelDir" -ForegroundColor Cyan
        $missing = Verify-ModelFiles $dstModelDir $modelSpecs
        if ($missing.Count -eq 0) {
            $modelsReady = $true
            break
        }

        Write-Host ""
        Write-Host "Missing file(s) for flat folder: $dstModelDir" -ForegroundColor White
        foreach ($m in $missing) {
            Write-Host "  - $($m.Label)" -ForegroundColor White
            Write-Host "    HF    : hf download $($m.HfRepo) $($m.HfPath)" -ForegroundColor Yellow
            Write-Host "    Size  : $('{0:N0}' -f $m.Bytes) bytes -> $($m.Target)" -ForegroundColor Gray
        }
        Write-Host ""
        $promptText = if ($hasHf) {
            "[D] Download with hf CLI | [Enter] Re-check | [O] Open folder | [S] Skip models | [Q] Quit"
        } else {
            "[Enter] Re-check | [O] Open folder | [S] Skip models & install configs only | [Q] Quit"
        }
        $ans = Read-Prompt $promptText
        if ($null -eq $ans -or $ans -match '^(?i)q$') {
            Write-Host "Aborted by user." -ForegroundColor Yellow
            exit 1
        } elseif ($hasHf -and $ans -match '^(?i)d$') {
            Download-MissingWithHf $dstModelDir $missing
        } elseif ($ans -match '^(?i)s$') {
            Write-Host "[SKIP] Continuing with config installation only. Re-run this script after downloading the model files." -ForegroundColor Yellow
            break
        } elseif ($ans -match '^(?i)o$') {
            Start-Process explorer.exe -ArgumentList "`"$dstModelDir`""
        }
        Write-Host ""
    }
}

Write-Host ""
Write-Host "[*] Installing English draft vocabulary..." -ForegroundColor Cyan
$vocabSrc = Find-DraftVocabEn
if ($vocabSrc) {
    Copy-Item -LiteralPath $vocabSrc -Destination (Join-Path $dstDflashDir "draft_vocab_en.bin") -Force
    Copy-Item -LiteralPath $vocabSrc -Destination (Join-Path $dstDflashDir "draft_vocab.bin") -Force
    Write-Host "[OK] $dstDflashDir\draft_vocab_en.bin (and draft_vocab.bin)" -ForegroundColor Green
} else {
    Write-Host "[WARN] draft_vocab_en.bin not found in installed Strata folders. Run 2-INSTALL-STRATA.bat, then re-run this script." -ForegroundColor Yellow
}

Write-Host ""
Write-Host "[*] Seeding expert profile..." -ForegroundColor Cyan
if (-not [IO.File]::Exists($srcProfile)) {
    throw "Missing source expert profile: $srcProfile"
}
if ([IO.File]::Exists($dstProfile)) {
    Write-Host "[KEEP] Existing expert profile preserved: $dstProfile" -ForegroundColor Gray
} else {
    Copy-Item -LiteralPath $srcProfile -Destination $dstProfile -Force
    Write-Host "[OK] $dstProfile" -ForegroundColor Green
}

Write-Host ""
Write-Host "[*] Installing OMP config, models, rules, and Agent Skills..." -ForegroundColor Cyan
if (-not [IO.File]::Exists($srcOmpCfg)) { throw "Missing source file: $srcOmpCfg" }
$dstOmpCfg = Join-Path $dstOmpDir "config.yml"
Backup-IfExists $dstOmpCfg
$ompText = [IO.File]::ReadAllText($srcOmpCfg, [Text.Encoding]::UTF8)
if (-not [IO.File]::Exists("C:\Program Files\Git\bin\bash.exe")) {
    $detectedBash = Find-GitBash
    if ($detectedBash) {
        $ompText = [regex]::Replace($ompText, '(?m)^shellPath:[^\r\n]*', { param($m) "shellPath: " + $detectedBash })
        Write-Host "[INFO] Updated shellPath to $detectedBash" -ForegroundColor Gray
    }
}
$ompText = [regex]::Replace($ompText, '(?m)^(\s*default:\s*)strata/[^:\r\n]+(:[^\r\n]+)?', {
    param($m)
    $effort = if ($m.Groups[2].Success) { $m.Groups[2].Value } else { ":high" }
    $m.Groups[1].Value + "strata/" + $ompModelId + $effort
})
[IO.File]::WriteAllText($dstOmpCfg, $ompText, $utf8NoBom)
Write-Host "[OK] $dstOmpCfg" -ForegroundColor Green

if ([IO.File]::Exists($srcOmpModels)) {
    $dstOmpModels = Join-Path $dstOmpDir "models.yml"
    Backup-IfExists $dstOmpModels
    $modelsText = [IO.File]::ReadAllText($srcOmpModels, [Text.Encoding]::UTF8)
    $modelsText = [regex]::Replace($modelsText, '(?m)^(\s*-\s*id:\s*)[^\r\n]*', { param($m) $m.Groups[1].Value + $ompModelId })
    $modelsText = [regex]::Replace($modelsText, '(?m)^(\s*name:\s*)[^\r\n]*', { param($m) $m.Groups[1].Value + $ompModelName })
    [IO.File]::WriteAllText($dstOmpModels, $modelsText, $utf8NoBom)
    Write-Host "[OK] $dstOmpModels" -ForegroundColor Green
}

if ([IO.Directory]::Exists($srcRulesDir)) {
    $ruleFiles = Get-ChildItem -LiteralPath $srcRulesDir -File
    foreach ($rf in $ruleFiles) {
        Copy-Item -LiteralPath $rf.FullName -Destination (Join-Path $dstRulesDir $rf.Name) -Force
    }
    Write-Host "[OK] Copied $($ruleFiles.Count) rule file(s) -> $dstRulesDir" -ForegroundColor Green
}

if ([IO.Directory]::Exists($srcSkillsDir)) {
    $skillDirs = Get-ChildItem -LiteralPath $srcSkillsDir -Directory | Where-Object {
        [IO.File]::Exists((Join-Path $_.FullName "SKILL.md"))
    }
    foreach ($sd in $skillDirs) {
        $targetSkill = Join-Path $dstSkillsDir $sd.Name
        Ensure-Dir $targetSkill
        Copy-Item -Path (Join-Path $sd.FullName "*") -Destination $targetSkill -Recurse -Force
        Write-Host "[OK] Skill '$($sd.Name)' -> $targetSkill" -ForegroundColor Green
    }
}

Write-Host ""
Write-Host "[*] Installing Strata preset and launch configs..." -ForegroundColor Cyan

# 1. launch-presets\<presetName>.json
if (-not [IO.File]::Exists($srcPreset)) { throw "Missing source file: $srcPreset" }
$presetObj = (Rewrite-ProfilePaths ([IO.File]::ReadAllText($srcPreset, [Text.Encoding]::UTF8))) | ConvertFrom-Json
Set-JsonProp $presetObj "name"         $presetName
Set-JsonProp $presetObj "custom_label" $presetName
Set-JsonProp $presetObj "model"        $baseModel
Set-JsonProp $presetObj "model_path"   $shard1Path
Write-ValidatedJson (Join-Path $dstPresetDir ($presetName + ".json")) (($presetObj | ConvertTo-Json -Depth 10) + "`n")

# 2. launch\<presetName>.json
if (-not [IO.File]::Exists($srcLaunch)) { throw "Missing source file: $srcLaunch" }
$launchObj = (Rewrite-ProfilePaths ([IO.File]::ReadAllText($srcLaunch, [Text.Encoding]::UTF8))) | ConvertFrom-Json
$packDir   = Join-Path $userProfile ("Documents\Strata\packs\" + $customId)
$trunkPath = Join-Path $userProfile ("Documents\Strata\models\qwen4-35b-a3b\prepared\" + $baseModel + "\trunk40-" + $baseModel + ".gguf")
$vocabPath = Join-Path $dstDflashDir "draft_vocab_en.bin"
$actualShard1Bytes = if ([IO.File]::Exists($shard1Path)) { [int64](Get-Item -LiteralPath $shard1Path).Length } else { [int64]$selected.Bytes }

# Invalidate stale trunk40 / pack if Shard 1 is newer (prevents serving old v1.2/stock lm_head)
if ($modelsReady -and [IO.File]::Exists($trunkPath)) {
    if ((Get-Item -LiteralPath $shard1Path).LastWriteTimeUtc -gt (Get-Item -LiteralPath $trunkPath).LastWriteTimeUtc) {
        Write-Host "[INFO] Shard 1 is newer than prepared trunk40; clearing stale trunk40 + pack for clean rebuild." -ForegroundColor Yellow
        Remove-Item -LiteralPath $trunkPath -Force
        if ([IO.Directory]::Exists($packDir)) { Remove-Item -LiteralPath $packDir -Recurse -Force }
    }
}

$userArgs = [string[]]@(
    "--vram-reserve-mib", "512",
    "--pcie-frac", "0.25",
    "--kv-resident", "20480",
    "--spec", "6",
    "--draft-conf", "0.35",
    "--short-read", "128",
    "--prefill", "auto",
    "--mtp-draft-vocab", $vocabPath,
    "--expert-profile", $dstProfile,
    "--expert-profile-save", $dstProfile,
    "--expert-profile-save-every", "10"
)

$fullArgs = [string[]]@(
    "--pack", $packDir,
    "--native", $trunkPath,
    "--native-dense-gguf", $trunkPath,
    "--ple-gguf", $shard2Path,
    "--expert-cache", "auto",
    "--kv", "int8",
    "--max-context", "262144"
) + $userArgs

Set-JsonProp $launchObj "args"                    $fullArgs
Set-JsonProp $launchObj "args_written"            $fullArgs
Set-JsonProp $launchObj "args_derived"            $fullArgs
Set-JsonProp $launchObj "user_args"               $userArgs
Set-JsonProp $launchObj "tokenizer"               (Join-Path $packDir "tokenizer")
Set-JsonProp $launchObj "model_name"              $customId
Set-JsonProp $launchObj "log"                     (Join-Path $dstLaunchDir ($presetName + ".engine.log"))
Set-JsonProp $launchObj "own_gguf_dir"            $dstModelDir
Set-JsonProp $launchObj "display_name"            $presetName
Set-JsonProp $launchObj "base_model"              $baseModel
Set-JsonProp $launchObj "custom_bytes"            $actualShard1Bytes
Set-JsonProp $launchObj "custom_source"           $shard1Path
Set-JsonProp $launchObj "reasoning_budget_tokens" 32768
Set-JsonProp $launchObj "aliases"                 ([string[]]@($ompModelId))
if (-not ($launchObj.PSObject.Properties.Name -contains "sampling") -or -not $launchObj.sampling) {
    Set-JsonProp $launchObj "sampling" ([pscustomobject]@{ temperature = 0.8; top_p = 0.95; top_k = 20; min_p = 0.03 })
}
if ($launchObj.PSObject.Properties.Name -contains "vision" -and $launchObj.vision) {
    Set-JsonProp $launchObj.vision "mmproj" $mmprojPath
    Set-JsonProp $launchObj.vision "model"  $trunkPath
    Set-JsonProp $launchObj.vision "gpu"    $false
}
Write-ValidatedJson (Join-Path $dstLaunchDir ($presetName + ".json")) (($launchObj | ConvertTo-Json -Depth 10) + "`n")

Write-Host ""
Write-Host "============================================================" -ForegroundColor Green
Write-Host "  [DONE] Settings installed for $env:USERNAME" -ForegroundColor Green
Write-Host "============================================================" -ForegroundColor Green
if ($modelsReady) {
    Write-Host "Next step: start Strata with:" -ForegroundColor White
    Write-Host "  strata launch --preset `"$presetName`" --yes --no-tui" -ForegroundColor Cyan
    Write-Host "First launch prepares the trunk view, expert pack, and DFlash2 drafter once." -ForegroundColor Gray
} else {
    Write-Host "Next step: download the missing file(s) into $dstModelDir and re-run:" -ForegroundColor Yellow
    Write-Host "  3-COPY-MY-SETTINGS.bat --repo $($selected.RepoKey) --quant $($selected.Quant)" -ForegroundColor Cyan
}
# ::PS_CODE_END::