<p align="center">
  <a href="./README.md">English</a> · <strong>简体中文</strong>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="./.github/readme/banner-dark.svg" />
    <img src="./.github/readme/banner-light.svg" width="440" alt="Quota Bar" />
  </picture>
</p>

<p align="center">
  <strong>原生 macOS AI 订阅额度菜单栏监控工具。轻量、零凭据存储、开箱即用。</strong>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-13%2B-10b981?style=flat-square&logo=apple&logoColor=white&labelColor=1f2433" alt="macOS 13+" />
  <img src="https://img.shields.io/badge/Swift-6-f05138?style=flat-square&logo=swift&logoColor=white&labelColor=1f2433" alt="Swift 6" />
  <img src="https://img.shields.io/badge/Arch-arm64%20%7C%20x86__64-3b8cff?style=flat-square&labelColor=1f2433" alt="Universal arm64 | x86_64" />
  <a href="./LICENSE"><img src="https://img.shields.io/badge/license-MIT-3b8cff?style=flat-square&labelColor=1f2433" alt="License MIT" /></a>
</p>

<p align="center">
  <a href="#快速开始"><strong>快速开始</strong></a> ·
  <a href="#核心特性">核心特性</a> ·
  <a href="#配置说明">配置说明</a> ·
  <a href="#命令行诊断">命令行</a> ·
  <a href="#常见问题">常见问题</a> ·
  <a href="#开源协议">开源协议</a>
</p>

<br />

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="./.github/readme/hero-zh-dark.svg" />
    <img src="./.github/readme/hero-zh-light.svg" width="100%" alt="Quota Bar 菜单栏与下拉面板预览" />
  </picture>
</p>

<br />

**Quota Bar** 将 **ChatGPT / Codex**、**Claude** 与 **Antigravity（Gemini & 3P）** 的 5 小时进度环与 7 日剩余百分比直接常驻在 macOS 顶部菜单栏。纯 Swift 6 + AppKit 原生编写，无 Electron 开销、无后台浏览器、不保存任何私有凭据。

> [!NOTE]
> Quota Bar 以只读方式聚合你本机已登录 CLI 工具的额度快照。只需在 `~/.config/quota-bar/config.json` 中启用你实际使用的数据源即可。

## 核心特性

### 零凭据存储，纯本地只读聚合

Quota Bar 自身不保存任何 API Key、Token 或 Cookie，也不直接发起网络鉴权。它通过带超时保护的匿名管道读取本机 CLI 的 JSON 输出，自动完成多账号加权汇总与重置倒计时换算。

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="./.github/readme/feature-arch-zh-dark.svg" />
    <img src="./.github/readme/feature-arch-zh-light.svg" width="100%" alt="Quota Bar 数据流：本地 CLI、安全子进程读取、额度聚合引擎、原生菜单栏渲染" />
  </picture>
</p>

### 通用配置、隐私脱敏与 macOS 27 / Thaw 原生适配

状态栏图标使用固定的 `NSStatusItem.autosaveName` 与静态无障碍标识（`QuotaBar`），数值刷新时不会引起标识变化，可与 **Thaw**、**Ice**、**Bartender** 等菜单栏管理软件稳定配合；支持一键开启邮箱脱敏，截图录屏无隐私顾虑。

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="./.github/readme/feature-compat-zh-dark.svg" />
    <img src="./.github/readme/feature-compat-zh-light.svg" width="100%" alt="通用配置、邮箱脱敏、固定状态栏标识与 Thaw / Ice 兼容" />
  </picture>
</p>

## 快速开始

运行环境要求：**macOS 13.0 及以上**、Xcode Command Line Tools（`xcrun swiftc`），以及至少一个已登录的本地 CLI 数据源（Codex/ChatGPT 使用 `magpie`，Claude 使用 `cage`，Antigravity 使用 `agy`）。

```sh
git clone https://github.com/Nwflower/quota-bar.git
cd quota-bar
chmod +x build.sh

# 编译 Apple Silicon + Intel 通用包并安装到 /Applications/Quota Bar.app
./build.sh --install
open -a "Quota Bar"
```

> [!TIP]
> 在 **macOS 27** 上配合 **Thaw**（Standard 隐藏模式）使用时，请务必安装到系统级目录 `/Applications/Quota Bar.app` 而非 `~/Applications/`。macOS 27 在隐藏其他菜单栏图标时，可能会拒绝绘制位于 `/Applications/` 之外的应用图标。

## 配置说明

默认情况下，Quota Bar 会自动在 `PATH`、`/Applications`、`/opt/homebrew/bin`、`/usr/local/bin` 与 `~/.local/bin` 中发现对应 CLI。

如需关闭未使用的平台、指定自定义 CLI 路径、调整刷新频率或开启邮箱脱敏，可将 [`config.example.json`](./config.example.json) 复制到 `~/.config/quota-bar/config.json`：

