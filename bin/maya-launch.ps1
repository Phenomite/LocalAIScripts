# MayaEngine v2.0.0 Launcher
param(
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$CliArgs
)

$ErrorActionPreference = "Stop"
$userProfile = $env:USERPROFILE
$repo = Join-Path $userProfile "Documents\GitHub\project-maya"
$pyExe = Join-Path $repo ".venv\Scripts\python.exe"
$mayaPy = Join-Path $repo "maya.py"
$coreBin = Join-Path $repo "build\maya-core.exe"
$agentBench = Join-Path $repo "tools\agent_bench.py"
$modelsRoot = Join-Path $userProfile "Documents\Maya"
$devDataDir = $modelsRoot
$benchOutDir = Join-Path $devDataDir "bench"
$outLog = Join-Path $devDataDir "logs\maya-launcher.out.log"
$errLog = Join-Path $devDataDir "logs\maya-launcher.err.log"
$pidFile = Join-Path $env:TEMP "maya-8081.pid"
$stateFile = Join-Path $env:TEMP "maya-8081.state.json"
$port = 8081
$strataPort = 8080
$defaultPreset = "nano-s"

$ringCpus = "0,1,10,11,12,13,22,23,2,6,14,18,3,7,15,19,4,8,16,20,5,9,17,21"
$mmprojPath = Join-Path $modelsRoot "mmproj-NemoChonk-Nano-95B-A7B-Preview-BF16.gguf"

$presetCatalog = [ordered]@{
    "nano-s" = @{
        Label = "Mistral 5 Nano 95B-A7B (Maya-S IQ2_M Concise-Derisked)"
        Aliases = @("nano", "nemochonk", "mistral5-nano", "maya-s")
        Dialect = "nemochonk"
        ModelPath = Join-Path $modelsRoot "NemoChonk-Nano-95B-A7B-Preview-Maya-S-IQ2_M-Concise-Derisked.gguf"
        Mmproj = $mmprojPath
        ExtraArgs = @("--backend", "cuda", "--max-context", "131072", "--kv", "f16", "--drafting", "mtp+lookup", "--cpu-threads", "23", "--reserve-gb", "0.25")
        Env = @{
            MAYA_NC_CPU_LANE_CPUS = $ringCpus
            MAYA_NC_IQ_CPU_TIER = "avxvnni-gather"
            MAYA_NC_BATCH_MAX = "2048"
            MAYA_NC_GDP_WY = "tc"
        }
    }
    "nano-s-stock" = @{
        Label = "Mistral 5 Nano 95B-A7B (Maya-S IQ2_M Stock)"
        Aliases = @("maya-s-stock")
        Dialect = "nemochonk"
        ModelPath = Join-Path $modelsRoot "NemoChonk-Nano-95B-A7B-Preview-Maya-S-IQ2_M.gguf"
        Mmproj = $mmprojPath
        ExtraArgs = @("--backend", "cuda", "--max-context", "131072", "--kv", "f16", "--drafting", "mtp+lookup", "--cpu-threads", "23", "--reserve-gb", "0.25")
        Env = @{
            MAYA_NC_CPU_LANE_CPUS = $ringCpus
            MAYA_NC_IQ_CPU_TIER = "avxvnni-gather"
            MAYA_NC_BATCH_MAX = "2048"
            MAYA_NC_GDP_WY = "tc"
        }
    }
}

$validActions = @("launch", "stop", "status", "logs", "bench", "compare", "plan", "presets", "help")
$Action = $null
$Preset = $null
$Swap = $false
$NoWait = $false
$PassArgs = [System.Collections.Generic.List[string]]::new()

