# Phenom Maya Launcher
param(
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$CliArgs
)

$ErrorActionPreference = "Stop"
$userProfile = $env:USERPROFILE
$repo = Join-Path $userProfile "Documents\GitHub\project-maya"
$pyExe = Join-Path $repo ".venv\Scripts\python.exe"
$mayaPy = Join-Path $repo "maya.py"
$outLog = Join-Path $repo "maya-launcher.out.log"
$errLog = Join-Path $repo "maya-launcher.err.log"
$pidFile = Join-Path $env:TEMP "maya-8081.pid"
$stateFile = Join-Path $env:TEMP "maya-8081.state.json"
$port = 8081
$strataPort = 8080
$defaultPreset = "nano-m"

$presetCatalog = [ordered]@{
    deepseek = @{
        Config = "maya-deepseek-1214-maya-xs.json"
        Label = "DeepSeek-V4.1-Flash-1214 (Maya-XS)"
        Aliases = @("ds4", "ds41", "deepseek-1214", "maya-xs")
    }
    "nano-m" = @{
        Config = "maya-nemochonk-maya-m.json"
        Label = "Mistral 5 Nano 95B-A7B (Maya-M IQ3_S)"
        Aliases = @("nano", "nemochonk", "mistral5-nano", "maya-m")
    }
    "nano-l" = @{
        Config = "maya-nemochonk-maya-l.json"
        Label = "Mistral 5 Nano 95B-A7B (Maya-L MXFP4)"
        Aliases = @("maya-l")
    }
    "nano-s" = @{
        Config = "maya-nemochonk-maya-s.json"
        Label = "Mistral 5 Nano 95B-A7B (Maya-S IQ2_M)"
        Aliases = @("maya-s")
    }
}

$validActions = @("launch", "stop", "status", "logs", "bench", "report", "presets", "help")
$Action = $null
$Preset = $null
$Swap = $false
$NoWait = $false

$i = 0
while ($i -lt $CliArgs.Count) {
    $tok = [string]$CliArgs[$i]
    $low = $tok.ToLowerInvariant()
    if ($low -in @("-swap", "--swap")) {
        $Swap = $true
    } elseif ($low -in @("-nowait", "--nowait", "--no-wait")) {
        $NoWait = $true
    } elseif ($low -in @("-h", "-help", "--help", "/?")) {
        $Action = "help"
    } elseif ($low -in @("-preset", "--preset", "-model", "--model", "-p")) {
        if ($i + 1 -ge $CliArgs.Count) { throw "Missing value after $tok" }
        $i++
        $Preset = [string]$CliArgs[$i]
    } elseif ($low -match '^(?:-|--)(?:preset|model)=(.+)$') {
        $Preset = $Matches[1]
    } elseif ($null -eq $Action -and $validActions -contains $low) {
        $Action = $low
    } elseif ($null -eq $Preset -and -not $tok.StartsWith("-")) {
        $Preset = $tok
    } else {
        throw "Unknown argument: $tok. Run 'maya help' for usage."
    }
    $i++
}

if (-not $Action) { $Action = "presets" }

function Read-MayaState {
    if (-not (Test-Path $stateFile)) { return $null }
    try { return (Get-Content $stateFile -Raw | ConvertFrom-Json) } catch { return $null }
}

function Write-MayaState {
    param([int]$ProcId, [hashtable]$Info)
    $obj = [ordered]@{
        pid = $ProcId
        preset = $Info.Name
        label = $Info.Label
        config = $Info.ConfigPath
        log = $Info.LogPath
        port = $port
    }
    $obj | ConvertTo-Json -Depth 4 | Set-Content -Path $stateFile
    Set-Content -Path $pidFile -Value $ProcId -Encoding ascii
}