```sh
mkdir -p ~/.config/quota-bar
cp config.example.json ~/.config/quota-bar/config.json
```

<details>
<summary><b>config.json 示例与环境变量</b></summary>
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

环境变量优先级高于 `config.json`：

| 环境变量 | 说明 |
| --- | --- |
| `QUOTA_BAR_CONFIG` | 自定义 `config.json` 文件路径 |
| `QUOTA_BAR_CODEX_PATH` | Codex / Magpie CLI 可执行文件路径 |
| `QUOTA_BAR_CLAUDE_PATH` | Claude Cage CLI 可执行文件路径 |
| `QUOTA_BAR_ANTIGRAVITY_PATH` | Antigravity (`agy`) CLI 可执行文件路径 |

</details>

<details>
<summary><b>构建与签名选项</b></summary>
<br />

```sh
# 仅构建（产物输出至 ./dist/Quota Bar.app）
./build.sh

# 自定义 Bundle ID 或使用 Developer ID 正式签名
BUNDLE_ID="com.example.quota-bar" SIGN_IDENTITY="Developer ID Application: ..." ./build.sh --install

# 从 scripts/generate-icon.swift 重新生成 AppIcon.png 与 AppIcon.icns
./build.sh --regenerate-icon
```

</details>

## 命令行诊断

内置命令行子命令，方便快速排查路径、数据源输出与开机自启状态：

```sh
BIN="/Applications/Quota Bar.app/Contents/MacOS/QuotaBar"

"$BIN" --print-config           # 查看生效的配置路径及解析到的 CLI 路径
"$BIN" --diagnose codex         # 测试 Codex / ChatGPT 额度读取
"$BIN" --diagnose claude        # 测试 Claude 额度读取
"$BIN" --diagnose antigravity   # 测试 Antigravity 额度读取
"$BIN" --enable-login           # 注册开机自启（SMAppService）
"$BIN" --login-status           # 查看开机自启状态
```

<details>
<summary><b>项目结构</b></summary>
<br />

```text
Sources/
├── Models.swift                       # 额度与账号核心模型
├── Config.swift                       # ~/.config/quota-bar/config.json 与环境变量加载
├── QuotaCommand.swift                 # 带超时保护的子进程执行器
├── StatusIconRenderer.swift           # 菜单栏圆环与百分比绘制
├── main.swift                         # 应用入口、菜单栏控制器与 CLI 命令
└── Providers/
    ├── CodexQuotaProvider.swift       # Codex / ChatGPT 数据源
    ├── ClaudeQuotaProvider.swift      # Claude Cage 数据源
    └── AntigravityQuotaProvider.swift # Antigravity (agy) 数据源
Resources/
├── Info.plist
├── AppIcon.icns / AppIcon.png
└── Blossom.svg / Claude.svg / Gemini.svg
scripts/
└── generate-icon.swift                # 可复现的 CoreGraphics 图标生成脚本
```

</details>

## 常见问题

<details>
<summary><b>Quota Bar 会保存我的 API Key、Cookie 或上传数据吗？</b></summary>
<br />

不会。Quota Bar 本身不存储任何密钥或账号凭据，也不会主动向第三方服务器发请求，仅读取本机已登录 CLI 的输出结果。

</details>

<details>
<summary><b>我只用了其中一两家平台，怎么关闭其他的？</b></summary>
<br />

在 `~/.config/quota-bar/config.json` 中将不需要的 provider 设为 `"enabled": false` 即可。打开菜单或点击刷新时会自动重新加载配置。

</details>

<details>
<summary><b>在 macOS 27 上开启 Thaw 隐藏图标后，为什么看不到 Quota Bar？</b></summary>
<br />

macOS 27 在启用菜单栏限制时会跳过不在 `/Applications/` 目录下的应用。请通过 `./build.sh --install` 安装到 `/Applications/Quota Bar.app`，并删掉 `~/Applications/` 里的旧副本。

</details>

<details>
<summary><b>截图或分享时怎么隐藏账号邮箱？</b></summary>
<br />

在 `~/.config/quota-bar/config.json` 中设置 `"privacy": { "maskAccountEmails": true }`，下拉菜单里的账号会自动脱敏为 `a***@example.com`。

</details>

<details>
<summary><b>如何彻底卸载？</b></summary>
<br />

在菜单栏取消勾选「登录时自动启动」并退出应用，然后删除 `/Applications/Quota Bar.app` 以及 `~/.config/quota-bar`（可选）即可。

</details>

## 开源协议

Quota Bar 基于 [MIT License](./LICENSE) 开源。

<br />

<p align="center"><sub>Quota Bar 为独立开源工具，与 OpenAI、Anthropic 及 Google 无关。相关图标与品牌名称归各自所有者所有。</sub></p>
