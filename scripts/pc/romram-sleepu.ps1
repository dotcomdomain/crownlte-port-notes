param(
  [int]$TimeoutSec = 420,
  [string]$Adb = 'C:\Users\Patrick\tools\platform-tools\adb.exe',
  [string]$HostMac = '02-43-52-4E-39-48',   # NCM host_addr set by the ROM-RAM PID1 (ADB=1 builds)
  [int]$Port = 5555,
  [int]$AfterBootSec = 5,
  [string]$Log = ''
)
# int16 unattended sleep test (pack int16-sleepu), PC side. Run it in a second
# window right after starting run-trial.sh. It:
#  1. finds the phone's USB NCM adapter and `adb connect`s adbd (as romram-adb.ps1);
#  2. waits for sys.boot_completed=1, then AfterBootSec more;
#  3. logs the power state, turns "stay awake while charging" off if it is on
#     (the trial's /data is a RAM tmpfs: nothing persists);
#  4. sends KEYCODE_SLEEP (223: screen off, never on) as the non-root adb shell
#     and checks mWakefulness; only if still Awake it sends KEYCODE_POWER once;
#  5. `adb disconnect`s, so run-trial.sh's later adb commands see one device.
# From then on the kernel's trial plan runs by itself: Android suspends, the
# S-RTC alarms wake it. The USB link drops while the phone sleeps: that is
# expected; romram-capture.ps1 reopens the COM port by itself.
# Never opens a COM port; never changes a Windows setting.
$ErrorActionPreference = 'Stop'
$sw = [System.Diagnostics.Stopwatch]::StartNew()
if (-not $Log) { $Log = Join-Path $PSScriptRoot ('sleepu-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.log') }
function Log([string]$s) {
  $line = "[{0,6:N1}s {1}] {2}" -f $sw.Elapsed.TotalSeconds, (Get-Date -Format 'HH:mm:ss'), $s
  Write-Output $line
  Add-Content -Path $Log -Value $line -Encoding ascii
}

function Find-Adapter {
  $a = @(Get-NetAdapter -IncludeHidden -ErrorAction SilentlyContinue | Where-Object { $_.MacAddress -eq $HostMac })
  if (-not $a) {
    $a = @(Get-NetAdapter -IncludeHidden -ErrorAction SilentlyContinue | Where-Object { $_.InterfaceDescription -like '*UsbNcm*' })
  }
  if ($a) { return $a[0] } else { return $null }
}

function Test-Tcp([string]$ip, [int]$port) {
  $c = $null
  try {
    $addr = [System.Net.IPAddress]::Parse($ip)
    $c = New-Object System.Net.Sockets.TcpClient($addr.AddressFamily)
    $t = $c.ConnectAsync($addr, $port)
    return ($t.Wait(2000) -and $c.Connected)
  } catch { return $false } finally { if ($c) { $c.Close() } }
}

# PS 5.1: native stderr under 'Stop' would throw NativeCommandError; collect it instead.
function A([string[]]$a) { $ErrorActionPreference = 'Continue'; $o = & $Adb @a 2>&1 | Out-String; return $o.Trim() }

Log "sleepu helper start (timeout ${TimeoutSec}s); log $Log"
$lastState = ''; $target = $null
while ($sw.Elapsed.TotalSeconds -lt $TimeoutSec -and -not $target) {
  $ad = Find-Adapter
  if (-not $ad) { $state = 'no NCM adapter yet' }
  else {
    $v4 = @(Get-NetIPAddress -InterfaceIndex $ad.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue | ForEach-Object IPAddress) -join ','
    $state = "adapter ifIndex=$($ad.ifIndex) status=$($ad.Status) ipv4=$v4"
    if ($ad.Status -eq 'Up') {
      $cands = @("fe80::1%$($ad.ifIndex)")
      if ($v4 -like '169.254.*') { $cands += '169.254.42.1' }
      foreach ($ip in $cands) { if (Test-Tcp $ip $Port) { $target = $ip; break } }
    }
  }
  if ($state -ne $lastState) { Log $state; $lastState = $state }
  if (-not $target) { Start-Sleep -Seconds 3 }
}
if (-not $target) { Log "FAIL no adbd reachable within ${TimeoutSec}s (the plan still runs if the screen times out by itself)"; exit 1 }
$serial = if ($target.Contains(':')) { "[$target]:$Port" } else { "${target}:$Port" }
Log ("adb connect: " + (A @('connect', $serial)))
$st = ''
for ($i = 0; $i -lt 10; $i++) { $st = A @('-s', $serial, 'get-state'); if ($st -eq 'device') { break }; Start-Sleep -Seconds 2 }
if ($st -ne 'device') { Log "FAIL adb state '$st'"; A @('disconnect', $serial) | Out-Null; exit 2 }

$booted = $false
while ($sw.Elapsed.TotalSeconds -lt $TimeoutSec) {
  if ((A @('-s', $serial, 'shell', 'getprop sys.boot_completed')) -eq '1') { $booted = $true; break }
  Start-Sleep -Seconds 2
}
if (-not $booted) { Log "FAIL sys.boot_completed not 1 within ${TimeoutSec}s"; A @('disconnect', $serial) | Out-Null; exit 3 }
Log ("boot_completed; phone uptime " + ((A @('-s', $serial, 'shell', 'cat /proc/uptime')) -split ' ')[0] + " s")
Start-Sleep -Seconds $AfterBootSec

function Wakefulness { return (A @('-s', $serial, 'shell', 'dumpsys power | grep -m1 -o ''mWakefulness=[A-Za-z]*''')) }
Log ("id: " + (A @('-s', $serial, 'shell', 'id')))
Log ("before: " + (Wakefulness) + "; mem_sleep: " + (A @('-s', $serial, 'shell', 'cat /sys/power/mem_sleep')))
$stay = A @('-s', $serial, 'shell', 'settings get global stay_on_while_plugged_in')
Log "stay_on_while_plugged_in=$stay"
if ($stay -ne '0' -and $stay -ne 'null') {
  Log ("setting it to 0: " + (A @('-s', $serial, 'shell', 'settings put global stay_on_while_plugged_in 0')))
}
Log ("sleep platform: " + ((A @('-s', $serial, 'shell', 'cat /sys/devices/platform/exynos9810-sleep/status 2>&1')) -replace "`r?`n", ' | '))
Log ("KEYCODE_SLEEP at phone uptime " + (A @('-s', $serial, 'shell', 'cat /proc/uptime; input keyevent 223; echo rc=$?')) -replace "`r?`n", ' ')
Start-Sleep -Seconds 3
$w = Wakefulness
Log "after: $w"
if ($w -eq 'mWakefulness=Awake') {
  Log ("still Awake: KEYCODE_POWER once: " + (A @('-s', $serial, 'shell', 'input keyevent 26; echo rc=$?')))
  Start-Sleep -Seconds 3
  $w = Wakefulness
  Log "after KEYCODE_POWER: $w"
}
Log ("wake locks held: " + ((A @('-s', $serial, 'shell', 'dumpsys power | grep -A12 ''^Wake Locks:'' | head -13')) -replace "`r?`n", ' | '))
Log ("adb disconnect: " + (A @('disconnect', $serial)))
if ($w -eq 'mWakefulness=Awake') { Log "FAIL the screen is still on: report the log; the plan cannot start"; exit 4 }
Log "PASS screen off ($w). Leave the phone and the cable alone; the trial plan runs by itself (s2idle 45 s, then deep 120 s, then the PID1 deadline at 420 s)."
exit 0
