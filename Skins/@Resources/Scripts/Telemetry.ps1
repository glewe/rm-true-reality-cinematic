# TRUE REALITY // CINEMATIC HUD SUITE - telemetry bridge
# Samples what Rainmeter cannot read natively and writes KEY=VALUE lines to
# a cache file that the skins parse with WebParser.  Single instance (mutex);
# exits by itself when Rainmeter closes or no suite module is active.
param(
  [string]$Out,
  [string]$Settings,
  [int]$Interval = 4,
  [int]$Gpu = 1
)
$ErrorActionPreference = 'SilentlyContinue'
$created = $false
$mutex = New-Object System.Threading.Mutex($true, 'Local\TR_CINEMATIC_TELEMETRY', [ref]$created)
if (-not $created) { exit }
if ($Interval -lt 2) { $Interval = 2 }
$inv = [Globalization.CultureInfo]::InvariantCulture
$utf8 = New-Object System.Text.UTF8Encoding($false)

function F([double]$v, [string]$fmt = '0.0') { $v.ToString($fmt, $inv) }

# ---------------------------------------------------------- static facts
$os = (Get-CimInstance Win32_OperatingSystem).Caption -replace '^Microsoft\s+', ''
$vc = @(Get-CimInstance Win32_VideoController | ForEach-Object { $_.Name })
$board = Get-CimInstance Win32_BaseBoard
$boardTxt = ("{0} {1}" -f $board.Manufacturer, $board.Product).Trim()
$design = 0
$bs = Get-CimInstance -Namespace root/wmi -ClassName BatteryStaticData
if ($bs) { $design = [double]($bs | Select-Object -First 1).DesignedCapacity / 1000 }
$smi = (Get-Command nvidia-smi -ErrorAction SilentlyContinue).Source

$lastCheck = [DateTime]::MinValue
$gpuLine = @('', '', '', '', '', '', '', '')
$gpuTick = 0

while ($true) {
  # ------------------------------------------------ lifecycle
  if (((Get-Date) - $lastCheck).TotalSeconds -ge 10) {
    $lastCheck = Get-Date
    if (-not (Get-Process Rainmeter -ErrorAction SilentlyContinue)) { break }
    if ($Settings -and (Test-Path $Settings)) {
      $ini = [IO.File]::ReadAllText($Settings)
      if ($ini -notmatch '(?m)^\[True Reality Cinematic Wide\\[^\]]+\]\s*\r?\nActive=1') { break }
    }
  }

  # ------------------------------------------------ thermal zone (deg C)
  $t = 0
  foreach ($z in @(Get-CimInstance Win32_PerfFormattedData_Counters_ThermalZoneInformation)) {
    $c = ([double]$z.HighPrecisionTemperature / 10) - 273.15
    if ($c -gt $t -and $c -lt 150) { $t = $c }
  }

  # ------------------------------------------------ battery
  $rate = 0; $volt = 0; $cap = 0; $full = 0
  $b = Get-CimInstance -Namespace root/wmi -ClassName BatteryStatus | Select-Object -First 1
  if ($b) {
    $volt = [double]$b.Voltage / 1000
    $cap = [double]$b.RemainingCapacity / 1000
    if ($b.ChargeRate -gt 0) { $rate = [double]$b.ChargeRate / 1000 }
    elseif ($b.DischargeRate -gt 0) { $rate = - [double]$b.DischargeRate / 1000 }
    $fc = Get-CimInstance -Namespace root/wmi -ClassName BatteryFullChargedCapacity | Select-Object -First 1
    if ($fc) { $full = [double]$fc.FullChargedCapacity / 1000 }
  }

  # ------------------------------------------------ kernel statistics
  $sys = Get-CimInstance Win32_PerfFormattedData_PerfOS_System

  # ------------------------------------------------ NVIDIA (every 2nd pass)
  if ($Gpu -eq 1 -and $smi) {
    if ($gpuTick % 2 -eq 0) {
      $r = & $smi --query-gpu=name,temperature.gpu,utilization.gpu,power.draw,clocks.gr,memory.used,memory.total,pstate --format=csv,noheader,nounits 2>$null
      if ($r) { $gpuLine = @(($r | Select-Object -First 1).Split(',') | ForEach-Object { $_.Trim() }) }
    }
    $gpuTick++
  }
  $gname = if ($gpuLine[0]) { $gpuLine[0] } elseif ($vc.Count) { $vc[-1] } else { 'GPU' }
  $ig = ($vc | Where-Object { $_ -ne $gname } | Select-Object -First 1)

  $lines = @(
    "TS=$([DateTimeOffset]::Now.ToUnixTimeSeconds())",
    "CPUTEMP=$(F $t)",
    "GPUNAME=$gname",
    "GPUTEMP=$(if ($gpuLine[1] -match '^[\d.]+$') { F ([double]$gpuLine[1]) '0' } else { '0' })",
    "GPUUTIL=$(if ($gpuLine[2]) { $gpuLine[2] } else { '0' })",
    "GPUPOWER=$(if ($gpuLine[3] -match '^[\d.]+$') { F ([double]$gpuLine[3]) '0.0' } else { '0' })",
    "GPUCLOCK=$(if ($gpuLine[4]) { $gpuLine[4] } else { '0' })",
    "GPUMEMUSED=$(if ($gpuLine[5]) { $gpuLine[5] } else { '0' })",
    "GPUMEMTOTAL=$(if ($gpuLine[6]) { $gpuLine[6] } else { '0' })",
    "GPUPSTATE=$(if ($gpuLine[7]) { $gpuLine[7] } else { '--' })",
    "BATRATE=$(F $rate '0.00')",
    "BATVOLT=$(F $volt '0.00')",
    "BATCAP=$(F $cap '0.0')",
    "BATFULL=$(F $full '0.0')",
    "BATDESIGN=$(F $design '0.0')",
    "PROCS=$($sys.Processes)",
    "THREADS=$($sys.Threads)",
    "CTXSW=$($sys.ContextSwitchesPersec)",
    "SYSCALLS=$($sys.SystemCallsPersec)",
    "QUEUE=$($sys.ProcessorQueueLength)",
    "OSNAME=$os",
    "IGPU=$(if ($ig) { $ig } else { '--' })",
    "BOARD=$boardTxt",
    "END=1"
  )
  $tmp = "$Out.tmp"
  [IO.File]::WriteAllText($tmp, ($lines -join "`n") + "`n", $utf8)
  Move-Item -LiteralPath $tmp -Destination $Out -Force
  Start-Sleep -Seconds $Interval
}
$mutex.ReleaseMutex()
