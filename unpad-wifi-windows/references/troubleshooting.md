# UnpadAccess on Windows — extended troubleshooting

Read this when the main workflow in `SKILL.md` has not resolved the problem.

## Contents

- [Reading the failure layer by layer](#reading-the-failure-layer-by-layer)
- [Certificate problems](#certificate-problems)
- [DNS problems](#dns-problems)
- [MAC address problems](#mac-address-problems)
- [Scanning and radio quirks](#scanning-and-radio-quirks)
- [Collecting evidence](#collecting-evidence)
- [Official sources](#official-sources)

## Reading the failure layer by layer

Work upward. Each layer has a distinct signature, and skipping a layer is how
people end up reinstalling certificates to fix a DNS fault.

| Layer | Command | Healthy result |
|---|---|---|
| Association | `netsh wlan show interfaces` | `State: connected`, `Authentication: WPA2-Enterprise` |
| Addressing | `netsh interface ipv4 show config name="Wi-Fi"` | A campus DHCP lease and gateway |
| Routing | `Test-Connection 8.8.8.8 -Count 2` | Replies |
| Resolution | `Resolve-DnsName google.com` | Addresses returned |
| Application | `Invoke-WebRequest http://www.msftconnecttest.com/connecttest.txt` | `Microsoft Connect Test` |

## Certificate problems

**The certificate picker is empty.** Usually clock skew rather than a bad
certificate — TLS silently rejects a certificate outside its validity window.
Enable automatic time, confirm UTC+07:00, reboot, and retry. Deploying the
profile XML sidesteps the picker entirely.

**Chain landed in the wrong store.** The `.p12` holds a client certificate and
the full CA chain. Let the import wizard place certificates automatically; if
everything ends up in `My`, validation fails. Verify:

```powershell
Get-ChildItem Cert:\CurrentUser\My   | Where-Object { $_.Issuer  -match 'Padjadjaran' }
Get-ChildItem Cert:\CurrentUser\Root | Where-Object { $_.Subject -match 'Unpad Root CA' }
Get-ChildItem Cert:\CurrentUser\CA   | Where-Object { $_.Subject -match 'Padjadjaran' }
```

**Expired certificate.** Validity is roughly three months. An expired
certificate fails exactly like a missing one — no error, just no connection.
Re-register the device to obtain a new `.p12`.

**Inspecting a `.p12` offline.** These bundles often use legacy RC2-40-CBC
encryption, which OpenSSL 3 refuses without `-legacy`:

```bash
openssl pkcs12 -legacy -in device.p12 -nokeys -passin pass:<portal-password> |
  openssl x509 -noout -subject -issuer -dates
```

The client certificate's CN is the EAP identity. Never commit a `.p12`, its
password, or extracted keys to a repository.

## DNS problems

The signature is ICMP succeeding while name resolution fails.

```powershell
netsh interface ipv4 show dnsservers name="Wi-Fi"
```

`Statically Configured DNS Servers` means something is overriding DHCP. Campus
networks commonly block outbound DNS to public resolvers, so a hardcoded public
resolver produces a connection that pings but resolves nothing.

```powershell
netsh interface ipv4 set dnsservers name="Wi-Fi" source=dhcp
netsh interface ipv6 set dnsservers name="Wi-Fi" source=dhcp
Clear-DnsClientCache
```

Two traps here:

- **This requires elevation and fails silently without it.** Re-run the `show`
  command afterwards; if it still says "Statically Configured", nothing changed.
- **A stale DHCP lease keeps reporting the old resolver.** Reconnect before
  concluding anything about what the network actually offers.

To test whether a specific resolver is reachable rather than guessing:

```powershell
Resolve-DnsName google.com -Server <resolver-ip> -DnsOnly
Test-NetConnection <resolver-ip> -Port 53
```

Split DNS is normal on campus: internal hostnames resolve to private addresses.

## MAC address problems

Authorization is bound to the MAC captured at registration.

```powershell
netsh wlan show profile name="UnpadAccess" | Select-String "MAC Randomization"
```

It must read `Disabled`. Also confirm the adapter registered is the adapter in
use — a USB dongle, a replaced Wi-Fi card, or a docking station NIC presents a
different MAC and will be rejected regardless of the certificate.

## Scanning and radio quirks

While associated to another network, some adapters report only that network in
a scan. Disconnect before scanning, or you will wrongly conclude the campus
SSIDs are out of range:

```powershell
netsh wlan disconnect interface="Wi-Fi"
netsh wlan show networks mode=bssid
```

When testing from a machine tethered to a phone hotspot, remember the phone
cannot usually run Wi-Fi client mode and hotspot simultaneously — connecting the
phone to campus Wi-Fi drops the tether.

## Collecting evidence

```powershell
netsh wlan show wlanreport
```

Writes an HTML report including 802.1X authentication events — the fastest way
to see whether the RADIUS server rejected the device or the client never tried.

## Official sources

- Wi-Fi guides index: https://support.unpad.ac.id/how-to/internet/panduan-internet-wifi/
- Windows 8/10/11 guide: https://support.unpad.ac.id/pdf/Cara-Login-UnpadAccess-Untuk-Windows-8-10-11-WiFi.pdf
- Service overview: https://support.unpad.ac.id/docs/wireless-jaringan/unpad-access/
- Device registration portal: https://goah.unpad.ac.id
