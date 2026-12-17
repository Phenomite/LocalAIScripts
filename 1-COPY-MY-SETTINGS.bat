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

$utf8NoBom = [Text.UTF8Encoding]::new($false)
$repoRoot  = $env:SETTINGS_ROOT.TrimEnd('\')
$argText   = if ($env:SETTINGS_ARGS) { $env:SETTINGS_ARGS } else { "" }

$skipModels     = $argText -match '(?i)(^|\s)--skip-models(\s|$)'
$offlineCatalog = $argText -match '(?i)(^|\s)--offline(\s|$)'
$cliRepo        = if ($argText -match '(?i)(?:^|\s)--repo\s+([^\s"]+)')  { $Matches[1].ToLowerInvariant() } else { $null }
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
$srcLaunch    = Join-Path $repoRoot "configs\Strata\launch\$defaultPresetName.json"
$srcPreset    = Join-Path $repoRoot "configs\Strata\launch-presets\$defaultPresetName.json"
$srcProfile   = @(
    (Join-Path $repoRoot "configs\Strata\Models\qwen4-35b-a3b\expert-profile-unbound-rco-iq3_s.bin"),
    (Join-Path $repoRoot "configs\Strata\Models\$defaultPresetName\expert-profile-unbound-rco-iq3_s.bin")
) | Where-Object { [IO.File]::Exists($_) } | Select-Object -First 1

# Hand-editable SHA-256 hashes (full 64-char or 8+ char prefixes both match)
$sharedHashes = @{
    Shard2Q8 = @(
        "537fac733dd303202d4d13e517fd27eb0726b4e6452a45ae6540fa5db067ba0e", # canonical split Q8_0
        "5264f7d48ed90012e76c38346b24baa1d7e104bec5ddf56f1f343c1d1b93b17c"  # nokeepai standalone engram-Q8_0
    )
    LossyShard2 = @(
        "419b93856e79a6f2338160d98d3b6b75042c57786af92c3010405b7b808dc4b4", # IQ4_NL split
        "c020cc5dc30f5c07cb295678173ee7d9ba1e76768fde3f46eada1495b65ea358", # IQ4_NL standalone
        "49b857ad091ade192fedea77effbb613853803ec78cfef2a021d0502106ad089", # Q4_0 split
        "4efe6316660dd33f098820555c7f94b5c4d8c895421185b228314be08c8fd651", # Q5_0 split
        "936673997e4764f046df6db5b59875c26b2b7cd0dfeb4e369458b02bb9c2f25e"  # Q5_1 split
    )
    MmprojBF16 = @(
        "db3ccef727493272bd338ca87a3e186caaf5fe442118de1c561f7e07ac15a70e", # unsloth mmproj-BF16
        "0b6ddbf8bf4aa1ed9534457cd2cb694b16bea0914410e41c454dc6938018237e"  # nokeepai mmproj-BF16
    )
}

$repoDefs = @{
    "nokeepai" = @{ Key = "nokeepai"; Repo = "nokeepai/Qwen4-35B-A3B-Unbound-GGUF";     DefaultQuant = "RCO-IQ3_S" }
    "unsloth"  = @{ Key = "unsloth";  Repo = "unsloth/Qwen4-35B-A3B-GGUF";              DefaultQuant = "UD-IQ4_XS" }
    "ista"     = @{ Key = "ista";     Repo = "ISTA-DASLab/Qwen4-35B-A3B-GSQ-RCO-GGUF";  DefaultQuant = "GSQ-RCO-IQ3_S" }
}

# Offline fallback catalog (live HF API supplies current LFS SHA-256 hashes when online)
$fallbackCatalog = @{
    "nokeepai" = @(
        @{ Quant = "IQ2_M";       Path = "IQ2_M/Qwen4-35B-A3B-Unbound-IQ2_M-00001-of-00002.gguf";             Sha256 = "8098ab43123790402c63b11053c18ce77d37f08e50e599fe0ec3dbabca5b0c4f" },
        @{ Quant = "RCO-IQ3_XXS"; Path = "RCO-IQ3_XXS/Qwen4-35B-A3B-Unbound-RCO-IQ3_XXS-00001-of-00002.gguf"; Sha256 = "dbfa12307ca2a0ce80e933ec33da40b6f69b51a774454390b19954326014ca6d" },
        @{ Quant = "IQ3_XXS";     Path = "IQ3_XXS/Qwen4-35B-A3B-Unbound-IQ3_XXS-00001-of-00002.gguf";         Sha256 = "4b8e86d594fd3bd3f8b48610712eb03d426faf4301bda2ec39bf342e9bad6f0e" },
        @{ Quant = "RCO-IQ3_S";   Path = "RCO-IQ3_S/Qwen4-35B-A3B-Unbound-RCO-IQ3_S-00001-of-00002.gguf";     Sha256 = "ad14c149e5b7cb152647b295b260fd2a79364c6868e803cb760ab759bafade58" },
        @{ Quant = "Q3_K_S";      Path = "Q3_K_S/Qwen4-35B-A3B-Unbound-Q3_K_S-00001-of-00002.gguf";           Sha256 = "6566f86404181556c9e8727773f2b617f48f08b1f827a4c8b021b6471f9f7bbf" },
        @{ Quant = "Q3_K_M";      Path = "Q3_K_M/Qwen4-35B-A3B-Unbound-Q3_K_M-00001-of-00002.gguf";           Sha256 = "b67a61b699ff81dca6dd94916dd2f946d9716244f68fdacc369172c2c8bf4d49" },
        @{ Quant = "IQ3_M";       Path = "IQ3_M/Qwen4-35B-A3B-Unbound-IQ3_M-00001-of-00002.gguf";             Sha256 = "cfa6fa3c112cfe6b953538e58a097320972c69f6ff50adceabbc2fc60f87067c" },
        @{ Quant = "IQ4_XS";      Path = "IQ4_XS/Qwen4-35B-A3B-Unbound-IQ4_XS-00001-of-00002.gguf";           Sha256 = "08cd862e2465aff4bc92291acf447fa789cacdc30beec29b1f314864543884bd" },
        @{ Quant = "Q4_K_S";      Path = "Q4_K_S/Qwen4-35B-A3B-Unbound-Q4_K_S-00001-of-00002.gguf";           Sha256 = "a3d5d4bf92817709de4bafe6d2ed308dec145be4bf6673450d3c1698569b9398" },
        @{ Quant = "Q4_K_M";      Path = "Q4_K_M/Qwen4-35B-A3B-Unbound-Q4_K_M-00001-of-00002.gguf";           Sha256 = "363ff3fa2e4011d227aedf2504eb733fa77ab11c8d95f65a9e33f184da21d52b" },
        @{ Quant = "Q5_K_M";      Path = "Q5_K_M/Qwen4-35B-A3B-Unbound-Q5_K_M-00001-of-00002.gguf";           Sha256 = "bab231c103502207c9627743acd924842992c37e47be4bca0ca138e1a3188c55" },
        @{ Quant = "Q6_K";        Path = "Q6_K/Qwen4-35B-A3B-Unbound-Q6_K-00001-of-00002.gguf";               Sha256 = "629ebca64b66668a2a2da9b904d03a8808a33ec51a1365752ce79c00dc9dc2ad" },
        @{ Quant = "Q8_0";        Path = "Q8_0/Qwen4-35B-A3B-Unbound-Q8_0-00001-of-00002.gguf";               Sha256 = "53474f8016906fdc23895b404e79c3c88e6d64474ec644e033e010d18469517a" }
    )
    "ista" = @(
        @{ Quant = "GSQ-RCO-IQ2_S";    Path = "Qwen4-35B-A3B-GSQ-RCO-IQ2_S-00001-of-00002.gguf";    Sha256 = "" },
        @{ Quant = "GSQ-RCO-Q3_K_XXS"; Path = "Qwen4-35B-A3B-GSQ-RCO-Q3_K_XXS-00001-of-00002.gguf"; Sha256 = "" },
        @{ Quant = "GSQ-RCO-IQ3_XXS";  Path = "Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS-00001-of-00002.gguf";  Sha256 = "" },
        @{ Quant = "GSQ-RCO-IQ3_S";    Path = "Qwen4-35B-A3B-GSQ-RCO-IQ3_S-00001-of-00002.gguf";    Sha256 = "" },
        @{ Quant = "GSQ-RCO-Q3_K";     Path = "Qwen4-35B-A3B-GSQ-RCO-Q3_K-00001-of-00002.gguf";     Sha256 = "" },
        @{ Quant = "GSQ-RCO-Q3_K_XL";  Path = "Qwen4-35B-A3B-GSQ-RCO-Q3_K_XL-00001-of-00002.gguf";  Sha256 = "" },
        @{ Quant = "GSQ-RCO-Q4_K_S";   Path = "Qwen4-35B-A3B-GSQ-RCO-Q4_K_S-00001-of-00002.gguf";   Sha256 = "" }
    )
    "unsloth" = @(
        "UD-IQ1_S","UD-IQ1_M","UD-IQ2_XXS","UD-IQ2_XS","UD-IQ2_S","UD-IQ2_M","UD-Q2_K_XL",
        "UD-IQ3_XXS","UD-IQ3_S","UD-Q3_K_XL","UD-IQ4_XS","UD-IQ4_NL","UD-Q4_K_S","UD-Q4_K_M",
        "UD-Q4_K_XL","UD-Q5_K_S","UD-Q5_K_M","UD-Q5_K_XL","UD-Q6_K","UD-Q6_K_XL","Q8_0","UD-Q8_K_XL"
    ) | ForEach-Object { @{ Quant = $_; Path = "$_/Qwen4-35B-A3B-$_-00001-of-00002.gguf"; Sha256 = "" } }
}

$hashCache = @{}
$repoCache = @{}

function Ensure-Dir([string]$Path) {
    if (-not [IO.Directory]::Exists($Path)) { [void][IO.Directory]::CreateDirectory($Path) }
}

function Backup-IfExists([string]$Path) {
    if ([IO.File]::Exists($Path)) {
        Copy-Item -LiteralPath $Path -Destination "$Path.bak" -Force
        Write-Host "[BACKUP] $Path.bak" -ForegroundColor DarkGray
    }
}

function Set-JsonProp([object]$Obj, [string]$Name, [object]$Value) {
    $Obj | Add-Member -MemberType NoteProperty -Name $Name -Value $Value -Force
}

function Write-ValidatedJson([string]$Path, [object]$Obj) {
    $json = ($Obj | ConvertTo-Json -Depth 10) + "`n"
    $null = $json | ConvertFrom-Json
    Backup-IfExists $Path
    [IO.File]::WriteAllText($Path, $json, $utf8NoBom)
    Write-Host "[OK] $Path" -ForegroundColor Green
}

function Rewrite-ProfilePaths([string]$Text) {
    $escaped = $userProfile.Replace('\', '\\')
    return [regex]::Replace($Text, '(?i)[A-Z]:\\\\Users\\\\[^\x22\\]+', { $escaped })
}

function Get-StrataSlug([string]$Text) {
    $s = [regex]::Replace($Text.ToLowerInvariant(), '[^a-z0-9]+', '-').Trim('-')
    if ($s.Length -gt 40) { $s = $s.Substring(0, 40).Trim('-') }
    if ($s) { $s } else { "build" }
}

function Read-Prompt([string]$Prompt) {
    Write-Host -NoNewline "$Prompt`: "
    if ([Console]::IsInputRedirected) { [Console]::In.ReadLine() } else { Read-Host }
}

function Get-CachedSha256([string]$Path) {
    $fi = Get-Item -LiteralPath $Path -ErrorAction Stop
    $key = "$($fi.FullName)|$($fi.LastWriteTimeUtc.Ticks)|$($fi.Length)"
    if (-not $hashCache.ContainsKey($key)) {
        Write-Host "[HASH] $(Split-Path -Leaf $Path) ..." -ForegroundColor DarkGray
        $hashCache[$key] = (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
    }
    return $hashCache[$key]
}

function Test-HashMatch([string]$Actual, [string[]]$Expected) {
    if (-not $Actual -or -not $Expected) { return $false }
    foreach ($h in $Expected) {
        if ($h -and $Actual.StartsWith($h.Trim().ToLowerInvariant(), [StringComparison]::OrdinalIgnoreCase)) {
            return $true
        }
    }
    return $false
}

function Test-GgufHeader([string]$Path) {
    try {
        $fs = [IO.File]::OpenRead($Path)
        try {
            $b = New-Object byte[] 4
            return ($fs.Read($b, 0, 4) -eq 4 -and $b[0] -eq 0x47 -and $b[1] -eq 0x47 -and $b[2] -eq 0x55 -and $b[3] -eq 0x46)
        } finally { $fs.Close() }
    } catch { return $false }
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
        if (Get-Command nvidia-smi -ErrorAction SilentlyContinue) {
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
        $native = @("GSQ-RCO-IQ2_S","GSQ-RCO-IQ3_XXS","GSQ-RCO-IQ3_S","GSQ-RCO-Q3_K_XXS","GSQ-RCO-Q3_K","GSQ-RCO-Q3_K_XL","GSQ-RCO-Q4_K_S")
        return $(if ($q -in $native) { $q } else { "GSQ-RCO-IQ3_S" })
    }
    if ($RepoKey -eq "unsloth") {
        if ($q -in @("UD-IQ3_XXS","UD-IQ4_XS","UD-Q4_K_XL","UD-Q5_K_XL","UD-Q6_K_XL","UD-Q8_K_XL")) { return $q }
        switch -Regex ($q) {
            'Q8'         { return "UD-Q8_K_XL" }
            'Q6'         { return "UD-Q6_K_XL" }
            'Q5'         { return "UD-Q5_K_XL" }
            'IQ4'        { return "UD-IQ4_XS" }
            'Q4'         { return "UD-Q4_K_XL" }
            'IQ1|IQ2|Q2' { return "GSQ-RCO-IQ2_S" }
            default      { return "UD-IQ3_XXS" }
        }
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

function Get-RepoQuants([string]$RepoKey) {
    if ($repoCache.ContainsKey($RepoKey)) { return $repoCache[$RepoKey] }
    $def = $repoDefs[$RepoKey]
    $items = New-Object System.Collections.Generic.List[hashtable]
    $source = "built-in"

    if (-not $offlineCatalog) {
        try {
            $resp = Invoke-RestMethod -Uri "https://huggingface.co/api/models/$($def.Repo)?blobs=true" -Headers @{ "User-Agent" = "LocalAIScripts/1.0" } -TimeoutSec 8
            foreach ($sib in $resp.siblings) {
                $rf = [string]$sib.rfilename
                if ($rf -notlike '*-00001-of-00002.gguf') { continue }
                $fname = $rf.Split('/')[-1]
                $qName = if ($rf -match '^([^/]+)/') { $Matches[1] } elseif ($fname -match '^Qwen4-35B-A3B-(?:Unbound-)?(.+)-00001-of-00002\.gguf$') { $Matches[1] } else { $null }
                if (-not $qName -or $qName -like '*-Paired') { continue }
                if ($RepoKey -eq "ista" -and $qName -eq "GSQ-RCO-Q2_K_XL") { continue }
                $sha = if ($sib.lfs -and $sib.lfs.sha256) { ([string]$sib.lfs.sha256).ToLowerInvariant() } else { "" }
                $items.Add(@{ RepoKey = $RepoKey; Repo = $def.Repo; Quant = $qName; Path = $rf; Filename = $fname; Sha256 = $sha; DisplayBytes = [int64]$sib.size })
            }
            if ($items.Count -gt 0) { $source = "live HF" }
        } catch { $items.Clear() }
    }

    if ($items.Count -eq 0) {
        foreach ($row in $fallbackCatalog[$RepoKey]) {
            $items.Add(@{ RepoKey = $RepoKey; Repo = $def.Repo; Quant = $row.Quant; Path = $row.Path; Filename = $row.Path.Split('/')[-1]; Sha256 = $row.Sha256; DisplayBytes = [int64]0 })
        }
    }

    $ordered = if ($source -eq "live HF") { @($items | Sort-Object { $_.DisplayBytes }) } else { @($items) }
    $repoCache[$RepoKey] = @{ Source = $source; Items = $ordered }
    return $repoCache[$RepoKey]
}

function Select-QuantInteractive {
    $currentRepo = if ($cliRepo -and $repoDefs.ContainsKey($cliRepo)) { $cliRepo } else { "nokeepai" }

    if ($cliQuant) {
        foreach ($rk in (@($currentRepo, "nokeepai", "unsloth", "ista") | Select-Object -Unique)) {
            $match = (Get-RepoQuants $rk).Items | Where-Object { $_.Quant -ieq $cliQuant } | Select-Object -First 1
            if ($match) { return $match }
        }
        throw "Unknown quant '$cliQuant'."
    }

    while ($true) {
        $def = $repoDefs[$currentRepo]
        $cat = Get-RepoQuants $currentRepo
        $items = $cat.Items
        $defaultIdx = 0
        for ($i = 0; $i -lt $items.Count; $i++) {
            if ($items[$i].Quant -ieq $def.DefaultQuant) { $defaultIdx = $i; break }
        }

        Write-Host "`n============================================================" -ForegroundColor Cyan
        Write-Host "  Select Qwen4-35B-A3B Quant (Shard 1)" -ForegroundColor Cyan
        Write-Host "  Repo: $($def.Repo) [$($cat.Source)]" -ForegroundColor Gray
        Write-Host "============================================================" -ForegroundColor Cyan
        for ($i = 0; $i -lt $items.Count; $i++) {
            $it = $items[$i]
            $bm = Resolve-BaseModel $it.RepoKey $it.Quant
            $sz = if ($it.DisplayBytes -gt 0) { "{0,5:N2} GB" -f ($it.DisplayBytes / 1e9) } else { "offline " }
            $sh = if ($it.Sha256) { $it.Sha256.Substring(0, [Math]::Min(8, $it.Sha256.Length)) } else { "unpinned" }
            $isDef = ($i -eq $defaultIdx)
            $tag = if ($isDef -and $currentRepo -eq "nokeepai") { " [Default]" } elseif ($isDef) { " [Repo Default]" } else { "" }
            $line = "{0}[{1,2}] {2,-16} ({3} | {4})  base: {5}{6}" -f $(if ($isDef) { "*" } else { " " }), ($i + 1), $it.Quant, $sz, $sh, $bm, $tag
            Write-Host $line -ForegroundColor $(if ($isDef) { "Green" } else { "White" })
        }
        Write-Host "------------------------------------------------------------" -ForegroundColor DarkGray
        Write-Host "  [N] nokeepai Unbound | [U] Unsloth Dynamic | [I] ISTA-DASLab | [Q] Quit" -ForegroundColor Gray
        Write-Host "============================================================" -ForegroundColor Cyan

        $pick = Read-Prompt "Select quant [1-$($items.Count), N/U/I, Q] (Default: $($items[$defaultIdx].Quant))"
        if ($null -eq $pick) { throw "End of input while selecting quant." }
        if ([string]::IsNullOrWhiteSpace($pick)) { return $items[$defaultIdx] }
        $p = $pick.Trim()
        if ($p -match '^(?i)q$') { Write-Host "Aborted by user." -ForegroundColor Yellow; exit 1 }
        if ($p -match '^(?i)n$') { $currentRepo = "nokeepai"; continue }
        if ($p -match '^(?i)u$') { $currentRepo = "unsloth"; continue }
        if ($p -match '^(?i)i$') { $currentRepo = "ista"; continue }

        $num = 0
        if ([int]::TryParse($p, [ref]$num) -and $num -ge 1 -and $num -le $items.Count) { return $items[$num - 1] }
        $byName = $items | Where-Object { $_.Quant -ieq $p } | Select-Object -First 1
        if ($byName) { return $byName }
        Write-Host "[WARN] Invalid selection '$p'." -ForegroundColor Yellow
    }
}

function Try-LinkExistingByHash([string]$TargetPath, [string[]]$Hashes, [string[]]$Patterns) {
    if (-not $Hashes -or -not $Patterns) { return $false }
    if ([IO.File]::Exists($TargetPath) -and (Test-HashMatch (Get-CachedSha256 $TargetPath) $Hashes)) { return $false }
    foreach ($sd in @($dstModelsRoot, $legacyCustom)) {
        if (-not [IO.Directory]::Exists($sd)) { continue }
        foreach ($pat in $Patterns) {
            foreach ($f in (Get-ChildItem -LiteralPath $sd -Filter $pat -Recurse -File -ErrorAction SilentlyContinue)) {
                if ($f.FullName -ieq $TargetPath) { continue }
                if (Test-HashMatch (Get-CachedSha256 $f.FullName) $Hashes) {
                    try {
                        if ([IO.File]::Exists($TargetPath)) { Remove-Item -LiteralPath $TargetPath -Force }
                        $null = New-Item -ItemType HardLink -Path $TargetPath -Value $f.FullName -Force
                        Write-Host "[LINKED] Reused $($f.Name) from $($f.Directory.Name) (0 extra disk space)" -ForegroundColor Cyan
                        return $true
                    } catch { return $false }
                }
            }
        }
    }
    return $false
}

function Test-SpecFile([hashtable]$Spec, [string]$Path) {
    if (-not [IO.File]::Exists($Path)) { return @{ Ok = $false; Sha = $null } }
    $hasPins = @($Spec.Hashes | Where-Object { $_ }).Count -gt 0
    if ($hasPins) {
        $sha = Get-CachedSha256 $Path
        return @{ Ok = (Test-HashMatch $sha $Spec.Hashes); Sha = $sha }
    }
    return @{ Ok = (Test-GgufHeader $Path); Sha = $null }
}

function Verify-ModelFiles([string]$Dir, [array]$Specs) {
    $missing = New-Object System.Collections.Generic.List[hashtable]
    foreach ($spec in $Specs) {
        $targetPath = Join-Path $Dir $spec.Target
        $null = Try-LinkExistingByHash $targetPath $spec.Hashes $spec.ReusePatterns

        $res = Test-SpecFile $spec $targetPath
        if (-not $res.Ok) {
            foreach ($alias in $spec.Aliases) {
                $aliasPath = Join-Path $Dir $alias
                $aRes = Test-SpecFile $spec $aliasPath
                if ($aRes.Ok) {
                    Move-Item -LiteralPath $aliasPath -Destination $targetPath -Force
                    Write-Host "[RENAMED] $alias -> $($spec.Target)" -ForegroundColor Cyan
                    $res = $aRes
                    break
                }
            }
        }

        if ($res.Ok) {
            $spec.VerifiedSha = $res.Sha
            $tag = if ($res.Sha) { "sha256 $($res.Sha.Substring(0,8))" } else { "GGUF header (offline unpinned)" }
            Write-Host "[OK] $($spec.Target) ($tag)" -ForegroundColor Green
            if ($spec.WriteDone -and $res.Sha) {
                [IO.File]::WriteAllText("$targetPath.done", "sha256 $($res.Sha)", $utf8NoBom)
                Write-Host "[OK] $($spec.Target).done" -ForegroundColor Green
            }
        } else {
            if (-not [IO.File]::Exists($targetPath)) {
                Write-Host "[MISSING] $($spec.Label)" -ForegroundColor Yellow
            } elseif ($res.Sha -and (Test-HashMatch $res.Sha $spec.BadHashes)) {
                Write-Host "[WRONG FILE] $($spec.Target) (sha256 $($res.Sha.Substring(0,8)) = lossy shard 2; need lossless Q8_0)" -ForegroundColor Yellow
            } elseif ($res.Sha) {
                $exp = ($spec.Hashes | Where-Object { $_ } | ForEach-Object { $_.Substring(0, [Math]::Min(8, $_.Length)) }) -join "/"
                Write-Host "[HASH MISMATCH] $($spec.Target) (got $($res.Sha.Substring(0,8)), expected $exp)" -ForegroundColor Yellow
            } else {
                Write-Host "[INVALID GGUF] $($spec.Target)" -ForegroundColor Yellow
            }
            $missing.Add($spec)
        }
    }
    return ,$missing
}

function Download-MissingWithHf([string]$DestDir, [array]$MissingSpecs) {
    if (-not (Get-Command hf -ErrorAction SilentlyContinue)) {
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
                Move-Item -LiteralPath $dlPath -Destination (Join-Path $DestDir $m.Target) -Force
                Write-Host "[OK] Moved -> $($m.Target)" -ForegroundColor Green
            }
        }
    } finally {
        if ([IO.Directory]::Exists($stage)) { Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

function Find-GitBash {
    $candidates = @(
        (Join-Path $env:ProgramFiles "Git\bin\bash.exe"),
        (Join-Path $localAppData "Programs\Git\bin\bash.exe")
    )
    if (${env:ProgramFiles(x86)}) { $candidates += (Join-Path ${env:ProgramFiles(x86)} "Git\bin\bash.exe") }
    $gitCmd = Get-Command git.exe -ErrorAction SilentlyContinue
    if ($gitCmd) { $candidates += (Join-Path (Split-Path -Parent (Split-Path -Parent $gitCmd.Source)) "bin\bash.exe") }
    return ($candidates | Select-Object -Unique | Where-Object { $_ -and [IO.File]::Exists($_) } | Select-Object -First 1)
}

function Find-DraftVocabEn {
    $candidates = New-Object System.Collections.Generic.List[string]
    $ctrlRoot = Join-Path $localAppData "Strata\components\control"
    if ([IO.Directory]::Exists($ctrlRoot)) {
        Get-ChildItem -LiteralPath $ctrlRoot -Directory -ErrorAction SilentlyContinue | Sort-Object {
            $v = $null; if ([version]::TryParse($_.Name, [ref]$v)) { $v } else { [version]"0.0" }
        } -Descending | ForEach-Object { $candidates.Add((Join-Path $_.FullName "data\draft_vocab_en.bin")) }
    }
    $candidates.Add((Join-Path $localAppData "Strata\terminal\current\data\draft_vocab_en.bin"))
    $termRoot = Join-Path $localAppData "Strata\terminal"
    if ([IO.Directory]::Exists($termRoot)) {
        Get-ChildItem -LiteralPath $termRoot -Directory -ErrorAction SilentlyContinue | Sort-Object Name -Descending |
            ForEach-Object { $candidates.Add((Join-Path $_.FullName "data\draft_vocab_en.bin")) }
    }
    $candidates.Add((Join-Path $localAppData "Programs\Strata\control\data\draft_vocab_en.bin"))
    return ($candidates | Select-Object -Unique | Where-Object { [IO.File]::Exists($_) } | Select-Object -First 1)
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

$prefix       = if ($selected.RepoKey -eq "nokeepai") { "unbound-" } else { "" }
$presetName   = if ($isDefaultChamp) { $defaultPresetName } else { "qwen4-$prefix$quantLower" }
$ompModelName = if ($isDefaultChamp) { "Qwen4-35B-A3B IQ3_S (Local, Niko Strata)" } else { "Qwen4-35B-A3B $($selected.Quant) (Local, Niko Strata)" }
$profileFile  = if ($isDefaultChamp) { "expert-profile-unbound-rco-iq3_s.bin" } else { "expert-profile-$prefix$quantLower.bin" }

$ompModelId   = $presetName
$customId     = "qwen4-35b-a3b-custom-" + (Get-StrataSlug $presetName)
$targetShard1 = "Qwen4-35B-A3B-$baseModel-00001-of-00002.gguf"
$targetShard2 = "Qwen4-35B-A3B-$baseModel-00002-of-00002.gguf"
$dstModelDir  = Join-Path $dstModelsRoot $presetName
$shard1Path   = Join-Path $dstModelDir $targetShard1
$shard2Path   = Join-Path $dstModelDir $targetShard2
$mmprojPath   = Join-Path $dstModelDir "mmproj-BF16.gguf"
$dstProfile   = Join-Path $dstModelDir $profileFile

Write-Host "`n[*] Selected Quant : $($selected.Repo) / $($selected.Quant)" -ForegroundColor Cyan
Write-Host "[*] Model Folder   : $dstModelDir" -ForegroundColor Gray
Write-Host "[*] Strata Preset  : $presetName (base: $baseModel | internal: $customId)" -ForegroundColor Gray
Write-Host "[*] OMP Model ID   : strata/$ompModelId`n" -ForegroundColor Gray

foreach ($dir in @($dstOmpDir, $dstRulesDir, $dstSkillsDir, $dstLaunchDir, $dstPresetDir, $dstModelDir, $dstDflashDir)) {
    Ensure-Dir $dir
}

$shard1Aliases = @($selected.Filename) | Where-Object { $_ -and $_ -ine $targetShard1 }
$shard2Aliases = @(
    "Qwen4-35B-A3B-ngram-Q8_0.gguf",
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
        Label = "Shard 1 ($($selected.RepoKey) $($selected.Quant))"; Target = $targetShard1; Aliases = $shard1Aliases
        Hashes = @($selected.Sha256); BadHashes = @(); ReusePatterns = @($targetShard1, $selected.Filename)
        HfRepo = $selected.Repo; HfPath = $selected.Path; WriteDone = $false; VerifiedSha = $null
    },
    @{
        Label = "Shard 2 (lossless Q8_0 n-gram table)"; Target = $targetShard2; Aliases = $shard2Aliases
        Hashes = $sharedHashes.Shard2Q8; BadHashes = $sharedHashes.LossyShard2
        ReusePatterns = @("*-00002-of-00002.gguf", "*PLE-Q8_0*.gguf", "*engram-Q8_0*", "*ngram-Q8_0*")
        HfRepo = "unsloth/Qwen4-35B-A3B-GGUF"; HfPath = "Q8_0/Qwen4-35B-A3B-Q8_0-00002-of-00002.gguf"
        WriteDone = $false; VerifiedSha = $null
    },
    @{
        Label = "Vision projector (mmproj-BF16)"; Target = "mmproj-BF16.gguf"; Aliases = @()
        Hashes = $sharedHashes.MmprojBF16; BadHashes = @(); ReusePatterns = @("mmproj-BF16.gguf")
        HfRepo = "unsloth/Qwen4-35B-A3B-GGUF"; HfPath = "mmproj-BF16.gguf"
        WriteDone = $true; VerifiedSha = $null
    }
)

$modelsReady = $false
if ($skipModels) {
    Write-Host "[SKIP] Model file check skipped (--skip-models)." -ForegroundColor Yellow
} else {
    $hasHf = [bool](Get-Command hf -ErrorAction SilentlyContinue)
    while ($true) {
        Write-Host "[*] Verifying model files in: $dstModelDir" -ForegroundColor Cyan
        $missing = Verify-ModelFiles $dstModelDir $modelSpecs
        if ($missing.Count -eq 0) { $modelsReady = $true; break }

        Write-Host "`nMissing or mismatched file(s) for: $dstModelDir" -ForegroundColor White
        foreach ($m in $missing) {
            $pin = ($m.Hashes | Where-Object { $_ } | ForEach-Object { $_.Substring(0, [Math]::Min(12, $_.Length)) }) -join " | "
            Write-Host "  - $($m.Label)" -ForegroundColor White
            Write-Host "    HF     : hf download $($m.HfRepo) $($m.HfPath)" -ForegroundColor Yellow
            Write-Host "    Target : $($m.Target)$(if ($pin) { " (sha256: $pin)" })" -ForegroundColor Gray
        }
        Write-Host ""
        $prompt = if ($hasHf) { "[D] Download with hf CLI | [Enter] Re-check | [O] Open folder | [S] Skip models | [Q] Quit" }
                  else        { "[Enter] Re-check | [O] Open folder | [S] Skip models & install configs only | [Q] Quit" }
        $ans = Read-Prompt $prompt
        if ($null -eq $ans -or $ans -match '^(?i)q$')   { Write-Host "Aborted by user." -ForegroundColor Yellow; exit 1 }
        elseif ($hasHf -and $ans -match '^(?i)d$')     { Download-MissingWithHf $dstModelDir $missing }
        elseif ($ans -match '^(?i)s$')                 { Write-Host "[SKIP] Continuing with config installation only." -ForegroundColor Yellow; break }
        elseif ($ans -match '^(?i)o$')                 { Start-Process explorer.exe -ArgumentList "`"$dstModelDir`"" }
        Write-Host ""
    }
}

Write-Host "`n[*] Installing English draft vocabulary..." -ForegroundColor Cyan
$vocabSrc = Find-DraftVocabEn
if ($vocabSrc) {
    Copy-Item -LiteralPath $vocabSrc -Destination (Join-Path $dstDflashDir "draft_vocab_en.bin") -Force
    Copy-Item -LiteralPath $vocabSrc -Destination (Join-Path $dstDflashDir "draft_vocab.bin") -Force
    Write-Host "[OK] $dstDflashDir\draft_vocab_en.bin (and draft_vocab.bin)" -ForegroundColor Green
} else {
    Write-Host "[WARN] draft_vocab_en.bin not found in installed Strata folders. Run 2-INSTALL-STRATA.bat, then re-run." -ForegroundColor Yellow
}

Write-Host "`n[*] Seeding expert profile..." -ForegroundColor Cyan
if (-not $srcProfile) { throw "Missing source expert profile in configs\Strata\Models." }
if ([IO.File]::Exists($dstProfile)) {
    Write-Host "[KEEP] Existing expert profile preserved: $dstProfile" -ForegroundColor Gray
} else {
    Copy-Item -LiteralPath $srcProfile -Destination $dstProfile -Force
    Write-Host "[OK] $dstProfile" -ForegroundColor Green
}

Write-Host "`n[*] Installing OMP config, models, rules, and Agent Skills..." -ForegroundColor Cyan
if (-not [IO.File]::Exists($srcOmpCfg)) { throw "Missing source file: $srcOmpCfg" }
$dstOmpCfg = Join-Path $dstOmpDir "config.yml"
Backup-IfExists $dstOmpCfg
$ompText = [IO.File]::ReadAllText($srcOmpCfg, [Text.Encoding]::UTF8)
if (-not [IO.File]::Exists("C:\Program Files\Git\bin\bash.exe")) {
    $detectedBash = Find-GitBash
    if ($detectedBash) {
        $ompText = [regex]::Replace($ompText, '(?m)^shellPath:[^\r\n]*', { "shellPath: $detectedBash" })
        Write-Host "[INFO] Updated shellPath to $detectedBash" -ForegroundColor Gray
    }
}
$ompText = [regex]::Replace($ompText, '(?m)^(\s*default:\s*)strata/[^:\r\n]+(:[^\r\n]+)?', {
    param($m) $m.Groups[1].Value + "strata/" + $ompModelId + $(if ($m.Groups[2].Success) { $m.Groups[2].Value } else { ":high" })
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
    foreach ($rf in $ruleFiles) { Copy-Item -LiteralPath $rf.FullName -Destination (Join-Path $dstRulesDir $rf.Name) -Force }
    Write-Host "[OK] Copied $($ruleFiles.Count) rule file(s) -> $dstRulesDir" -ForegroundColor Green
}

if ([IO.Directory]::Exists($srcSkillsDir)) {
    Get-ChildItem -LiteralPath $srcSkillsDir -Directory | Where-Object { [IO.File]::Exists((Join-Path $_.FullName "SKILL.md")) } | ForEach-Object {
        $targetSkill = Join-Path $dstSkillsDir $_.Name
        Ensure-Dir $targetSkill
        Copy-Item -Path (Join-Path $_.FullName "*") -Destination $targetSkill -Recurse -Force
        Write-Host "[OK] Skill '$($_.Name)' -> $targetSkill" -ForegroundColor Green
    }
}

Write-Host "`n[*] Installing Strata preset and launch configs..." -ForegroundColor Cyan
if (-not [IO.File]::Exists($srcPreset)) { throw "Missing source file: $srcPreset" }
$presetObj = (Rewrite-ProfilePaths ([IO.File]::ReadAllText($srcPreset, [Text.Encoding]::UTF8))) | ConvertFrom-Json
Set-JsonProp $presetObj "name"         $presetName
Set-JsonProp $presetObj "custom_label" $presetName
Set-JsonProp $presetObj "model"        $baseModel
Set-JsonProp $presetObj "model_path"   $shard1Path
Write-ValidatedJson (Join-Path $dstPresetDir "$presetName.json") $presetObj

if (-not [IO.File]::Exists($srcLaunch)) { throw "Missing source file: $srcLaunch" }
$launchObj = (Rewrite-ProfilePaths ([IO.File]::ReadAllText($srcLaunch, [Text.Encoding]::UTF8))) | ConvertFrom-Json
$packDir   = Join-Path $userProfile "Documents\Strata\packs\$customId"
$trunkPath = Join-Path $userProfile "Documents\Strata\models\qwen4-35b-a3b\prepared\$baseModel\trunk40-$baseModel.gguf"
$vocabPath = Join-Path $dstDflashDir "draft_vocab_en.bin"
$shard1ShaFile = Join-Path $dstModelDir ".shard1.sha256"

# Invalidate stale trunk40 and pack when Shard 1 hash or timestamp changes
if ($modelsReady -and [IO.File]::Exists($trunkPath)) {
    $curSha  = $modelSpecs[0].VerifiedSha
    $prevSha = if ([IO.File]::Exists($shard1ShaFile)) { ([IO.File]::ReadAllText($shard1ShaFile)).Trim() } else { "" }
    $hashChanged = ($curSha -and $prevSha -and ($curSha -ine $prevSha))
    $newerFile   = ((Get-Item -LiteralPath $shard1Path).LastWriteTimeUtc -gt (Get-Item -LiteralPath $trunkPath).LastWriteTimeUtc)
    if ($hashChanged -or $newerFile) {
        Write-Host "[INFO] Shard 1 changed; clearing stale trunk40 and pack for clean rebuild." -ForegroundColor Yellow
        Remove-Item -LiteralPath $trunkPath -Force
        if ([IO.Directory]::Exists($packDir)) { Remove-Item -LiteralPath $packDir -Recurse -Force }
    }
}
if ($modelsReady -and $modelSpecs[0].VerifiedSha) {
    [IO.File]::WriteAllText($shard1ShaFile, $modelSpecs[0].VerifiedSha, $utf8NoBom)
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
Set-JsonProp $launchObj "log"                     (Join-Path $dstLaunchDir "$presetName.engine.log")
Set-JsonProp $launchObj "own_gguf_dir"            $dstModelDir
Set-JsonProp $launchObj "display_name"            $presetName
Set-JsonProp $launchObj "base_model"              $baseModel
Set-JsonProp $launchObj "custom_bytes"            $(if ([IO.File]::Exists($shard1Path)) { [int64](Get-Item -LiteralPath $shard1Path).Length } else { [int64]0 })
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
Write-ValidatedJson (Join-Path $dstLaunchDir "$presetName.json") $launchObj

Write-Host "`n============================================================" -ForegroundColor Green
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