<p align="center">
  <img src="assets/AppIcon.iconset/icon_256x256.png" width="104" alt="">
</p>

<h1 align="center">TartDesk</h1>
<p align="center">
  <strong>A native Mac desktop for your Tart virtual machines.</strong><br>
  Browse images, configure a VM, and open an SSH session from one window.
</p>
<p align="center">
  <a href="https://github.com/mohnya-org/TartDesk/releases/latest"><strong>Download for macOS</strong></a>
  &nbsp;·&nbsp; macOS 14 or later &nbsp;·&nbsp; Powered by <a href="https://github.com/cirruslabs/tart">Tart</a>
</p>

![TartDesk library with linux-dev selected, showing its power state, four CPU cores, 4 GB of memory and 20 GB disk](docs/screenshots/library.png)

## From image to running VM

1. **Choose a starting point.** Browse **Local** for your machines or **OCI** for cached images. Select an image and choose **Create Local VM** to give it a runnable local copy. The **+** button also lets you clone an existing VM or create an empty one.
2. **Choose how to run it.** Select the local VM and click **Run** for a graphical session, or choose **Run Headless** from the adjacent menu.
3. **Connect from your Mac.** Once the guest has an IP address and an SSH server, copy the SSH command or choose **Open in Terminal**. The **Guest Agent** card reports whether the guest supports `tart exec`.

## Tune each machine

Stop the VM and click the gear beside its name. Change its CPU count, memory, disk size or display resolution. Add a host folder under **Shared Folders** and TartDesk attaches it on the next run. macOS guests normally expose it under `/Volumes/My Shared Files`.

![Edit VM Settings for linux-dev, showing CPU, memory, disk size, display dimensions and shared folders](docs/screenshots/vm-settings.png)

## Install

