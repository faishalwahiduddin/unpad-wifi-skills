# UnpadAccess Wi-Fi skills

Two [Agent Skills](https://docs.claude.com/en/docs/agents-and-tools/agent-skills)
for connecting devices to **UnpadAccess**, the Universitas Padjadjaran campus
Wi-Fi, which authenticates with WPA2-Enterprise + EAP-TLS using a per-device
certificate.

| Skill | Platform |
|---|---|
| [`unpad-wifi-windows`](unpad-wifi-windows/) | Windows 8 / 10 / 11 |
| [`unpad-wifi-android`](unpad-wifi-android/) | Android 10+, including remote setup over adb / scrcpy |

## Why these exist

The official guides cover the happy path. In practice the setup fails in ways
that are hard to attribute, because the failures are silent and mimic each
other:

- Authorization is bound to the **MAC address captured at registration**, so
  MAC randomization — on by default in Android 10+ — rejects a device whose
  certificate is perfectly valid.
- On Android, a certificate imported under the default **"VPN and apps"**
  category installs successfully but never appears in Wi-Fi settings.
- **Association and internet access fail independently.** A device can pass
  802.1X, hold a DHCP lease, and ping `8.8.8.8` while resolving nothing —
  typically because a static DNS override or Android's strict-mode Private DNS
  is fighting the campus resolver.
- Clock skew makes Windows show an **empty certificate picker** rather than an
  error.

Each skill encodes the diagnosis order that separates these, so the layer that
is actually broken gets found before anything is reinstalled.

## Installing

Copy either directory into your skills folder — `~/.claude/skills/` for Claude
Code, or the equivalent for your client:

```bash
git clone https://github.com/<owner>/unpad-wifi-skills.git
cp -r unpad-wifi-skills/unpad-wifi-windows ~/.claude/skills/
cp -r unpad-wifi-skills/unpad-wifi-android ~/.claude/skills/
```

## Contents

```
unpad-wifi-windows/
├── SKILL.md
├── assets/UnpadAccess.xml         # deployable EAP-TLS profile
├── scripts/wifi-watchdog.ps1      # ICMP -> DNS -> HTTP connectivity watchdog
└── references/troubleshooting.md

unpad-wifi-android/
├── SKILL.md
└── references/troubleshooting.md
```

## Security note

These skills contain **no credentials and no certificate material**. Device
certificates are personal, bound to one device's MAC, and valid for about three
months — obtain your own from https://goah.unpad.ac.id and never commit a
`.p12`, its password, or extracted keys. The `.gitignore` blocks the common
extensions as a backstop.

## Official documentation

- [Wi-Fi connection guides](https://support.unpad.ac.id/how-to/internet/panduan-internet-wifi/)
- [UnpadAccess service overview](https://support.unpad.ac.id/docs/wireless-jaringan/unpad-access/)
- [Device registration portal](https://goah.unpad.ac.id)

## License

MIT — see [LICENSE](LICENSE).
