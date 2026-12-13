# Maya ARM64 speed baseline: read the model logs and write a markdown table + CSV.
#
#   powershell -File speeds_report.ps1 [-Dir <logs>] [-Md <out.md>] [-Csv <out.csv>] [-Version <txt>]
#
# Engine dialects write speed lines, and they differ; all are handled:
#   maya / maya-ds4 / maya-hy4 / maya-mm3 : "serve: prompt N = r reused + x read in T ms (P tok/s), G generated in T ms (D tok/s)"
#   maya-qwen4moe                : "qwen4moe serve: prompt N tokens (R reused) in T ms, P tok/s; decode G in T ms, D tok/s"
#   maya-ling                    : "ling prompt: tok=N ... total=Tms (P t/s)" + "ling stat: decode X ms/tok (D t/s)"
#   maya (glm)                     : "glm prefill: N tokens in Tms (P tok/s)" + "glm stat: decode X ms/tok (D tok/s)"
#   every engine                   : "[maya] done: N tokens in S s (D tok/s) (stop|cancel|error, ...), expert cache H% hit"
#   maya-ik2 (no prefill rate)     : "[maya] reading the prompt: 8,192 of 16,885 tokens, 6 s so far" - the furthest line
#                                before the answer starts is the read; quantized to the print interval, so it is a
#                                coarser number than the engines that time the read themselves.
# -Dir takes several run folders, and every row carries the version its folder was running: numbers from two
# releases sit side by side without pretending to be one measurement.
# Prefill is only counted for records that read >= -MinRead new tokens: a prompt served from the conversation cache
# reports a rate for the one token it had to read, which is not a prefill speed at all.
param(
  [string[]]$Dir = @('C:\Users\Demo\user-scratch\up-1184'),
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
#   maya-qwen4moe          : "qwen4moe serve: prompt N tokens (R reused) in T ms, P tok/s; decode G tokens in T ms,
#                            D tok/s; <how stopped>; drafts A of B accepted" - one line for both halves, with the
#                            reused part named rather than subtracted, so what it read is N - R.
$rxQ4Serve = [regex]'qwen4moe serve: prompt (?<pt>\d+) tokens \((?<re>\d+) reused\) in (?<ptms>[\d.]+) ms, (?<ps>[\d.]+) tok/s; decode (?<gt>\d+) tokens in (?<gtms>[\d.]+) ms, (?<ds>[\d.]+) tok/s'
$rxStatDecode = [regex]'stat: decode (?<mpt>[\d.]+) ms/tok \((?<ds>[\d.]+) (?:tok|t)/s\)'
$rxDone = [regex]'\] done: (?<gt>[\d,]+) tokens in (?<sec>[\d,.]+) s \((?<ds>[\d.]+) tok/s\) \((?<how>stop|cancel), cancel=(?<cancel>True|False)\)(?:, expert cache (?<hit>[\d.]+)% hit)?'
$rxCtx = @([regex]'context ([\d,]+) tokens', [regex]'ctx=(\d+)', [regex]'\((\d+) ctx\)', [regex]'"--max-context",\s*"(\d+)"')
$rxModel = [regex]'models\\([A-Za-z0-9._\-]+)'
$rxName = [regex]'"model_name":\s*"([^"]+)"'
$rxProgress = [regex]'\] reading the prompt: (?<n>[\d,]+)(?: of (?<tot>[\d,]+))? tokens, (?<sec>[\d,.]+) s so far'
$rxEndOfRequest = [regex]'\] done: .{0,80}?\((?<how>stop|cancel|error), cancel='

# The log split into one stretch per request, each ending at the line the server ends it with.  A request that
# ended in error is a stretch too, which is the point: its partial work stays out of the other requests' numbers.
function Split-Requests([string]$t) {
  $out = @(); $from = 0
  foreach ($m in $rxEndOfRequest.Matches($t)) {
    $out += [pscustomobject]@{ from = $from; to = $m.Index; how = $m.Groups['how'].Value }
    $from = $m.Index + $m.Length
  }
  $out += [pscustomobject]@{ from = $from; to = $t.Length; how = 'stop' }   # past the last line: still running
  return $out
}

$rows = foreach ($d in $Dir) {
  $ver = if (Test-Path (Join-Path $d 'VERSION')) { (Get-Content (Join-Path $d 'VERSION') -Raw).Trim() } else { '?' }
 foreach ($log in Get-ChildItem "$d\maya-*.log" | Where-Object { $_.Name -notmatch 'setup|mtp-calibration' }) {
  $txt = Get-Content $log.FullName -Raw     # a 0-byte log - Maya makes the file before the engine writes a line, and
  if ($null -eq $txt -or $txt.Trim() -eq '') {   #  a run that died at once leaves one behind - is $null, not '', and
    Write-Warning "$($log.Name): nothing in it, skipped"; continue }   #  nothing downstream can be asked of it
  $jsonPath = Join-Path $d ($log.BaseName + '.json')
  $json = if (Test-Path $jsonPath) { Get-Content $jsonPath -Raw } else { '' }
  $src = $txt + "`n" + $json

  # ---- identity: the config JSON when it is still there (model management deletes it when a model is unloaded),
  # then the model folder named in the log, then the engine's family, then the log's own name.
  $nameM = $rxName.Match($json)
  $engine = ([regex]'([a-z0-9]+) serve: prompt').Matches($txt) | Select-Object -First 1 | ForEach-Object { $_.Groups[1].Value }
  if (-not $engine) { $engine = ([regex]'([a-z0-9\-]+)\.exe').Match($json).Groups[1].Value }
  if (-not $engine) {   # no config left (model management deletes it) and no serve line: the record dialect says it
    foreach ($rec in 'glm', 'ling', 'ds4', 'hy4') {   # ($rec, not $d: $d is the run folder the outer loop is walking,
      if ($txt -match "(?m)^\s*$rec (?:stat|prompt|prefill):") { $engine = if ($rec -eq 'glm') { 'maya' } else { "maya-$rec" }; break }   #  and taking it over here silently repoints that loop)
    }
  }
  $files = @($rxModel.Matches($src) | ForEach-Object { $_.Groups[1].Value } |
             Where-Object { $_ -notmatch 'refusal|mmproj|dspark|calibration|\.bin$|tokenizer' } | Select-Object -Unique -First 2)
  $quant = ([regex]'"quant":\s*"([^"]+)"').Match($json).Groups[1].Value
  $fam = @{ ds4 = 'deepseek-v41-flash'; hy4 = 'hy4-flash'; 'maya-ik2' = 'inkling-2-mini'
            'maya-ling' = 'ling-3.2-air'; maya = 'glm-5.3-flash'
            qwen4moe = 'qwen4-35b-a3b'; mm3 = 'minimax-m3.1-flash' }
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
  foreach ($m in $rxQ4Serve.Matches($txt)) {   # qwen4moe names the reused part instead of subtracting it, and the
    $n = [int]$m.Groups['pt'].Value - [int]$m.Groups['re'].Value    # MinRead rule has to be applied to what it
    $ms = [double]$m.Groups['ptms'].Value; $ps = [double]$m.Groups['ps'].Value   # actually read, not to the prompt
    if ($n -ge $MinRead) { $pTok += $n; $pMs += $ms; $pRates += $ps } elseif ($n -gt 0) { $pSkipped++ }
  }
  # ---- the server's own prompt-read progress, used ONLY for an engine that prints no prefill rate of its own
  # (maya-ik2).  Its clock counts the whole prompt, not the new tokens, so a cache-served prompt reads fast: the
  # engines that time the read themselves are never asked, and their records stand.
  $qTok = 0.0; $qMs = 0.0; $qRates = @(); $progressOnly = $false
  foreach ($b in (Split-Requests $txt)) {
    if ($b.how -ne 'stop') { continue }
    $pk = @($rxProgress.Matches($txt.Substring($b.from, $b.to - $b.from)) | ForEach-Object {
             [pscustomobject]@{ n = [int]($_.Groups['n'].Value -replace ',', ''); sec = [double]$_.Groups['sec'].Value } })
    if (-not $pk.Count) { continue }
    $top = @($pk | Sort-Object n)[-1]
    if ($top.n -ge $MinRead -and $top.sec -gt 0) {
      $qTok += $top.n; $qMs += $top.sec * 1000; $qRates += [math]::Round($top.n / $top.sec, 1)   # (the clock is in seconds)
    }
  }
  if ($pRates.Count -eq 0 -and $qRates.Count -gt 0) {   # nothing else said: the progress clock is all there is
    $pTok = $qTok; $pMs = $qMs; $pRates = $qRates; $progressOnly = $true
  }
  $engDec = @($rxStatDecode.Matches($txt) | ForEach-Object { [double]$_.Groups['ds'].Value })
  $engDec += @($rxQ4Serve.Matches($txt) | ForEach-Object { [double]$_.Groups['ds'].Value })  # qwen4moe names its own

  $stopTok = 0.0; $stopSec = 0.0; $genSec = 0.0; $rates = @(); $cancels = 0; $hits = @(); $lanes = @()
  foreach ($m in $serve) { $lanes += [double]$m.Groups['lane'].Value }
  foreach ($m in $done) {
    $g = [int]($m.Groups['gt'].Value -replace ',', ''); $sec = [double]($m.Groups['sec'].Value -replace ',', '')
    if ($m.Groups['cancel'].Value -eq 'True' -or $g -eq 0) { $cancels++; continue }
    # The `done` line's seconds are the whole request - the prompt read is in them - while its own tok/s is
    # generation only.  Dividing tokens by those seconds charges generation with prefill, so a long prompt reads
    # as a slow model: 11,486 tokens in 442 s is 26.0 that way and 28.2 as the engine says it was.  Generation
    # seconds are taken back off the rate the engine printed, and the average is built from those.
    $r = [double]$m.Groups['ds'].Value
    $stopTok += $g; $stopSec += $sec; $rates += $r
    if ($r -gt 0) { $genSec += $g / $r }
    if ($m.Groups['hit'].Success) { $hits += [double]$m.Groups['hit'].Value }
  }
  if ($genSec -le 0) { $genSec = $stopSec }   # nothing printed a rate: wall clock is the only clock there is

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
    DecodeAvg  = Agg $stopTok ($genSec * 1000)
    DecodeMed  = Med $rates
    DecodeP10  = Q $rates 0.10
    DecodeBest = if ($rates.Count) { ($rates | Measure-Object -Maximum).Maximum } else { $null }
    EngDecMed  = Med $engDec
    PrefillAvg = Agg $pTok $pMs
    PrefillMed = Med $pRates
    PFRuns     = $pRates.Count
    PFSkipped  = $pSkipped
    FromProgress = $progressOnly
    CacheHit   = Med $hits
    LaneAvg    = if ($lanes.Count) { ($lanes | Measure-Object -Average).Average } else { $null }
    First      = $log.LastWriteTime
    Log        = $log.Name
    Version    = $ver
  }
 }   # (one run folder)
}
$all = @($rows | Sort-Object Model)
# a log whose every request was cancelled or produced nothing has no speed in it: named under the table, not in it
$rows = @($all | Where-Object { $_.Requests -gt 0 })
$empty = @($all | Where-Object { $_.Requests -eq 0 })
if ($Csv) { $rows | Export-Csv -NoTypeInformation $Csv }