function Resolve-MayaPreset {
    param([string]$Requested)
    $key = if ($Requested) { $Requested.Trim().ToLowerInvariant() } else { $defaultPreset }

    $canonical = $null
    $cfgFile = $null
    $label = $null

    if ($presetCatalog.Contains($key)) {
        $canonical = $key
        $cfgFile = $presetCatalog[$key].Config
        $label = $presetCatalog[$key].Label
    } else {
        foreach ($name in $presetCatalog.Keys) {
            if ($presetCatalog[$name].Aliases -contains $key) {
                $canonical = $name
                $cfgFile = $presetCatalog[$name].Config
                $label = $presetCatalog[$name].Label
                break
            }
        }
    }

    if (-not $canonical) {
        $candidates = @(
            $Requested,
            "$Requested.json",
            "maya-$Requested.json"
        ) | Where-Object { $_ }
        foreach ($cand in $candidates) {
            $full = if ([System.IO.Path]::IsPathRooted($cand)) { $cand } else { Join-Path $repo $cand }
            if (Test-Path $full) {
                $canonical = [System.IO.Path]::GetFileNameWithoutExtension($full) -replace '^maya-', ''
                $cfgFile = $full
                $label = $canonical
                break
            }
        }
    }

    if (-not $cfgFile) {
        throw "Unknown Maya preset '$Requested'. Run 'maya presets' to see available presets."
    }

    $cfgPath = if ([System.IO.Path]::IsPathRooted($cfgFile)) { $cfgFile } else { Join-Path $repo $cfgFile }
    $logPath = Join-Path $repo ("maya-$canonical.log")
    if (Test-Path $cfgPath) {
        try {
            $cfgObj = Get-Content $cfgPath -Raw | ConvertFrom-Json
            if ($cfgObj.log) { $logPath = [string]$cfgObj.log }
            if ($cfgObj.model_name -and -not $label) { $label = [string]$cfgObj.model_name }
        } catch { }
    }

    return @{
        Name = $canonical
        Label = $label
        ConfigPath = $cfgPath
        LogPath = $logPath
    }
}

function Get-PortOwners {
    param([int]$TargetPort)
    Get-NetTCPConnection -LocalPort $TargetPort -State Listen -ErrorAction SilentlyContinue |
        Select-Object -ExpandProperty OwningProcess -Unique
}

function Get-MayaEngineProcesses {
    Get-Process -Name "maya-*" -ErrorAction SilentlyContinue | Where-Object {
        $_.Path -and $_.Path.StartsWith($repo, [System.StringComparison]::OrdinalIgnoreCase)
    }
}

function Test-MayaReady {
    try {
        $health = Invoke-RestMethod -Uri "http://127.0.0.1:$port/health" -TimeoutSec 2
        if ($health.status -ne "ok") { return $null }
        if ($health.model) { return [string]$health.model }
        $resp = Invoke-RestMethod -Uri "http://127.0.0.1:$port/v1/models" -TimeoutSec 2
        if ($resp.data -and $resp.data.Count -gt 0) {
            return ($resp.data | ForEach-Object { $_.id }) -join ", "
        }
        return "ok"
    } catch {
        return $null
    }
}

function Stop-MayaServer {
    $stopped = $false
    $cleanUnload = $false

    if (@(Get-PortOwners -TargetPort $port).Count -gt 0) {
        try {
            Invoke-RestMethod -Method Post -Uri "http://127.0.0.1:$port/models/unload" -Body '{}' -ContentType "application/json" -TimeoutSec 45 -ErrorAction Stop | Out-Null
            $deadline = [DateTime]::UtcNow.AddSeconds(15)
            while ([DateTime]::UtcNow -lt $deadline -and @(Get-MayaEngineProcesses).Count -gt 0) {
                Start-Sleep -Milliseconds 250
            }
            if (@(Get-MayaEngineProcesses).Count -eq 0) {
                $cleanUnload = $true
            }
        } catch { }
    }

    if (Test-Path $pidFile) {
        $savedPid = (Get-Content $pidFile -Raw -ErrorAction SilentlyContinue).Trim()
        if ($savedPid -match '^\d+$') {
            $proc = Get-Process -Id ([int]$savedPid) -ErrorAction SilentlyContinue
            if ($proc) {
                & taskkill /PID $savedPid /T /F 2>$null | Out-Null
                $stopped = $true
            }
        }
        Remove-Item $pidFile -Force -ErrorAction SilentlyContinue
    }

    $extraPids = [System.Collections.Generic.HashSet[int]]::new()
    foreach ($p in (Get-PortOwners -TargetPort $port)) { [void]$extraPids.Add([int]$p) }
    foreach ($eng in (Get-MayaEngineProcesses)) { [void]$extraPids.Add($eng.Id) }

    foreach ($procId in $extraPids) {
        & taskkill /PID $procId /T /F 2>$null | Out-Null
        $stopped = $true
    }

    Remove-Item $stateFile -Force -ErrorAction SilentlyContinue

    if ($stopped -or $cleanUnload) {
        Start-Sleep -Milliseconds 400
        $note = if ($cleanUnload) { " (clean engine unload)" } else { "" }
        Write-Host "Stopped Maya on :$port$note and released VRAM/RAM." -ForegroundColor Green
    } else {
        Write-Host "Maya is not running on :$port." -ForegroundColor Yellow
    }
}

