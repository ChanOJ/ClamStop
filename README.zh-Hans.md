<p align="center">
  <img src="https://sleepsteward.mach73.eu/img/icon-256.png" width="128" height="128" alt="">
</p>

<h1 align="center">Sleep Steward</h1>

<!-- Translation of README.md: keep it in step with it. Lead: the app's About tagline; summary: docs/brand.md (section 5b). -->
<p align="center">
  <a href="README.md">English</a> |
  <a href="README.de.md">Deutsch</a> |
  <a href="README.es.md">Español</a> |
  <a href="README.fr.md">Français</a> |
  <a href="README.ja.md">日本語</a> |
  <a href="README.zh-Hans.md">简体中文</a>
</p>

精细调整 MacBook 在合盖、连接外接显示器或让耗时任务持续运行时的睡眠方式。

在 AI 代理、App 或命令工作时，或在你选择的时长内，你的 Mac 会保持唤醒，完成后可以进入睡眠。合上盖子可以让它进入睡眠，即使连接了外接显示器也一样；睡眠中的 Mac 还可以休眠，以节省电池。其余的交给规则和保护措施（温度、电源适配器、电池）处理。

一个 App 就能做到通常要好几个 App 才能做的事。免费，包含全部功能，并将一直免费。

需要 macOS 14 Sonoma 或更高版本（Apple 芯片或 Intel）。

网站：<https://sleepsteward.mach73.eu/zh-Hans/>

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="https://sleepsteward.mach73.eu/img/menu-settings-zh-Hans-dark.png">
  <img src="https://sleepsteward.mach73.eu/img/menu-settings-zh-Hans-light.png" width="440"
       alt="菜单栏下方的 Sleep Steward 菜单，然后是其设置窗口。菜单显示让 Mac 保持唤醒的项目（例如 Claude Code），以及&quot;保持唤醒&quot;、&quot;立即睡眠&quot;和&quot;立即休眠&quot;。设置的&quot;通用&quot;标签页：即使连接了显示器，合盖也会让 Mac 睡眠，1 小时后休眠。">
</picture>
</p>

<p align="center">
  <a href="#安装">安装</a> · <a href="docs/user-guide.md">用户指南（英文）</a> ·
  <a href="#常见问题">常见问题</a> ·
  <a href="#为功能投票">为功能投票</a> ·
  <a href="#许可证">许可证</a>
</p>

## 安装

