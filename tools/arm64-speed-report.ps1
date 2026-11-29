# Maya ARM64 speed baseline: read the model logs and write a markdown table + CSV.
#
#   powershell -File speeds_report.ps1 [-Dir <logs>] [-Md <out.md>] [-Csv <out.csv>] [-Version <txt>]
#
# Three engine dialects write speed lines, and they differ; all three are handled:
#   maya / maya-ds4 / maya-hy4 : "serve: prompt N = r reused + x read in T ms (P tok/s), G generated in T ms (D tok/s)"
#   maya-ling                  : "ling prompt: tok=N ... total=Tms (P t/s)" + "ling stat: decode X ms/tok (D t/s)"
#   maya (glm)                 : "glm prefill: N tokens in Tms (P tok/s)" + "glm stat: decode X ms/tok (D tok/s)"
#   every engine               : "[maya] done: N tokens in S s (D tok/s) (stop|cancel, ...), expert cache H% hit"
# Prefill is only counted for records that read >= -MinRead new tokens: a prompt served from the conversation cache
# reports a rate for the one token it had to read, which is not a prefill speed at all.
param(
  [string]$Dir = 'C:\Users\Demo\user-scratch\up-1184',
  [string]$Md = 'C:\Users\Demo\arm64-scratch\p1184\ARM64-benchmarks.md',
  [string]$Csv = '',
  [int]$MinRead = 512
)
$ErrorActionPreference = 'Stop'

function Fmt($v, $d = 1) { if ($null -eq $v) { 'n/a' } else { ('{0:N' + $d + '}') -f $v } }
function Med($vals) { if (-not $vals.Count) { return $null } $s = @($vals | Sort-Object); $s[[int][math]::Floor(($s.Count - 1) / 2)] }
function Q($vals, $q) { if (-not $vals.Count) { return $null } $s = @($vals | Sort-Object); $s[[int][math]::Floor(($s.Count - 1) * $q)] }
function Agg($tok, $ms) { if ($ms -gt 0) { 1000.0 * $tok / $ms } else { $null } }

$rxServe = [regex]'prompt (?<pt>\d+) tokens = (?<re>\d+) reused \+ (?<rd>\d+) read in (?<ptms>\d+) ms \((?<ps>[\d.]+) tok/s\), (?<gt>\d+) generated in (?<gtms>\d+) ms \((?<ds>[\d.]+) tok/s\)(?:; CPU lane (?<lane>[\d.]+)% of the experts)?'
$rxLingPrompt = [regex]'ling prompt: tok=(?<n>\d+) pos0=\d+ B=\d+ P=\d+ total=(?<ms>[\d.]+)ms \(compute=[\d.]+ms warm=[\d.]+ms, (?<ps>[\d.]+) t/s\)'
$rxGlmPrefill = [regex]'glm prefill: (?<n>\d+) tokens in (?<ms>[\d.]+) ms \((?<mpt>[\d.]+) ms/token, (?<ps>[\d.]+) tok/s\)'
$rxStatDecode = [regex]'stat: decode (?<mpt>[\d.]+) ms/tok \((?<ds>[\d.]+) (?:tok|t)/s\)'
$rxDone = [regex]'\] done: (?<gt>[\d,]+) tokens in (?<sec>[\d,.]+) s \((?<ds>[\d.]+) tok/s\) \((?<how>stop|cancel), cancel=(?<cancel>True|False)\)(?:, expert cache (?<hit>[\d.]+)% hit)?'
$rxCtx = @([regex]'context ([\d,]+) tokens', [regex]'ctx=(\d+)', [regex]'\((\d+) ctx\)', [regex]'"--max-context",\s*"(\d+)"')
$rxModel = [regex]'models\\([A-Za-z0-9._\-]+)'
$rxName = [regex]'"model_name":\s*"([^"]+)"'

