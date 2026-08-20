<#
  wifi-watchdog.ps1

  Watch real internet connectivity on a target SSID. If it stays broken for
  -FailSeconds seconds, switch back to a fallback SSID.

  Why not just ping? On UnpadAccess, 8.8.8.8 answers even when the connection
  is unusable, so a ping-only check never trips. This walks ICMP -> DNS -> HTTP
  so a DNS-only failure — the most common way this network breaks — is caught.

  Examples:
    powershell -ExecutionPolicy Bypass -File wifi-watchdog.ps1 -FallbackSsid "MyHotspot"
    powershell -ExecutionPolicy Bypass -File wifi-watchdog.ps1 -FallbackSsid "MyHotspot" -FailSeconds 30 -KeepWatching
#>
param(
  [string]$TargetSsid    = "UnpadAccess",
  [Parameter(Mandatory=$true)][string]$FallbackSsid,
  [int]   $FailSeconds   = 60,
  [int]   $CheckInterval = 5,
  [string]$Interface     = "Wi-Fi",
  [switch]$KeepWatching,
  [string]$LogPath       = "$env:TEMP\unpad-wifi-watchdog.log"
)

function Log($msg) {
  $line = "[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $msg
  Write-Host $line
  Add-Content -Path $LogPath -Value $line
}

function Get-CurrentSsid {
  $s = netsh wlan show interfaces | Out-String
  if ($s -match 'SSID\s+:\s+(.+?)\r?\n') { return $Matches[1].Trim() }
  return $null
}

function Test-Internet {
  if (-not (Test-Connection 8.8.8.8 -Count 1 -Quiet -ErrorAction SilentlyContinue)) {
    return @{ Ok = $false; Reason = "ICMP failed" }
  }
  $dns = Resolve-DnsName "www.msftconnecttest.com" -Type A -ErrorAction SilentlyContinue |
         Where-Object IPAddress | Select-Object -First 1
  if (-not $dns) { return @{ Ok = $false; Reason = "DNS failed (ICMP ok)" } }

  try {
    $r = Invoke-WebRequest "http://www.msftconnecttest.com/connecttest.txt" `
           -UseBasicParsing -TimeoutSec 10 -ErrorAction Stop
    if ($r.Content.Trim() -ne "Microsoft Connect Test") {
      return @{ Ok = $false; Reason = "captive portal (unexpected response body)" }
    }
  } catch {
    return @{ Ok = $false; Reason = "HTTP failed: $($_.Exception.Message)" }
  }
  return @{ Ok = $true; Reason = "ok" }
}

function Switch-To($ssid) {
  Log "--> switching to '$ssid'"
  netsh wlan connect name="$ssid" interface="$Interface" | Out-Null
  for ($i = 0; $i -lt 12; $i++) {
    Start-Sleep -Seconds 3
    if ((Get-CurrentSsid) -eq $ssid) {
      if ((netsh wlan show interfaces | Out-String) -match 'State\s+:\s+connected') {
        Log "connected to '$ssid'"; return $true
      }
    }
  }
  Log "FAILED to connect to '$ssid'"
  return $false
}

New-Item -ItemType Directory -Force -Path (Split-Path $LogPath) | Out-Null
Log "=== watchdog start: target='$TargetSsid' fallback='$FallbackSsid' threshold=${FailSeconds}s ==="

$current = Get-CurrentSsid
if ($current -ne $TargetSsid) {
  Log "current SSID '$current', connecting to target first"
  if (-not (Switch-To $TargetSsid)) { Log "cannot reach target, exiting"; exit 1 }
}

$failedSince = $null
while ($true) {
  $ssid = Get-CurrentSsid

  if ($ssid -ne $TargetSsid) {
    Log "SSID changed to '$ssid' (not target) - watchdog stopping"
    break
  }

  $res = Test-Internet
  if ($res.Ok) {
    if ($failedSince) { Log "recovered after $([int]((Get-Date)-$failedSince).TotalSeconds)s" }
    $failedSince = $null
    Log "OK - internet works on '$ssid'"
  } else {
    if (-not $failedSince) {
      $failedSince = Get-Date
      Log "FAIL: $($res.Reason) - starting ${FailSeconds}s countdown"
    } else {
      $elapsed = [int]((Get-Date) - $failedSince).TotalSeconds
      Log "FAIL: $($res.Reason) - elapsed ${elapsed}s / ${FailSeconds}s"

      if ($elapsed -ge $FailSeconds) {
        Log "threshold reached - falling back to '$FallbackSsid'"
        if (Switch-To $FallbackSsid) {
          $after = Test-Internet
          Log "fallback status: $(if($after.Ok){'internet OK'}else{'still failing - '+$after.Reason})"
        }
        if (-not $KeepWatching) { Log "=== watchdog finished ==="; break }
        $failedSince = $null
      }
    }
  }
  Start-Sleep -Seconds $CheckInterval
}
