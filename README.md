<div align="center">

<img src="design/icon.svg" width="128" alt="Sahi icon">

# صاحي · Sahi

**Keeps your Mac awake so your coding agents keep working, even with the lid closed.**

<img src="https://img.shields.io/badge/macOS-14%2B-1C1C1E?style=for-the-badge&logo=apple&logoColor=white" alt="macOS 14 or later">
<img src="https://img.shields.io/badge/Swift-5.10-F05138?style=for-the-badge&logo=swift&logoColor=white" alt="Swift 5.10">
<img src="https://img.shields.io/badge/SwiftUI-0A84FF?style=for-the-badge&logo=swift&logoColor=white" alt="SwiftUI">
<img src="https://img.shields.io/badge/English%20%7C%20العربية-B5E61D?style=for-the-badge" alt="English and Arabic">
<a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-B5E61D?style=for-the-badge&labelColor=1C1C1E" alt="MIT License"></a>

<a href="https://github.com/iAlwaleed/sahi/releases/latest"><img src="https://img.shields.io/github/v/release/iAlwaleed/sahi?style=for-the-badge&color=B5E61D&labelColor=1C1C1E" alt="Latest release"></a>
<a href="https://github.com/iAlwaleed/sahi/releases"><img src="https://img.shields.io/github/downloads/iAlwaleed/sahi/total?style=for-the-badge&color=B5E61D&labelColor=1C1C1E" alt="Downloads"></a>
<a href="https://github.com/iAlwaleed/sahi/actions/workflows/tests.yml"><img src="https://img.shields.io/github/actions/workflow/status/iAlwaleed/sahi/tests.yml?style=for-the-badge&label=tests&labelColor=1C1C1E" alt="Tests"></a>

</div>

---

> **What does "Sahi" mean?** صاحي (*sahi*) is Arabic for **"awake"**. That is the whole idea: your Mac stays awake, so your coding continues.

Sahi is a macOS menu bar app for people who run Claude Code, Codex, and other coding agents. It works in English and Arabic and needs a Mac with Apple silicon and macOS 14 or later.

<p align="center">
  <img src="design/screenshot-en.png" width="320" alt="Sahi popover in English">
  &nbsp;&nbsp;
  <img src="design/screenshot-ar.png" width="320" alt="Sahi popover in Arabic">
</p>

## Install

1. Download the latest `Sahi-<version>.dmg` from [Releases](https://github.com/iAlwaleed/sahi/releases/latest).
2. Open it and drag Sahi to Applications.
3. Open Sahi. It appears in the menu bar.

## What it does

- **Stays awake with the lid closed.** No external display needed.
- **Turns itself off.** Set a limit of 1, 2, 4, or 8 hours and the Mac goes back to normal sleep after that.
- **Protects the Mac.** Pauses on low battery or heat, can run only when plugged in, and locks the screen when the lid closes.
- **Watches the internet.** It warns you when the connection drops, since that silently stalls whatever is running. Pick a **backup network** (your phone hotspot, a second router) and Sahi joins it when the internet stays down for a minute, keeps trying until it gets through, and can notify you when it does.

## How it works

- **Lid open:** a normal `PreventUserIdleSystemSleep` assertion. No privileges.
- **Lid closed:** macOS ignores assertions when the lid closes, so Sahi asks the power manager to ignore lid-close sleep. This needs no root, no helper, and no approval.
- **It is an undocumented macOS request.** If a future macOS removes it, the popover says that lid-closed mode is not supported and Sahi keeps working with the lid open.
- **Fail-safes:** the setting is system wide, so while Sahi holds it a small guard process watches Sahi and switches lid sleep back on if Sahi crashes or is force quit. Sahi also clears any leftover hold at launch and when it quits.
- **Docked Macs are left alone:** with an external display connected, closing the lid does not lock the screen or put the Mac to sleep.

## Updates

Sahi updates itself with [Sparkle](https://sparkle-project.org). It checks the latest GitHub release once a day, and **Check for updates** in the popover checks right away. Every update is verified against the public key in `Info.plist` before it is installed.

To publish a release, see the steps at the top of `scripts/release.sh`.

## Build

```bash
swift test
scripts/build.sh      # build/Sahi.app, signed with the first Apple Development identity
scripts/make_dmg.sh   # build/Sahi-<version>.dmg
scripts/release.sh    # notarized DMG and update feed (needs a Developer ID certificate)
```

Sahi has no helper. Its only permission is Location, and only if you use a backup network. Notifications and Location need a signed app bundle.

## Uninstall

1. Quit Sahi.
2. Delete the app.

If the Mac ever stays awake with the lid closed after Sahi is gone, restart the Mac. That clears the setting.

## Known limits

- Closed-lid mode keeps the Mac running in a closed space. Do not leave it in a bag for long runs; heat is the reason Apple does not offer this itself.
- macOS still forces sleep when the battery is almost empty.
- The backup network must be one your Mac has joined before, and it must be switched on and in range. Sahi needs **Location permission** for this one feature, because macOS hides Wi-Fi names from apps without it; Sahi never reads your location. It joins with the password your Mac already saved, and you can enter the password in Sahi as a fallback (kept in your keychain). Press **Test** to check it. An iPhone hotspot stops broadcasting when it is idle, so Sahi may not find it right away; it keeps trying.
- Joining with the saved password uses a private macOS call. If a future macOS changes it, Sahi falls back to the password you entered.
- Sahi does not switch back to the main network by itself. A hotspot may use mobile data.
- To test the internet, Sahi sends a small request to Apple's connectivity check (`captive.apple.com`) every 30 seconds while it keeps the Mac awake.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). To report a security problem, see [SECURITY.md](SECURITY.md).

## License

[MIT](LICENSE)