$rows = foreach ($log in Get-ChildItem "$Dir\maya-*.log" | Where-Object { $_.Name -notmatch 'setup|mtp-calibration' }) {
  $txt = Get-Content $log.FullName -Raw
  $jsonPath = Join-Path $Dir ($log.BaseName + '.json')
  $json = if (Test-Path $jsonPath) { Get-Content $jsonPath -Raw } else { '' }
  $src = $txt + "`n" + $json

  # ---- identity: the config JSON when it is still there (model management deletes it when a model is unloaded),
  # then the model folder named in the log, then the engine's family, then the log's own name.
  $nameM = $rxName.Match($json)
  $engine = ([regex]'([a-z0-9]+) serve: prompt').Matches($txt) | Select-Object -First 1 | ForEach-Object { $_.Groups[1].Value }
  if (-not $engine) { $engine = ([regex]'([a-z0-9\-]+)\.exe').Match($json).Groups[1].Value }
  if (-not $engine) {   # no config left (model management deletes it) and no serve line: the record dialect says it
    foreach ($d in 'glm', 'ling', 'ds4', 'hy4') {
      if ($txt -match "(?m)^\s*$d (?:stat|prompt|prefill):") { $engine = if ($d -eq 'glm') { 'maya' } else { "maya-$d" }; break }
    }
  }
  $files = @($rxModel.Matches($src) | ForEach-Object { $_.Groups[1].Value } |
             Where-Object { $_ -notmatch 'refusal|mmproj|dspark|calibration|\.bin$|tokenizer' } | Select-Object -Unique -First 2)
  $quant = ([regex]'"quant":\s*"([^"]+)"').Match($json).Groups[1].Value
  $fam = @{ ds4 = 'deepseek-v41-flash'; hy4 = 'hy4-flash'; 'maya-ik2' = 'inkling-2-mini'
            'maya-ling' = 'ling-3.2-air'; maya = 'glm-5.3-flash' }
  $model = if ($nameM.Success) { $nameM.Groups[1].Value }
           elseif ($fam.ContainsKey($engine)) { $fam[$engine] }
           elseif ($files.Count) { $files[0] }
           else { $log.BaseName -replace '^maya-', '' }
  $label = if ($quant) { $quant } elseif ($files.Count) { ($files -join '; ') } else { $log.BaseName -replace '^maya-', '' }
  $ctxs = @()
  foreach ($rx in $rxCtx) { $ctxs += @($rx.Matches($src) | ForEach-Object { [int]($_.Groups[1].Value -replace ',', '') }) }
  $ctxs = @($ctxs | Sort-Object -Unique)

  # ---- records
  $serve = @($rxServe.Matches($txt)); $done = @($rxDone.Matches($txt))
  $pTok = 0.0; $pMs = 0.0; $pRates = @(); $pSkipped = 0
  foreach ($m in $serve) {
    $n = [int]$m.Groups['rd'].Value; $ms = [double]$m.Groups['ptms'].Value; $ps = [double]$m.Groups['ps'].Value
    if ($n -ge $MinRead) { $pTok += $n; $pMs += $ms; $pRates += $ps } elseif ($n -gt 0) { $pSkipped++ }
  }
  foreach ($m in $rxLingPrompt.Matches($txt)) {
    $n = [int]$m.Groups['n'].Value; $ms = [double]$m.Groups['ms'].Value; $ps = [double]$m.Groups['ps'].Value
    if ($n -ge $MinRead) { $pTok += $n; $pMs += $ms; $pRates += $ps } elseif ($n -gt 0) { $pSkipped++ }
  }
  foreach ($m in $rxGlmPrefill.Matches($txt)) {
    $n = [int]$m.Groups['n'].Value; $ms = [double]$m.Groups['ms'].Value; $ps = [double]$m.Groups['ps'].Value
    if ($n -ge $MinRead) { $pTok += $n; $pMs += $ms; $pRates += $ps } elseif ($n -gt 0) { $pSkipped++ }
  }
  $engDec = @($rxStatDecode.Matches($txt) | ForEach-Object { [double]$_.Groups['ds'].Value })

  $stopTok = 0.0; $stopSec = 0.0; $rates = @(); $cancels = 0; $hits = @(); $lanes = @()
  foreach ($m in $serve) { $lanes += [double]$m.Groups['lane'].Value }
  foreach ($m in $done) {
    $g = [int]($m.Groups['gt'].Value -replace ',', ''); $sec = [double]($m.Groups['sec'].Value -replace ',', '')
    if ($m.Groups['cancel'].Value -eq 'True' -or $g -eq 0) { $cancels++; continue }
    $stopTok += $g; $stopSec += $sec; $rates += [double]$m.Groups['ds'].Value
    if ($m.Groups['hit'].Success) { $hits += [double]$m.Groups['hit'].Value }
  }

  [pscustomobject]@{
    Model      = $model
    File       = ($files -join '; ')
    Quant      = $label
    Engine     = $engine
    Ctx        = if ($ctxs.Count) { ($ctxs | ForEach-Object { $_.ToString() }) -join ' / ' } else { 'not logged' }
    Requests   = $rates.Count
    Cancelled  = $cancels
    Tokens     = [int]$stopTok
    Minutes    = [math]::Round($stopSec / 60.0, 1)
    DecodeAvg  = Agg $stopTok ($stopSec * 1000)
    DecodeMed  = Med $rates
    DecodeP10  = Q $rates 0.10
    DecodeBest = if ($rates.Count) { ($rates | Measure-Object -Maximum).Maximum } else { $null }
    EngDecMed  = Med $engDec
    PrefillAvg = Agg $pTok $pMs
    PrefillMed = Med $pRates
    PFRuns     = $pRates.Count
    PFSkipped  = $pSkipped
    CacheHit   = Med $hits
    LaneAvg    = if ($lanes.Count) { ($lanes | Measure-Object -Average).Average } else { $null }
    First      = $log.LastWriteTime
    Log        = $log.Name
  }
}
$all = @($rows | Sort-Object Model)
# a log whose every request was cancelled or produced nothing has no speed in it: named under the table, not in it
$rows = @($all | Where-Object { $_.Requests -gt 0 })
$empty = @($all | Where-Object { $_.Requests -eq 0 })
if ($Csv) { $rows | Export-Csv -NoTypeInformation $Csv }