$vers = @($rows | ForEach-Object { $_.Version } | Sort-Object -Unique)
$ver = $vers -join ' / '
$sb = [System.Text.StringBuilder]::new()
[void]$sb.AppendLine("# Project Maya v$ver on Windows on ARM: measured speeds")
[void]$sb.AppendLine("")
[void]$sb.AppendLine("Machine: HP OmniBook X, Windows 11 ARM64, NVIDIA RTX Spark (N1X): 20-core Grace CPU (ARMv9.2, 10x Cortex-X925 + 10x Cortex-A725, 1.7 GHz base / 4 GHz boost, 16 MB L3 + 16 MB L4, 45 W configurable to 80 W), Blackwell GPU, 6,144 CUDA cores (741 MHz base / 2,346 MHz boost, fifth-generation tensor cores), 128 GB unified LPDDR5X on a 256-bit bus at 300.8 GB/s, and a 55 TOPS NPU that is left alone (it reports no CUDA compute capability). CUDA 13.5 ARM64.")
[void]$sb.AppendLine("Every engine compiled from untouched source on this PC (`setup.py` step 2, clang-cl for the CPU backend).")
[void]$sb.AppendLine("Numbers are read out of the model logs the server writes, with no bench harness between the request and the model.")
[void]$sb.AppendLine("")
[void]$sb.AppendLine("| model | quant | maya | engine | context | requests | tokens | minutes | **decode avg** | median | 10th pct | best | decode (engine) | **prefill avg** | median | prefill runs | expert cache |")
[void]$sb.AppendLine("|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|")
foreach ($r in $rows) {
  $da = Fmt $r.DecodeAvg; $dm = Fmt $r.DecodeMed; $dp = Fmt $r.DecodeP10; $db = Fmt $r.DecodeBest; $de = Fmt $r.EngDecMed 2
  $pa = Fmt $r.PrefillAvg; $pm = Fmt $r.PrefillMed; $ch = Fmt $r.CacheHit
  $tk = ('{0:N0}' -f [int]$r.Tokens)
  [void]$sb.AppendLine("| $($r.Model) | $($r.Quant) | $($r.Version) | $($r.Engine) | $($r.Ctx) | $($r.Requests) | $tk | $($r.Minutes) | **$da** | $dm | $dp | $db | $de | **$pa** | $pm | $($r.PFRuns) | $ch |")
}
[void]$sb.AppendLine("")
[void]$sb.AppendLine("Each row is one log the server wrote in a run folder: " +
  (($rows | ForEach-Object { "``$($_.Model)`` v$($_.Version) from ``$($_.Log)``" }) -join ', ') + '.')
