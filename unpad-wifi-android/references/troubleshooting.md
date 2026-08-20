# UnpadAccess on Android — extended troubleshooting

Read this when the main workflow in `SKILL.md` has not resolved the problem.

## Contents

- [Symptom table](#symptom-table)
- [Telling the two campus networks apart](#telling-the-two-campus-networks-apart)
- [Certificate problems](#certificate-problems)
- [MAC address problems](#mac-address-problems)
- [DNS problems](#dns-problems)
- [adb diagnostics](#adb-diagnostics)
- [Official sources](#official-sources)

## Symptom table

| Symptom | Most likely cause |
|---|---|
| Certificate installed but absent from Wi-Fi config | Imported as `VPN and apps` instead of `Wi-Fi` |
| Authentication fails, certificate is valid | MAC address type still `Randomized MAC` |
| `ERR_NAME_NOT_RESOLVED`, ping works | Private DNS strict mode |
| "Connected without internet" | Still on `UnpadAccessRegistration` |
| Certificate list empty | Clock skew, or wrong certificate category |
| Portal will not load during registration | Private DNS strict mode |

## Telling the two campus networks apart

`UnpadAccessRegistration` and `UnpadAccess` issue leases from different
subnets. The lease is the fastest way to know which network the device is
actually on, since both can show as "connected":

```bash
adb shell "ip addr show wlan0 | grep 'inet '"
adb shell dumpsys netstats | grep -oE 'networkId="[^"]*"' | head -2
```

`UnpadAccessRegistration` is a captive network with no general internet access.
Seeing "connected without internet" there is expected, not a fault.

## Certificate problems

**Wrong category.** The import dialog defaults `Used for` to `VPN and apps`.
Wi-Fi configuration only lists certificates installed as `Wi-Fi`. Reinstall
from `Settings → Biometrics and security → Other security settings → Install
from device storage` and change the dropdown.

**Clock skew.** TLS rejects certificates outside their validity window, which
Android surfaces as an empty certificate list rather than an error. Enable
automatic date and time, confirm the timezone, reboot.

**Expiry.** Validity is roughly three months. Re-register the device to get a
fresh `.p12`; certificates cannot be renewed in place.

**One certificate per device.** The bundle is bound to the MAC captured at
registration, so a certificate issued for a laptop will not authenticate a
phone. Each device registers separately against the 5-device quota.

Never commit a `.p12`, its password, or extracted keys to a repository.

## MAC address problems

Android 10+ randomizes MAC per network by default; Unpad binds authorization to
the MAC captured at registration.

Set **Advanced → MAC address type → Phone MAC** on the `UnpadAccess` entry.
Prefer setting it before the first connection attempt — changing it afterwards
works, but the failed attempts in between look like a certificate fault and
send people down the wrong path.

To confirm the hardware MAC matches what was registered:

```bash
adb shell "ip link show wlan0 | grep ether"
```

A locally-administered address (second hex digit `2`, `6`, `A`, or `E`) is a
randomized MAC, not the hardware one.

## DNS problems

```bash
adb shell settings get global private_dns_mode
adb shell settings get global private_dns_specifier
```

`hostname` is strict mode: no fallback when the DoT provider is unreachable, and
campus networks routinely block port 853. Every lookup fails while ICMP still
works.

```bash
adb shell settings put global private_dns_mode opportunistic
```

Verify resolution afterwards — `ping` prints the resolved address, which is
enough to confirm DNS independently of connectivity:

```bash
adb shell "ping -c 1 support.unpad.ac.id"
```

Note `curl` is absent on stock Android; use `ping` for resolution and a browser
for HTTP.

Split DNS is normal on campus: `unpad.ac.id` resolving to a private address is
expected.

## adb diagnostics

```bash
adb devices -l                                          # authorized?
adb shell getprop ro.build.version.release              # Android version
adb shell dumpsys wifi | grep -iE "^Wi-Fi is"           # radio state
adb shell "ip addr show wlan0 | grep 'inet '"           # lease
adb exec-out screencap -p > screen.png                  # current screen
```

`adb shell cmd wifi list-networks` and similar require root and fail with a
`SecurityException` on stock devices — read state via `dumpsys` and `ip`, and
drive changes through the UI.

## Official sources

- Wi-Fi guides index: https://support.unpad.ac.id/how-to/internet/panduan-internet-wifi/
- Android guide: https://support.unpad.ac.id/pdf/Cara-Login-UnpadAccess-Untuk-Android-WiFi.pdf
- Service overview: https://support.unpad.ac.id/docs/wireless-jaringan/unpad-access/
- Device registration portal: https://goah.unpad.ac.id
