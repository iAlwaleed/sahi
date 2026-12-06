# Security

Sahi changes how your Mac sleeps, so security reports are taken seriously.

## Report a problem

Do not open a public issue. Use **Security > Report a vulnerability** on this repository. You will get a reply within a few days.

## What Sahi can do

Sahi runs as a normal user app with no root helper. It asks for one permission, Location, and only for the backup network: macOS hides Wi-Fi names from apps without it. Sahi never reads the location.

- Hold a normal keep-awake assertion.
- Ask the power manager to ignore lid-close sleep, and to obey it again.
- Join the saved Wi-Fi network you picked as the backup.
- Send a small request to `captive.apple.com` to test the internet.

## Updates

Updates are downloaded over HTTPS and verified with an EdDSA signature before they are installed.
