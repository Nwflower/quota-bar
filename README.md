<p align="center">
  <strong>English</strong> · <a href="./README.zh-CN.md">简体中文</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="./.github/readme/banner-dark.svg" />
    <img src="./.github/readme/banner-light.svg" width="440" alt="Quota Bar" />
  </picture>
</p>

<p align="center">
  <strong>A native macOS menu bar monitor for AI subscription quotas. Lightweight, zero stored credentials.</strong>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-13%2B-10b981?style=flat-square&logo=apple&logoColor=white&labelColor=1f2433" alt="macOS 13+" />
  <img src="https://img.shields.io/badge/Swift-6-f05138?style=flat-square&logo=swift&logoColor=white&labelColor=1f2433" alt="Swift 6" />
  <img src="https://img.shields.io/badge/Arch-arm64%20%7C%20x86__64-3b8cff?style=flat-square&labelColor=1f2433" alt="Universal arm64 | x86_64" />
  <a href="./LICENSE"><img src="https://img.shields.io/badge/license-MIT-3b8cff?style=flat-square&labelColor=1f2433" alt="License MIT" /></a>
</p>

<p align="center">
  <a href="#quick-start"><strong>Quick Start</strong></a> ·
  <a href="#features">Features</a> ·
  <a href="#configuration">Configuration</a> ·
  <a href="#cli-diagnostics">CLI</a> ·
  <a href="#faq">FAQ</a> ·
  <a href="#license">License</a>
</p>

<br />

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="./.github/readme/hero-dark.svg" />
    <img src="./.github/readme/hero-light.svg" width="100%" alt="Quota Bar menu bar meters and dropdown menu preview" />
  </picture>
</p>

<br />

**Quota Bar** puts your remaining 5-hour and 7-day subscription quotas for **ChatGPT / Codex**, **Claude**, and **Antigravity (Gemini & 3P)** directly in the macOS menu bar. Built purely with Swift 6 and AppKit—no Electron, no background browser, and no credentials stored inside the app.

> [!NOTE]
> Quota Bar reads local snapshots from CLI tools already authenticated on your Mac. You can enable only the providers you use in `~/.config/quota-bar/config.json`.

## Features

### Zero stored credentials, read-only local pipeline

Quota Bar never asks for API keys, tokens, or browser cookies. It queries your existing local CLI tools through timeout-guarded anonymous pipes, computes weighted multi-account averages and reset countdowns, and renders directly to the menu bar.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="./.github/readme/feature-arch-en-dark.svg" />
    <img src="./.github/readme/feature-arch-en-light.svg" width="100%" alt="Quota Bar architecture: Local CLIs, Timeout Runner, Quota Engine, Menu Bar UI" />
  </picture>
</p>

### Configurable privacy & macOS 27 menu bar manager ready

Uses a fixed `NSStatusItem.autosaveName` and static accessibility identity (`QuotaBar`) so menu bar managers like **Thaw**, **Ice**, and **Bartender** never lose track of it when percentages refresh. Optional email masking keeps screenshots and demos private.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="./.github/readme/feature-compat-en-dark.svg" />
    <img src="./.github/readme/feature-compat-en-light.svg" width="100%" alt="Configuration, email masking, stable status item identity, and Thaw / Ice compatibility" />
  </picture>
</p>

## Quick Start

Quota Bar requires **macOS 13.0 or later**, Xcode Command Line Tools (`xcrun swiftc`), and at least one supported local CLI provider (`magpie` for Codex/ChatGPT, `cage` for Claude, or `agy` for Antigravity).

```sh
git clone https://github.com/Nwflower/quota-bar.git
cd quota-bar
chmod +x build.sh

# Build universal binary and install to /Applications/Quota Bar.app
./build.sh --install
open -a "Quota Bar"
```

> [!TIP]
> On **macOS 27** with **Thaw** (Standard hiding mode), always install Quota Bar in `/Applications/Quota Bar.app` rather than `~/Applications/`. macOS 27 may refuse to draw menu bar icons for apps running outside `/Applications/` while other items are hidden.

## Configuration

Out of the box, Quota Bar discovers CLIs from `PATH`, `/Applications`, `/opt/homebrew/bin`, `/usr/local/bin`, and `~/.local/bin`.

To disable unused providers, point to custom CLI paths, tune refresh intervals, or enable email masking, copy [`config.example.json`](./config.example.json) to `~/.config/quota-bar/config.json`:

```sh
mkdir -p ~/.config/quota-bar
cp config.example.json ~/.config/quota-bar/config.json
```

<details>
<summary><b>Example config.json &amp; environment variables</b></summary>
<br />

