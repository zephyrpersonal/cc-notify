# 🔔 cc-notify

[English](README.md) | [简体中文](README.zh-CN.md)

通过 macOS 原生通知增强您的 **Claude Code** 体验。当 Claude 需要您的注意或完成长时间运行的任务时，立即获取提醒。

## 🌟 特性

- **事件驱动通知**：自动触发 Claude Code 的 `Notification` 和 `Stop` 钩子（hooks）。
- **零外部依赖**：使用 `/usr/bin/osascript` 的纯 JXA (JavaScript for Automation) 实现。无需 `node`、`python` 或 `jq`。
- **点击交互聚焦**：可选集成 `terminal-notifier`，允许您点击通知立即重新聚焦到您的终端（支持 iTerm2, Terminal.app, Warp, VS Code 等）。
- **智能摘要**：自动从会话转录（transcript）中提取 `Stop` 事件前的最后一次用户请求，提供更有意义的上下文。
- **安全安装**：提供可靠的安装和卸载脚本，安全地将配置合并到您的 `~/.claude/settings.json` 中。

## 📋 环境要求

- **macOS** (已在 Monterey 及更高版本测试)
- 已安装并配置 **Claude Code**

## 🚀 安装方法

### 选项 1：一键远程安装（推荐）

在终端中运行以下命令直接从仓库安装：

```bash
curl -fsSL https://raw.githubusercontent.com/zephyrpersonal/cc-notify/main/remote-install.sh | bash
```

### 选项 2：本地安装

如果您希望手动克隆仓库：

```bash
git clone https://github.com/zephyrpersonal/cc-notify.git
cd cc-notify
./install.sh
```

> **注意**：安装完成后，请重启 Claude Code。它可能会要求您审查并批准新的钩子。您可以在 Claude Code 中运行 `/hooks` 来验证。

## 🛠 配置说明

通知器可以通过环境变量进行高度定制。您可以在 shell 配置文件中设置这些变量，或者直接在 `~/.claude/settings.json` 的钩子命令中设置。

| 环境变量 | 描述 | 默认值 |
| :--- | :--- | :--- |
| `NOTIFIER_TITLE` | 通知中显示的标题 | `Claude Code` |
| `NOTIFIER_SOUND` | 通知播放的声音 | `Glass` |
| `NOTIFIER_TIMEOUT` | 自动消失超时时间（秒） | `10` |
| `NOTIFIER_FOCUS_TERMINAL` | 点击时聚焦的终端应用 | *自动检测* |
| `NOTIFIER_USE_TERMINAL_NOTIFIER` | 强制使用 terminal-notifier | `auto` |
| `NOTIFIER_DEBUG` | 启用调试日志到文件 | `0` |
| `NOTIFIER_SUMMARY_MAX_LINES` | 任务摘要的最大行数 | `3` |
| `NOTIFIER_TRANSCRIPT_TAIL_BYTES` | 从转录中读取摘要的字节数 | `51200` (50KB) |

### 自定义钩子命令

要应用特定设置，请编辑 `~/.claude/settings.json`：

```json
"Notification": [
  {
    "matcher": "*",
    "hooks": [
      {
        "type": "command",
        "command": "NOTIFIER_TITLE='我的 Claude' NOTIFIER_SOUND='Morphy' ~/.cc-notify/notify.sh"
      }
    ]
  }
]
```

## 🔍 工作原理

本项目利用了原生 **Claude Code Hooks** 系统：
- 当发生 `Notification` 事件（如权限提示、空闲警报）时，Claude 将 JSON 负载通过管道传递给 `notify.sh`。
- 当发生 `Stop` 事件时，脚本解析事件数据，定位项目转录文件，并提取最后一次用户提示，以显示刚刚完成的任务内容。
- 脚本使用 **JXA** 处理这些数据，并通过 `osascript` 调用 macOS 通知中心 API。

## 🖱 点击聚焦增强

默认情况下，通过 AppleScript 发送的 macOS 原生通知是不具备交互性的。为了实现 **点击聚焦**（即点击通知时自动切换回终端），请安装 `terminal-notifier`：

```bash
brew install terminal-notifier
```

脚本将自动检测并使用它来提供交互式体验。

## 🗑 卸载

要完全移除通知器并清理 Claude Code 设置：

```bash
~/.cc-notify/uninstall.sh
```

## ❓ 常见问题排查

- **没有通知出现？**
  - 请确保在 macOS 系统设置中，已为 **terminal-notifier**（或您的终端应用）启用了“通知”。
  - 通过设置 `NOTIFIER_DEBUG=1` 并检查 `~/.cc-notify/notifier-debug.log` 来查看调试日志。
- **钩子没有运行？**
  - 在 Claude Code 中运行 `/hooks` 查看它们是否处于活动状态。您可能需要手动授权它们。

## 📄 开源协议

MIT License。详情请参阅代码仓库。