> **官方下载渠道**：仅限[本仓库的发布版本](https://github.com/ChanOJ/SleepSteward/releases)和 Homebrew 的 [Sleep Steward tap](https://github.com/ChanOJ/homebrew-tap)。两者都经过签名和公证。

### Homebrew

Homebrew 只有在你信任来自其他 tap 的 cask 后才会加载它：

```bash
brew trust --cask chanoj/tap/sleep-steward
```

```bash
brew install --cask chanoj/tap/sleep-steward
```

### 下载

1. 从[最新发布版本](https://github.com/ChanOJ/SleepSteward/releases/latest)下载 `SleepSteward-<version>.dmg`。
2. 可选：下载旁边的 `.sha256` 文件并校验下载内容：

   ```bash
   cd ~/Downloads && shasum -a 256 -c SleepSteward-*.dmg.sha256
   ```

3. 打开 DMG，将 **Sleep Steward** 拖到 **Applications**。推出 DMG。

如需自行构建，请参阅 [Build from source](docs/building.md)（英文）。

### 首次打开

1. 从"应用程序"文件夹打开 Sleep Steward。发布版本经过签名和公证，因此 macOS 会正常打开；如果是自行构建的版本，请参阅 [Opening an unsigned build](docs/building.md#opening-an-unsigned-build)（英文）。
2. [允许后台服务](#允许后台服务)。
3. 开启 **登录时打开**（**App** 标签页）：Sleep Steward 仅在 App 运行时起作用。

### 允许后台服务

让 Mac 休眠需要管理员权限，因此 Sleep Steward 会安装一个小型后台服务，macOS 会请你批准。

1. 首次打开时，Sleep Steward 会注册该服务。设置窗口显示"正在等待在系统设置中批准"。
2. 点按 **打开系统设置…**，或打开 **系统设置 > 通用 > 登录项与扩展**（macOS 14 中为 **登录项**）。
3. 在 **后台App活动**（较早的 macOS 版本中为 **允许在后台**）下，打开 **Sleep Steward** 开关，使其变为蓝色，然后以管理员身份验证：

   <picture>
     <source media="(prefers-color-scheme: dark)" srcset="docs/images/allow-background-service-dark.png">
     <img src="docs/images/allow-background-service-light.png" width="444"
          alt="系统设置中要打开的 Sleep Steward 开关">
   </picture>

4. 此时 macOS 可能会退出 Sleep Steward：请从"应用程序"文件夹再次打开它。几秒钟内状态就会更新。

## 功能

- **合盖与休眠**：合上盖子时进入睡眠，即使连接了外接显示器也一样，然后在一段延迟后休眠；使用电池时可采用不同设置。
- **保持唤醒**：从菜单栏操作，可保持一段时间、直到某个时刻，或直到你手动关闭。
- **AI 代理**：通过钩子，在 Claude Code、Codex、Gemini CLI、Cursor 等代理工作时保持唤醒。
- **工作中的 App**：在所选 App 或命令工作时保持唤醒。
- **规则**：根据电源适配器、显示器和时间决定。
- **安全**：合盖期间监控温度、电源适配器、时长和电池。
- **诊断**：睡眠日志、睡眠报告、让 Mac 保持唤醒的项目、健康检查。

每项设置都在[用户指南](docs/user-guide.md)（英文）中有说明，还包括[命令行](docs/user-guide.md#command-line)和[卸载](docs/user-guide.md#uninstall)方法。代码结构见 [docs/architecture.md](docs/architecture.md)；如需参与贡献，请参阅 [CONTRIBUTING.md](CONTRIBUTING.md)（英文）。

## 常见问题

### 为什么连接外接显示器时，合盖后我的 MacBook 不睡眠？

MacBook 连接电源和外接显示器时，合盖后 macOS 仍让它保持唤醒（合盖模式）。系统设置中没有关闭此行为的选项。Sleep Steward 可以让 Mac 在合盖时立即进入睡眠。

### 如何让 Mac 合盖时保持唤醒？

在 Sleep Steward 菜单中选择 **保持唤醒** 并设定所需时长，为办公桌上的使用场景添加规则，或将 **合盖时** 设为 **按 macOS 默认行为**。如果 Mac 温度很高或电量不足，保护措施会停止保持唤醒。

### 为什么 MacBook 睡眠时还会掉电？

睡眠中的 Mac 仍为内存供电，并会不时为网络和维护而唤醒，因此几天后电池就会耗尽。休眠时，内存内容存储到磁盘，Mac 不再耗电。在搭载 Apple 芯片的 Mac 上，`pmset` 的待机延迟设置不起作用，因此 Sleep Steward 会自行让 Mac 休眠：在你选择的延迟（睡眠 5 分钟到 4 小时）之后，或在电量低时立即休眠。

### 如何在 Claude Code、Codex 或 Cursor 工作时让 Mac 保持唤醒？

在设置中打开 **AI 代理工作时保持唤醒**。Sleep Steward 会为代理添加钩子，在任一代理工作时让 Mac 保持唤醒，即使合上盖子也一样，完成后再让它进入睡眠。提供适用于 Claude Code、Codex、Gemini CLI、Antigravity、Cursor、GitHub Copilot CLI、Mistral Vibe 和 Kiro CLI 的钩子。

### 可以改用 `caffeinate` 或 `pmset` 吗？

可以，两者都随 macOS 提供：`caffeinate` 在命令运行期间让 Mac 保持唤醒，`pmset` 更改整个系统的睡眠设置。Sleep Steward 在菜单栏中完成这些操作，工作完成后自动停止，同时处理合盖和休眠，并在卸载时恢复它更改过的设置。

### 它适用于 MacBook Air、MacBook Pro 和台式 Mac 吗？

适用。支持搭载 Apple 芯片或 Intel 处理器、运行 macOS 14 Sonoma 或更高版本的 Mac。Mac mini、iMac、Mac Studio 和 Mac Pro 没有盖子：保持唤醒的用法相同，睡眠中的 Mac 会在你选择的延迟后休眠。

更多解答请见[网站的常见问题](https://sleepsteward.mach73.eu/zh-Hans/#faq)。

## 为功能投票

帮助决定接下来做什么：在 [Ideas](https://github.com/ChanOJ/SleepSteward/discussions/categories/ideas?discussions_q=is%3Aopen+sort%3Atop) 中，点按每项旁边的箭头，为你会用到的功能投票（需要 GitHub 账户）。缺少什么功能？请在那里用英文提出新想法。问题和错误请提交到 [Issues](https://github.com/ChanOJ/SleepSteward/issues)（英文）；安全问题请通过私密报告提交（[SECURITY.md](SECURITY.md)）。App 也链接到同一页面：**关于 > 为功能投票**。

## 许可证

MIT，参见 [LICENSE](LICENSE)。

为 AI 代理保持唤醒的功能借鉴了 Ishaan Chamoli 的 [clamshut](https://github.com/IshaanChamoli/clamshut)（MIT）中的想法和规则，更新功能使用 [Sparkle](https://sparkle-project.org)（MIT）：参见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
