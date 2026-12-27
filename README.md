# Nexa releases

Downloads of the Nexa desktop app. The packages for each version are under
[Releases](https://github.com/dongphuongman/nexa-releases/releases).

- **Latest version:** <https://github.com/dongphuongman/nexa-releases/releases/latest>

## Install on macOS

Packages are for Macs with Apple silicon. They are signed with Nexa's own
certificate, not with an Apple Developer ID, so macOS refuses a copy downloaded
in a browser until you allow it in **System Settings → Privacy & Security**.

The install script downloads the latest package, checks its SHA-256 against the
`SHA256SUMS` file of the release and its signature against the certificate in
`macos_signing_identity.txt`, copies `Nexa.app` to `/Applications` and removes
the quarantine flag from that app:

```bash
curl -fsSL https://raw.githubusercontent.com/dongphuongman/nexa-releases/main/install_macos.sh | bash
```

This repository holds release packages and the install script only.