$ver = if (Test-Path (Join-Path $Dir 'VERSION')) { (Get-Content (Join-Path $Dir 'VERSION') -Raw).Trim() } else { '?' }
$sb = [System.Text.StringBuilder]::new()
[void]$sb.AppendLine("# Project Maya v$ver on Windows on ARM: measured speeds")
[void]$sb.AppendLine("")
[void]$sb.AppendLine("Machine: HP OmniBook X, Windows 11 ARM64, NVIDIA RTX Spark N1X (6144-core Blackwell, 96 GB unified), CUDA 13.5 ARM64.")
[void]$sb.AppendLine("Every engine compiled from untouched source on this PC (`setup.py` step 2, clang-cl for the CPU backend).")
[void]$sb.AppendLine("Numbers are read out of the model logs the server writes, with no bench harness between the request and the model.")
[void]$sb.AppendLine("")
[void]$sb.AppendLine("| model | quant | engine | context | requests | tokens | minutes | **decode avg** | median | 10th pct | best | decode (engine) | **prefill avg** | median | prefill runs | expert cache |")
[void]$sb.AppendLine("|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|")
foreach ($r in $rows) {
  $da = Fmt $r.DecodeAvg; $dm = Fmt $r.DecodeMed; $dp = Fmt $r.DecodeP10; $db = Fmt $r.DecodeBest; $de = Fmt $r.EngDecMed 2
  $pa = Fmt $r.PrefillAvg; $pm = Fmt $r.PrefillMed; $ch = Fmt $r.CacheHit
  $tk = ('{0:N0}' -f [int]$r.Tokens)
  [void]$sb.AppendLine("| $($r.Model) | $($r.Quant) | $($r.Engine) | $($r.Ctx) | $($r.Requests) | $tk | $($r.Minutes) | **$da** | $dm | $dp | $db | $de | **$pa** | $pm | $($r.PFRuns) | $ch |")
}
[void]$sb.AppendLine("")
[void]$sb.AppendLine("Each row is one log the server wrote in the run folder: " +
  (($rows | ForEach-Object { "``$($_.Model)`` from ``$($_.Log)``" }) -join ', ') + '.')
[void]$sb.AppendLine("")
[void]$sb.AppendLine("## How each number is made")
[void]$sb.AppendLine("")
[void]$sb.AppendLine("- **decode avg** - generated tokens divided by generation seconds over every completed request, so a long request counts for what it ran. Cancelled requests and ones that produced nothing are left out.")
[void]$sb.AppendLine("- **median / 10th pct / best** - over the per-request rates the server itself printed, so these say how steady it was rather than how much it did.")
[void]$sb.AppendLine("- **decode (engine)** - the engine's own `stat: decode` line where it writes one (GLM, Ling); it is the decode loop alone, without the server's framing.")
[void]$sb.AppendLine("- **prefill avg** - new prompt tokens divided by prompt seconds, counting only records that read $MinRead or more new tokens. A prompt served from the conversation cache reports a rate for the one token it had to read, and that is not a prefill speed.")
[void]$sb.AppendLine("- **prefill runs / skipped** - how many records cleared that bar and how many were too small to mean anything.")
[void]$sb.AppendLine("- **expert cache** - the hit rate the server reports on the line it ends a request with.")
[void]$sb.AppendLine("")
[void]$sb.AppendLine("## What these numbers are not")
[void]$sb.AppendLine("")
[void]$sb.AppendLine("- Not a sweep. Each model was run by hand for a while, so request counts are uneven and the contexts differ per model.")
[void]$sb.AppendLine("- Models were loaded and unloaded in one server; a run started while another model's weights still held VRAM runs slower than one on its own, and the logs show those overlaps.")
[void]$sb.AppendLine("- Prefill at a small prompt is dominated by fixed costs, which is why the small records are excluded rather than averaged in.")
foreach ($r in $empty) {
  [void]$sb.AppendLine("- ``$($r.Log)``: left out of the table - all $($r.Cancelled) of its requests were cancelled or produced no tokens, so it holds no speed to report.")
}
foreach ($r in $rows) {
  if ($r.PFRuns -eq 0) { [void]$sb.AppendLine("- ``$($r.Log)``: this engine logs no per-request prefill rate, so prefill is not reported for it.") }
  if ($r.Cancelled -gt 0) { [void]$sb.AppendLine("- ``$($r.Log)``: $($r.Cancelled) request(s) were cancelled or produced nothing and are excluded.") }
}
[System.IO.File]::WriteAllText($Md, $sb.ToString(), (New-Object System.Text.UTF8Encoding($false)))
"model  : $($rows.Count) logs -> $Md"
$rows | Format-Table Model,Engine,Ctx,Requests,Tokens,DecodeAvg,DecodeMed,PrefillAvg,PFRuns -AutoSize | Out-String -Width 200