$i = 0
while ($i -lt $CliArgs.Count) {
    $tok = [string]$CliArgs[$i]
    $low = $tok.ToLowerInvariant()
    if ($Action -in @("bench", "compare", "plan")) {
        $PassArgs.Add($tok)
        $i++
        continue
    }
    if ($tok -eq "--") {
        for ($j = $i + 1; $j -lt $CliArgs.Count; $j++) {
            $PassArgs.Add([string]$CliArgs[$j])
        }
        break
    }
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

function Ensure-Dirs {
    foreach ($d in @($devDataDir, (Join-Path $devDataDir "logs"), $benchOutDir)) {
        if (-not (Test-Path $d)) {
            New-Item -ItemType Directory -Path $d -Force | Out-Null
        }
    }
}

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
        model_path = $Info.ModelPath
        config = $Info.ConfigPath
        log = $errLog
        port = $port
    }
    $obj | ConvertTo-Json -Depth 4 | Set-Content -Path $stateFile
    Set-Content -Path $pidFile -Value $ProcId -Encoding ascii
}

function Resolve-MayaPreset {
    param([string]$Requested)
    $key = if ($Requested) { $Requested.Trim().ToLowerInvariant() } else { $defaultPreset }

    if ($presetCatalog.Contains($key)) {
        $entry = $presetCatalog[$key]
        return @{
            Name = $key
            Label = $entry.Label
            Dialect = $entry.Dialect
            ModelPath = $entry.ModelPath
            Mmproj = $entry.Mmproj
            ExtraArgs = $entry.ExtraArgs
            Env = $entry.Env
            ConfigPath = $null
        }
    }

    foreach ($name in $presetCatalog.Keys) {
        if ($presetCatalog[$name].Aliases -contains $key) {
            $entry = $presetCatalog[$name]
            return @{
                Name = $name
                Label = $entry.Label
                Dialect = $entry.Dialect
                ModelPath = $entry.ModelPath
                Mmproj = $entry.Mmproj
                ExtraArgs = $entry.ExtraArgs
                Env = $entry.Env
                ConfigPath = $null
            }
        }
    }

    $candidates = @(
        $Requested,
        "$Requested.json",
        "maya-$Requested.json"
    ) | Where-Object { $_ }
    $searchDirs = @((Join-Path $devDataDir "config"), (Join-Path $devDataDir "config\models"), $repo)
    foreach ($cand in $candidates) {
        if ([System.IO.Path]::IsPathRooted($cand) -and (Test-Path $cand)) {
            $short = [System.IO.Path]::GetFileNameWithoutExtension($cand) -replace '^maya-', ''
            return @{
                Name = $short
                Label = $short
                Dialect = $null
                ModelPath = $null
                Mmproj = $null
                ExtraArgs = @()
                Env = @{}
                ConfigPath = $cand
            }
        }
        foreach ($dir in $searchDirs) {
            $full = Join-Path $dir $cand
            if (Test-Path $full) {
                $short = [System.IO.Path]::GetFileNameWithoutExtension($full) -replace '^maya-', ''
                return @{
                    Name = $short
                    Label = $short
                    Dialect = $null
                    ModelPath = $null
                    Mmproj = $null
                    ExtraArgs = @()
                    Env = @{}
                    ConfigPath = $full
                }
            }
        }
    }

    throw "Unknown Maya preset '$Requested'. Run 'maya presets' to see available presets."
}

function Get-PortOwners {
    param([int]$TargetPort)
    Get-NetTCPConnection -LocalPort $TargetPort -State Listen -ErrorAction SilentlyContinue |
        Select-Object -ExpandProperty OwningProcess -Unique
}