[void]$sb.AppendLine("")
[void]$sb.AppendLine("## How each number is made")
[void]$sb.AppendLine("")
[void]$sb.AppendLine("- **decode avg** - generated tokens divided by generation seconds over every completed request, so a long request counts for what it ran. Cancelled requests and ones that produced nothing are left out. Generation seconds are taken from the rate each request printed, because the seconds printed on the `done` line are the whole request, prompt read included: dividing by those charges generation with prefill and reads a long prompt as a slower model.")
[void]$sb.AppendLine("- **minutes** - the wall clock the completed requests took, prompt read included, so it runs longer than tokens divided by decode avg would suggest.")
[void]$sb.AppendLine("- **median / 10th pct / best** - over the per-request rates the server itself printed, so these say how steady it was rather than how much it did.")
[void]$sb.AppendLine("- **decode (engine)** - the engine's own `stat: decode` line where it writes one (GLM, Ling); it is the decode loop alone, without the server's framing.")
[void]$sb.AppendLine("- **prefill avg** - new prompt tokens divided by prompt seconds, counting only records that read $MinRead or more new tokens. A prompt served from the conversation cache reports a rate for the one token it had to read, and that is not a prefill speed.")
[void]$sb.AppendLine("- **prefill from progress lines** - maya-ik2 prints no prefill rate, so its read is taken from the server's own `reading the prompt: 8,192 of 16,885 tokens, 6 s so far` lines, at the furthest point the answer starts. That clock includes tokenizing and is printed at intervals, so an ik2 prefill number is coarser than the engines that time the read themselves; failed requests are left out, not just cancelled ones.")
[void]$sb.AppendLine("- **prefill runs / skipped** - how many records cleared that bar and how many were too small to mean anything.")
[void]$sb.AppendLine("- **expert cache** - the hit rate the server reports on the line it ends a request with.")
[void]$sb.AppendLine("")
[void]$sb.AppendLine("## What these numbers are not")
[void]$sb.AppendLine("")
[void]$sb.AppendLine("- Not a sweep. Each model was run by hand for a while, so request counts are uneven and the contexts differ per model.")
[void]$sb.AppendLine("- Models were loaded and unloaded in one server; a run started while another model's weights still held VRAM runs slower than one on its own, and the logs show those overlaps.")
[void]$sb.AppendLine("- Prefill at a small prompt is dominated by fixed costs, which is why the small records are excluded rather than averaged in.")
foreach ($r in $empty) {
  [void]$sb.AppendLine("- ``$($r.Log)`` (v$($r.Version)): left out of the table - no completed request in it. $($r.Cancelled) request(s) were cancelled or produced nothing; a model that was loaded and stopped without being asked anything leaves a log like this too.")
}
foreach ($r in $rows) {
  if ($r.PFRuns -eq 0) { [void]$sb.AppendLine("- ``$($r.Log)`` (v$($r.Version)): this engine logs no per-request prefill rate, so prefill is not reported for it.") }
  elseif ($r.FromProgress) {
    [void]$sb.AppendLine("- ``$($r.Log)`` (v$($r.Version)): its prefill comes from the server's progress clock, which counts the whole prompt rather than the new tokens, so a multi-turn prompt that was mostly in the conversation cache reads faster than the weights allow. The figure is an upper bound; the long cold prompts in the log are the ones it is fair to quote.")
  }
  if ($r.Cancelled -gt 0) { [void]$sb.AppendLine("- ``$($r.Log)`` (v$($r.Version)): $($r.Cancelled) request(s) were cancelled or produced nothing and are excluded.") }
}
[System.IO.File]::WriteAllText($Md, $sb.ToString(), (New-Object System.Text.UTF8Encoding($false)))
"model  : $($rows.Count) logs -> $Md"
$rows | Format-Table Model,Engine,Ctx,Requests,Tokens,DecodeAvg,DecodeMed,PrefillAvg,PFRuns -AutoSize | Out-String -Width 200