Download the signed DMG from the [latest release](https://github.com/mohnya-org/TartDesk/releases/latest), open it and drag **TartDesk** to **Applications**. Eject the image and launch the installed app.

TartDesk uses the Tart CLI installed on your Mac. If Tart is missing, the welcome screen can install it through Homebrew. You can also install it yourself:

```sh
brew install cirruslabs/cli/tart
```

## Development

Run from source with `swift run`, compile with `swift build`, or build a local app bundle:

```sh
./scripts/build-app.sh
open dist/TartDesk.app
```

Local bundles use ad-hoc signing. The build compiles `assets/AppIcon.icon` with Xcode’s asset catalog compiler. Open it in Icon Composer to edit the Dock icon’s background or foreground. After changing the foreground artwork, run `./scripts/generate-icon.sh` to refresh the standalone icon images used in the README.

<details>
<summary>Refresh the screenshots</summary>

Run `swift scripts/capture-screenshots.swift dist/TartDesk.app` on a Mac with Tart installed. The script creates two empty Linux VMs in a temporary Tart library, opens the app, captures the library and settings, and removes the temporary library. Allow Accessibility and Screen Recording for the terminal performing the capture.

</details>

## License

TartDesk is available under the [MIT License](LICENSE). Tart is developed and licensed separately by Cirrus Labs. See [Tart’s license](https://github.com/cirruslabs/tart/blob/main/LICENSE).

<details>
<summary>Release engineering and distribution</summary>

## Release Workflow

General distribution uses the notarized GitHub Actions flow in [`.github/workflows/release.yml`](.github/workflows/release.yml).

Merge to `main` to trigger the workflow. CI increments the latest stable patch
and injects it into the app without a version-bump commit. Manual dispatch on
`main` accepts an optional newer version for minor/major releases.

The workflow runs on the self-hosted macOS runner and:

- builds `TartDesk.app`
- signs it with `Developer ID Application`
- notarizes and staples it
- tags the built commit only after artifacts are ready
- uploads the ZIP, checksum, and appcast to a draft, then publishes it

You can also run the workflow manually from the GitHub Actions UI when needed.

Release CI uses the organization secrets `APPLE_API_ISSUER_ID`, `APPLE_API_KEY_ID`,
`APPLE_API_PRIVATE_KEY`, `APPLE_CERT_BASE64`, `APPLE_CERT_PASSWORD`, and
`APPLE_TEAM_ID`, plus `SPARKLE_PRIVATE_KEY` and `SPARKLE_PUBLIC_ED_KEY` for updates.
The organization must grant this repository access to those secrets. Do not define
same-named Apple secrets at repository level: GitHub gives them precedence over
organization secrets. Certificate Base64 may contain line breaks or ASCII whitespace. Missing
secrets fail before the build; secret values are never printed.

Distribution builds sign Sparkle's nested components and then TartDesk with a
matching Developer ID Application certificate, Hardened Runtime, and timestamps.
This native SwiftUI app requires no additional entitlements. CI uses an isolated
temporary keychain without changing the runner's default. During signing it appends
that keychain to the existing search list, then removes only its own entry while
preserving other jobs' entries. Search-list updates are serialized between TartDesk
jobs, and credentials are cleaned up on exit. After Apple accepts notarization,
CI staples the ticket and creates a ZIP without AppleDouble metadata. It extracts that exact ZIP
and checks the signature, team, ticket, and Gatekeeper assessment before generating
the checksum and Sparkle signature or publishing. A failed check blocks publication.

## First installation: signed DMG

Releases include a signed, notarized `<app>-<version>-macOS.dmg` and its SHA-256 checksum.
Open the DMG in Finder, drag the app onto its Applications shortcut, eject the image,
and launch the installed app from Applications. Sparkle continues to use the ZIP and appcast.
Do not launch the app directly from the mounted image.

The DMG uses the existing `APPLE_CERT_BASE64` / `APPLE_CERT_PASSWORD` Developer ID
Application identity and `APPLE_TEAM_ID`. Notarization reuses `APPLE_API_KEY_ID`,
`APPLE_API_ISSUER_ID`, and `APPLE_API_PRIVATE_KEY`; no separate DMG certificate or API key
is needed. Apple Distribution certificates are not a substitute for Developer ID Application.
The workflow uses a private temporary keychain without changing the default keychain.
It signs and notarizes the image, staples its ticket, then mounts it read-only to verify
Gatekeeper acceptance, the embedded app signature/version, and the Applications shortcut.
All ZIP, DMG, checksum, and appcast files must exist before publication.

To validate a trusted branch without publishing, manually dispatch `release.yml`
with `validate_only=true`. This uses signing secrets but creates no tag or release.
The verified DMG is retained as a workflow artifact for seven days. Offline DMG tests:
`python3 -B scripts/test-macos-dmg.py`.

Prefer organization secrets scoped to selected repositories or protected environments.
Inventory all consumers before narrowing existing all-repository access. Never copy another
organization's private keys into this project. Secret names alone do not establish certificate
validity; successful signing and notarization are required verification.

## Future PKG distribution

PKG creation is not enabled. It requires a separate **Developer ID Installer** certificate,
in addition to the Developer ID Application certificate that signs the bundled app.
An account holder should create it in Apple Developer, export it with its private key as a
password-protected `.p12`, and configure `APPLE_INSTALLER_CERT_BASE64` and
`APPLE_INSTALLER_CERT_PASSWORD` for the intended repositories. Do not replace the existing
Application certificate secrets. The current notarization API credentials can be reused;
a new App Store Connect app record or API key is not required just to add PKG packaging.

A future PKG workflow must sign with that Installer identity, notarize and staple the package,
and verify it with `pkgutil --check-signature`, `stapler validate`, and Gatekeeper's install
assessment before publication. Test installation and subsequent Sparkle updates on a clean Mac.
See [Apple's Developer ID certificate guide](https://developer.apple.com/help/account/certificates/create-developer-id-certificates/).

</details>