function Get-MayaEngineProcesses {
    Get-Process -Name "maya-core","maya-*" -ErrorAction SilentlyContinue | Where-Object {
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
            $sess = Invoke-RestMethod -Method Post -Uri "http://127.0.0.1:$port/api/session" -TimeoutSec 10 -ErrorAction Stop
            $hdrs = @{}
            if ($sess.session_token) { $hdrs["X-Maya-Session"] = [string]$sess.session_token }
            if ($sess.csrf_token) { $hdrs["X-Maya-CSRF"] = [string]$sess.csrf_token }
            Invoke-RestMethod -Method Post -Uri "http://127.0.0.1:$port/models/unload" -Headers $hdrs -TimeoutSec 45 -ErrorAction Stop | Out-Null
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

function Invoke-AgentBench {
    param([string]$Subcommand, [string[]]$ForwardArgs)
    if (-not (Test-Path $pyExe)) { throw "Python venv not found: $pyExe" }
    if (-not (Test-Path $agentBench)) { throw "Upstream agent_bench.py not found: $agentBench" }
    Ensure-Dirs

    $benchArgs = [System.Collections.Generic.List[string]]::new()
    $benchArgs.Add($agentBench)
    $benchArgs.Add($Subcommand)

    if ($Subcommand -eq "run") {
        $hasUrl = $false
        $hasLabel = $false
        $hasOut = $false
        foreach ($a in $ForwardArgs) {
            if ($a -eq "--url" -or $a.StartsWith("--url=")) { $hasUrl = $true }
            if ($a -eq "--label" -or $a.StartsWith("--label=")) { $hasLabel = $true }
            if ($a -eq "--out" -or $a.StartsWith("--out=")) { $hasOut = $true }
        }
        $state = Read-MayaState
        $label = if ($state -and $state.preset) { [string]$state.preset } else { "maya-v2" }
        if (-not $hasUrl) {
            $benchArgs.Add("--url")
            $benchArgs.Add("http://127.0.0.1:$port")
        }
        if (-not $hasLabel) {
            $benchArgs.Add("--label")
            $benchArgs.Add($label)
        }
        if (-not $hasOut) {
            $stamp = Get-Date -Format "yyyyMMdd-HHmmss"
            $benchArgs.Add("--out")
            $benchArgs.Add((Join-Path $benchOutDir "$label-$stamp.json"))
        }
    }

    foreach ($a in $ForwardArgs) {
        $benchArgs.Add($a)
    }

    Push-Location $repo
    try {
        & $pyExe @benchArgs
        exit $LASTEXITCODE
    } finally {
        Pop-Location
    }
}

switch ($Action) {
    "launch" {
        if (-not (Test-Path $pyExe)) { throw "Python venv not found: $pyExe" }
        if (-not (Test-Path $coreBin)) { throw "maya-core binary not found: $coreBin" }
        Ensure-Dirs

        $info = Resolve-MayaPreset -Requested $Preset
        if ($info.ConfigPath) {
            if (-not (Test-Path $info.ConfigPath)) { throw "Config not found: $($info.ConfigPath)" }
        } else {
            if (-not (Test-Path $info.ModelPath)) { throw "Model file not found: $($info.ModelPath)" }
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
        foreach ($kv in $info.Env.GetEnumerator()) {
            Set-Item -Path ("Env:" + $kv.Key) -Value ([string]$kv.Value)
        }

        $serveArgs = [System.Collections.Generic.List[string]]::new()
        $serveArgs.Add($mayaPy)
        $serveArgs.Add("serve")
        $serveArgs.Add("--core-bin")
        $serveArgs.Add($coreBin)
        $serveArgs.Add("--allow-dev-binary")
        $serveArgs.Add("--data-dir")
        $serveArgs.Add($devDataDir)
        $serveArgs.Add("--ready-timeout")
        $serveArgs.Add("180")
        $serveArgs.Add("--port")
        $serveArgs.Add([string]$port)

        if ($info.ConfigPath) {
            $serveArgs.Add("--config")
            $serveArgs.Add($info.ConfigPath)
        } else {
            if ($info.Dialect) {
                $serveArgs.Add("--dialect")
                $serveArgs.Add($info.Dialect)
            }
            $serveArgs.Add("--model-path")
            $serveArgs.Add($info.ModelPath)
            if ($info.Mmproj -and (Test-Path $info.Mmproj)) {
                $serveArgs.Add("--mmproj")
                $serveArgs.Add($info.Mmproj)
            }
            foreach ($ea in $info.ExtraArgs) {
                $serveArgs.Add([string]$ea)
            }
        }
        foreach ($pa in $PassArgs) {
            $serveArgs.Add($pa)
        }

        $proc = Start-Process -FilePath $pyExe `
            -ArgumentList $serveArgs `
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

        Write-Host "Starting Maya v2.0.0 [$($info.Name)] ($($info.Label)) in background (PID $($proc.Id))..." -ForegroundColor Cyan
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
                if (Test-Path $errLog) { Get-Content $errLog -Tail 30 }
                if (Test-Path $outLog) { Get-Content $outLog -Tail 30 }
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
        if (Test-Path $errLog) {
            Write-Host "=== stderr ($errLog) ===" -ForegroundColor Cyan
            Get-Content $errLog -Tail 40
        }
        if (Test-Path $outLog) {
            Write-Host "=== stdout ($outLog) ===" -ForegroundColor Cyan
            Get-Content $outLog -Tail 20
        }
        if (-not (Test-Path $errLog) -and -not (Test-Path $outLog)) {
            Write-Host "No Maya logs found yet." -ForegroundColor Yellow
        }
    }
    "bench" {
        $sub = "run"
        $fwd = $PassArgs.ToArray()
        if ($fwd.Length -gt 0 -and $fwd[0] -in @("run", "plan", "compare")) {
            $sub = $fwd[0]
            $fwd = if ($fwd.Length -gt 1) { $fwd[1..($fwd.Length - 1)] } else { @() }
        }
        Invoke-AgentBench -Subcommand $sub -ForwardArgs $fwd
    }
    "compare" {
        Invoke-AgentBench -Subcommand "compare" -ForwardArgs ($PassArgs.ToArray())
    }
    "plan" {
        Invoke-AgentBench -Subcommand "plan" -ForwardArgs ($PassArgs.ToArray())
    }
    "presets" {
        $state = Read-MayaState
        $liveOwners = @(Get-PortOwners -TargetPort $port)
        $active = if ($liveOwners.Count -gt 0 -and $state -and $state.preset) { $state.preset } else { "" }
        $list = [System.Collections.Generic.List[object]]::new()

        foreach ($name in $presetCatalog.Keys) {
            $entry = $presetCatalog[$name]
            $list.Add([PSCustomObject]@{
                Active = if ($active -eq $name) { "*" } else { "" }
                Preset = $name
                Aliases = ($entry.Aliases -join ", ")
                Model = [System.IO.Path]::GetFileName($entry.ModelPath)
                Ready = if (Test-Path $entry.ModelPath) { "Yes" } else { "Missing" }
            })
        }

        foreach ($cfgDir in @((Join-Path $devDataDir "config"), (Join-Path $devDataDir "config\models"))) {
            if (Test-Path $cfgDir) {
                Get-ChildItem $cfgDir -Filter "*.json" -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -ne "settings.json" } | ForEach-Object {
                    $short = [System.IO.Path]::GetFileNameWithoutExtension($_.Name) -replace '^maya-', ''
                    $list.Add([PSCustomObject]@{
                        Active = if ($active -eq $short) { "*" } else { "" }
                        Preset = $short
                        Aliases = ""
                        Model = $_.Name
                        Ready = "Yes"
                    })
                }
            }
        }

        $list | Format-Table -AutoSize
    }
    "help" {
        @"
Usage: maya <action> [options]

Actions:
  launch [--preset <name>] [--swap] [--no-wait] [-- <extra serve args>]
                                    Start MayaEngine v2.0.0 on :8081 (default: $defaultPreset)
  stop                              Cleanly unload engine (/models/unload) and stop :8081
  status                            Show active preset, :8081 status, engine RAM, GPU
  logs                              Show recent launcher stderr/stdout logs
  presets                           List available presets and readiness
  bench [run|plan|compare] [args]   Run upstream mw00/MayaEngine tools/agent_bench.py
  compare <json...>                 Shortcut for tools/agent_bench.py compare
  plan [args]                       Shortcut for tools/agent_bench.py plan

Examples:
  maya launch --preset nano-s --swap
  maya bench --clients 1 --duration 300 --warmup 60 --label maya-v2-s
  maya bench --url http://127.0.0.1:8080 --clients 1 --duration 300 --warmup 60 --label strata-iq2xs
  maya compare C:\Users\Bob\Documents\Maya\bench\*.json
  maya stop
"@ | Write-Host
    }
}