function Stop-StrataIfNeeded {
    $strataPids = @(Get-PortOwners -TargetPort $strataPort)
    if ($strataPids.Count -eq 0) { return }

    if (-not $Swap) {
        $ans = Read-Host "Port :$strataPort (Strata) is active (PID $($strataPids -join ', ')). Stop it to free VRAM? (y/N)"
        if ($ans -notin @("y", "Y", "yes", "YES")) {
            throw "Aborted: stop Strata on :$strataPort first (or pass -Swap / --swap)."
        }
    }

    if (Get-Command strata -ErrorAction SilentlyContinue) {
        & strata stop 2>$null
        Start-Sleep -Milliseconds 800
    }
    foreach ($procId in (Get-PortOwners -TargetPort $strataPort)) {
        & taskkill /PID $procId /T /F 2>$null | Out-Null
    }
    Start-Sleep -Milliseconds 500
    Write-Host "Cleared port :$strataPort." -ForegroundColor Cyan
}

switch ($Action) {
    "launch" {
        $info = Resolve-MayaPreset -Requested $Preset
        if (-not (Test-Path $info.ConfigPath)) {
            throw "Config not found for preset '$($info.Name)': $($info.ConfigPath)"
        }

        $state = Read-MayaState
        $already = Test-MayaReady
        $portOwners = @(Get-PortOwners -TargetPort $port)

        if ($already -or $portOwners.Count -gt 0) {
            if ($state -and $state.preset -eq $info.Name) {
                if ($already) {
                    Write-Host "Maya [$($info.Name)] is already ready: http://127.0.0.1:$port/v1 ($already)" -ForegroundColor Green
                } else {
                    Write-Host "Maya [$($info.Name)] is already starting on :$port. Check 'maya status' or 'maya logs'." -ForegroundColor Yellow
                }
                return
            }

            $curName = if ($state -and $state.preset) { $state.preset } else { "unknown" }
            if (-not $Swap) {
                $ans = Read-Host "Maya [$curName] is active on :$port. Stop it to launch [$($info.Name)]? (y/N)"
                if ($ans -notin @("y", "Y", "yes", "YES")) {
                    throw "Aborted: run 'maya stop' or pass -Swap / --swap."
                }
            }
            Stop-MayaServer
        }

        Stop-StrataIfNeeded
        Remove-Item $outLog, $errLog -Force -ErrorAction SilentlyContinue
        $env:MAYA_NO_OPEN = "1"
        $env:MAYA_LOOP_GUARD_MEMO = "1"
        if ($info.Name -eq "deepseek") {
            $env:MAYA_DS4_REPLY_REUSE = "1"
        } else {
            Remove-Item Env:MAYA_DS4_REPLY_REUSE -ErrorAction SilentlyContinue
        }

        $argStr = "`"$mayaPy`" --config `"$($info.ConfigPath)`" --port $port"
        $proc = Start-Process -FilePath $pyExe `
            -ArgumentList $argStr `
            -WorkingDirectory $repo `
            -WindowStyle Hidden `
            -RedirectStandardOutput $outLog `
            -RedirectStandardError $errLog `
            -PassThru

        Write-MayaState -ProcId $proc.Id -Info $info

        if ($NoWait) {
            Write-Host "Maya [$($info.Name)] starting in background (PID $($proc.Id)). Run 'maya status' to check readiness." -ForegroundColor Cyan
            return
        }

        Write-Host "Starting Maya [$($info.Name)] ($($info.Label)) in background (PID $($proc.Id))..." -ForegroundColor Cyan
        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        $timeoutSec = 180

        while ($sw.Elapsed.TotalSeconds -lt $timeoutSec) {
            $ready = Test-MayaReady
            if ($ready) {
                $secs = [math]::Round($sw.Elapsed.TotalSeconds, 1)
                Write-Host "Ready in ${secs}s: http://127.0.0.1:$port/v1 ($ready)" -ForegroundColor Green
                return
            }

            if ($proc.HasExited) {
                Write-Host "Maya [$($info.Name)] exited early (code $($proc.ExitCode)). Last launcher output:" -ForegroundColor Red
                if (Test-Path $errLog) { Get-Content $errLog -Tail 20 }
                if (Test-Path $outLog) { Get-Content $outLog -Tail 20 }
                Remove-Item $pidFile, $stateFile -Force -ErrorAction SilentlyContinue
                exit 1
            }

            Start-Sleep -Seconds 1
        }

        Write-Host "Timed out after ${timeoutSec}s waiting for :$port. Inspect with 'maya logs'." -ForegroundColor Yellow
        exit 1
    }
    "stop" {
        Stop-MayaServer
    }
    "status" {
        $state = Read-MayaState
        $ready = Test-MayaReady
        $owners = @(Get-PortOwners -TargetPort $port)
        $apiState = if ($ready) {
            "ready ($ready)"
        } elseif ($owners.Count -gt 0) {
            "loading (PID $($owners -join ', '))"
        } else {
            "down"
        }
        $engs = @(Get-MayaEngineProcesses)
        $engName = if ($engs.Count -gt 0) { ($engs.Name | Select-Object -Unique) -join ", " } else { "none" }
        $ramGb = if ($engs.Count -gt 0) { [math]::Round(($engs | Measure-Object WorkingSet64 -Sum).Sum / 1GB, 2) } else { 0 }
        [PSCustomObject]@{
            Preset = if ($owners.Count -gt 0 -and $state -and $state.preset) { $state.preset } else { "none" }
            Endpoint = "http://127.0.0.1:$port/v1"
            Status = $apiState
            Engine = $engName
            EngineGB = $ramGb
            GPU = (nvidia-smi --query-gpu=memory.used,memory.total,display_active --format=csv,noheader)
        } | Format-List
    }
    "logs" {
        $logTarget = $null
        if ($Preset) {
            $logTarget = (Resolve-MayaPreset -Requested $Preset).LogPath
        } else {
            $state = Read-MayaState
            if ($state -and $state.log) { $logTarget = [string]$state.log }
            else { $logTarget = (Resolve-MayaPreset -Requested $defaultPreset).LogPath }
        }
        if ($logTarget -and (Test-Path $logTarget)) { Get-Content $logTarget -Tail 40 }
        elseif (Test-Path $outLog) { Get-Content $outLog -Tail 40 }
        else { Write-Host "No Maya logs found yet." -ForegroundColor Yellow }
    }
    "bench" {
        $info = Resolve-MayaPreset -Requested $Preset
        if (-not (Test-Path $info.ConfigPath)) {
            throw "Config not found for preset '$($info.Name)': $($info.ConfigPath)"
        }
        Stop-MayaServer
        Stop-StrataIfNeeded
        Push-Location $repo
        try {
            & $pyExe $mayaPy --config $info.ConfigPath --bench
        } finally {
            Pop-Location
        }
    }
    "report" {
        $info = Resolve-MayaPreset -Requested $Preset
        if (-not (Test-Path $info.ConfigPath)) {
            throw "Config not found for preset '$($info.Name)': $($info.ConfigPath)"
        }
        Push-Location $repo
        try {
            & $pyExe $mayaPy --config $info.ConfigPath --report
        } finally {
            Pop-Location
        }
    }
    "presets" {
        $state = Read-MayaState
        $liveOwners = @(Get-PortOwners -TargetPort $port)
        $active = if ($liveOwners.Count -gt 0 -and $state -and $state.preset) { $state.preset } else { "" }
        $seenConfigs = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        $list = [System.Collections.Generic.List[object]]::new()

        foreach ($name in $presetCatalog.Keys) {
            $entry = $presetCatalog[$name]
            $full = Join-Path $repo $entry.Config
            [void]$seenConfigs.Add($entry.Config)
            $list.Add([PSCustomObject]@{
                Active = if ($active -eq $name) { "*" } else { "" }
                Preset = $name
                Aliases = ($entry.Aliases -join ", ")
                Config = $entry.Config
                Ready = if (Test-Path $full) { "Yes" } else { "Missing" }
            })
        }

        Get-ChildItem $repo -Filter "maya-*.json" -File -ErrorAction SilentlyContinue | ForEach-Object {
            if (-not $seenConfigs.Contains($_.Name)) {
                $short = [System.IO.Path]::GetFileNameWithoutExtension($_.Name) -replace '^maya-', ''
                $list.Add([PSCustomObject]@{
                    Active = if ($active -eq $short) { "*" } else { "" }
                    Preset = $short
                    Aliases = ""
                    Config = $_.Name
                    Ready = "Yes"
                })
            }
        }

        $list | Format-Table -AutoSize
    }
    "help" {
        @"
Usage: maya <action> [--preset <name>] [--swap] [--no-wait]

Actions:
  launch [--preset <name>] [--swap] [--no-wait]   Start preset on :8081 (default: $defaultPreset)
  stop                                            Cleanly unload engine (saving .nc_eprof) and stop :8081
  status                                          Show active preset, :8081 status, engine RAM, GPU
  logs [--preset <name>]                          Show last 40 lines of active (or named) preset log
  presets                                         List available Maya presets and configs
  bench [--preset <name>]                         Run Project Maya built-in benchmark for preset
  report [--preset <name>]                        Generate maya-report.txt for preset

Examples:
  maya launch --preset nano-m --swap
  maya launch nano-m -Swap
  maya launch --preset deepseek --swap
  maya status
  maya stop
"@ | Write-Host
    }
}