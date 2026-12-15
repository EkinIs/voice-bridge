![Voice Bridge · PS5 Discord Relay · macOS · Apple Silicon · SwiftUI](assets/header.png)

# Voice Bridge

[Türkçe](../README.md) · **English** · [Русский](RU.md) · [简体中文](ZH-Hans.md)

**Use an Apple Silicon Mac to relay selected Discord connections for your PS5.** Your router stays the default gateway. The Mac handles DNS requests and selected Discord TCP connections. Games and voice UDP traffic go directly through the router.

[Installation](#installation) · [Security](../SECURITY.md) · [Notices](NOTICES.md)

> [!TIP]
> **Your PS5 can stay online when your Mac is off.** Your router remains the gateway. If the Mac stops responding, the PS5 may automatically use the secondary DNS server for games, PlayStation Store and YouTube. **Discord through Voice Bridge requires the Mac to be on and the relay running.**
>
> Automatic fallback was observed over a week on one home network with Google DNS (`8.8.8.8`). Results may vary by network. If connectivity suffers, set DNS to **Automatic** on the PS5 or restore your previous settings.

**[Download the beta · macOS ARM64](https://github.com/EkinIs/voice-bridge/releases/tag/v0.8.0-beta.1)**

> [!IMPORTANT]
> **v0.8.0-beta.1** · macOS 13 or later · Apple Silicon · Turkish, English, Russian and Simplified Chinese
> Installation and removal were tested locally on 0.7.0. PS5 discovery and Discord connectivity were tested on one home network in Türkiye with 0.7.3. Other countries remain untested. The 0.7.5 setup screens were checked with sample data.

![10-second setup preview with sample data](assets/preview.gif)

Voice Bridge is an independent community project with no affiliation to Sony or Discord.

## App windows

Voice Bridge uses your macOS language preferences at first launch and falls back to English. Choose a language during setup or in **Connection details → Language**. Your choice applies immediately and persists across launches.

[Review settings](assets/en-review.png) · [PS5 DNS instructions](assets/en-dns.png)

| Relay off | Recent PS5 traffic |
| --- | --- |
| ![Main window](assets/en-home.png) | ![Example activity](assets/en-active.png) |

The native windows use sample data. The frosted tint varies with your desktop. Reduce Transparency switches to an opaque background. The moving waveform represents recent traffic from the configured IP. It cannot confirm voice connectivity.

Close the window to keep Voice Bridge in the menu bar. Use the waveform icon to check status, start or stop the relay, or reopen the window. Quitting the app leaves the service running. Select **Stop** first to stop it.

After setup, expand **Connection details** for the IP and DNS settings. [Setup screenshot](assets/en-setup.png) · [Details screenshot](assets/en-details.png) · [Local review in Turkish](REVIEW.md)

## Installation

If you downloaded the source ZIP, follow [Build and install](#build-and-install). If you already have the PKG, use the graphical installation below.

### Graphical installation

On a clean Apple Silicon Mac, open the preview PKG, review the plan and approve installation only if trusted. This package lacks Developer ID signing and notarization. If macOS blocks it, keep protections enabled. Internet download and Gatekeeper behavior are untested.

Open Voice Bridge in Applications. The three-step wizard offers Sony candidates from the existing local ARP cache. With no candidates it sends one local PlayStation discovery request (UDP 9302) on supported private networks. macOS may request local network access. Verify the IP on the console or enter it manually. A match cannot identify the exact console model. Start the relay and enter the displayed DNS addresses on PS5. Reopen the guide from Connection details.

### Build and install

Use a trusted private IPv4 network with both devices on the same subnet and client isolation off. Install Xcode Command Line Tools, Go 1.26.3 and Python 3. Go may download its toolchain. This preview is ad hoc signed and has no Apple notarization. Keep macOS protections enabled. Version 0.5 uses separate files but the same ports. Stop the older relay before starting Voice Bridge.

Run from the project root as a normal user. To generate the PKG, run `bash scripts/package.sh` after building.

```sh
bash scripts/test.sh
bash scripts/build.sh
bash scripts/install.sh --plan
```

Review the installer first. The following step installs the application, two executables and a system launch daemon with administrator privileges. The relay stays stopped. Your router and system DNS settings remain unchanged.

```sh
sudo bash scripts/install.sh
open "/Applications/Voice Bridge.app"
```

1. On PS5 open Settings → Network → Connection Status → View Connection Status. Select the matching address or type it manually.
2. Select **Start** and approve saving the address. Wait for **Relay on**.
3. On PS5 open Settings → Network → Settings → Set Up Internet Connection. Open Advanced Settings for the active connection. Record the previous DNS settings and set DNS to Manual. Use the Mac’s displayed local IPv4 address as primary and the displayed Google or Cloudflare resolver as secondary. Keep the router as gateway.
4. Check the store and join a voice channel using a linked account. Confirm two-way audio. The indicator only shows recent traffic from the configured IP.
5. Optional quick access in the last setup step or under **Connection details → Allow** enables persistent start and stop access for this user and build. A new IP or updated app may require administrator approval again.

## Troubleshooting and removal

If internet access fails, restore automatic DNS or the previous values on the console. Check for DHCP address changes. Before removal restore PS5 DNS, select **Stop** and quit the app. Review the plan before using administrator privileges.

```sh
bash scripts/uninstall.sh --plan
sudo bash scripts/uninstall.sh
```

To remove only quick access use `sudo bash scripts/uninstall.sh --control-only` instead.

[GPL-3.0](../LICENSE) · [Third-party components](NOTICES.md)