```json
{
  "providers": {
    "codex": {
      "enabled": true,
      "executable": "/Applications/magpie.app/Contents/MacOS/magpie",
      "refreshInterval": 60,
      "env": {}
    },
    "claude": {
      "enabled": true,
      "executable": "/Applications/Cage.app/Contents/Resources/cage",
      "refreshInterval": 60,
      "env": {}
    },
    "antigravity": {
      "enabled": true,
      "executable": "~/.local/bin/agy",
      "refreshInterval": 300,
      "env": {}
    }
  },
  "privacy": {
    "maskAccountEmails": true
  },
  "statusBar": {
    "hiddenGroups": ["Claude & GPT"]
  }
}
```

Environment variables override `config.json` (highest priority):

| Variable | Description |
| --- | --- |
| `QUOTA_BAR_CONFIG` | Path to a custom `config.json` |
| `QUOTA_BAR_CODEX_PATH` | Path to Codex / Magpie CLI executable |
| `QUOTA_BAR_CLAUDE_PATH` | Path to Claude Cage CLI executable |
| `QUOTA_BAR_ANTIGRAVITY_PATH` | Path to Antigravity (`agy`) CLI executable |

</details>

<details>
<summary><b>Build &amp; signing options</b></summary>
<br />

```sh
# Build only (outputs to ./dist/Quota Bar.app)
./build.sh

# Custom bundle identifier or Developer ID signing identity
BUNDLE_ID="com.example.quota-bar" SIGN_IDENTITY="Developer ID Application: ..." ./build.sh --install

# Re-render Resources/AppIcon.png and Resources/AppIcon.icns from scripts/generate-icon.swift
./build.sh --regenerate-icon
```

</details>

## CLI Diagnostics

Quota Bar ships with built-in subcommands for verifying provider discovery, quota reads, and login-item registration:

```sh
BIN="/Applications/Quota Bar.app/Contents/MacOS/QuotaBar"

"$BIN" --print-config           # Show active config path and resolved CLI executables
"$BIN" --diagnose codex         # Test Codex / ChatGPT quota reading
"$BIN" --diagnose claude        # Test Claude quota reading
"$BIN" --diagnose antigravity   # Test Antigravity quota reading
"$BIN" --enable-login           # Register SMAppService launch-at-login
"$BIN" --login-status           # Check launch-at-login status
```

<details>
<summary><b>Project structure</b></summary>
<br />

```text
Sources/
├── Models.swift                       # Core quota & account data models
├── Config.swift                       # ~/.config/quota-bar/config.json & env loader
├── QuotaCommand.swift                 # Timeout-safe subprocess runner
├── StatusIconRenderer.swift           # Menu bar progress ring & label renderer
├── main.swift                         # App delegate, menu controller & CLI commands
└── Providers/
    ├── CodexQuotaProvider.swift       # Codex / ChatGPT provider
    ├── ClaudeQuotaProvider.swift      # Claude Cage provider
    └── AntigravityQuotaProvider.swift # Antigravity (agy) provider
Resources/
├── Info.plist
├── AppIcon.icns / AppIcon.png
└── Blossom.svg / Claude.svg / Gemini.svg
scripts/
└── generate-icon.swift                # Reproducible CoreGraphics icon generator
```

</details>

## FAQ

<details>
<summary><b>Does Quota Bar store API keys, tokens, or send network requests itself?</b></summary>
<br />

No. Quota Bar stores no credentials and makes no direct network calls. It only invokes the local CLI tools you already installed and authenticated on your Mac.

</details>

<details>
<summary><b>I only use one or two providers. How do I hide the others?</b></summary>
<br />

Set `"enabled": false` under the unused provider in `~/.config/quota-bar/config.json`. Quota Bar reloads the config file whenever you open its menu or refresh.

</details>

<details>
<summary><b>Why doesn't the icon appear on macOS 27 while Thaw is hiding other items?</b></summary>
<br />

macOS 27's menu bar restriction can skip apps running outside `/Applications/`. Make sure Quota Bar is installed at `/Applications/Quota Bar.app` (via `./build.sh --install`) and remove any older copy in `~/Applications/`.

</details>

<details>
<summary><b>How do I hide my email addresses before taking screenshots?</b></summary>
<br />

Set `"privacy": { "maskAccountEmails": true }` in `~/.config/quota-bar/config.json`. Account labels will automatically render as `a***@example.com`.

</details>

<details>
<summary><b>How do I uninstall Quota Bar?</b></summary>
<br />

Disable **Launch at Login** from the menu, quit Quota Bar, then delete `/Applications/Quota Bar.app` and (optionally) `~/.config/quota-bar`.

</details>

## License

Quota Bar is licensed under the [MIT License](./LICENSE).

<br />

<p align="center"><sub>Quota Bar is an independent open-source utility and is not affiliated with OpenAI, Anthropic, or Google. Their respective logos and product names are trademarks of their owners.</sub></p>
