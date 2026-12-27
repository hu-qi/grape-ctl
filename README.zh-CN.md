中文 | [English](README.md)

# grape-ctl

用于管理 macOS 上 **Grape Worker** 的轻量本机控制脚本，补齐上游 `start-worker.sh`、`grape-cli` 和 `grape-kit` 未覆盖的本机生命周期能力：

- `status`：查看守护进程/Agent PID、运行时长、HTTPS 连接数、最近日志时间、本地 `VERSION`、LaunchAgent 自启动状态（`enabled/disabled`、`loaded/unloaded`），以及 `~/.grape/upgrade_in_progress` 残留告警
- `start`：通过 `start-worker.sh` 后台启动，内置 LaunchAgent 防双开检测与升级残留标记提醒
- `stop`：先停守护循环、再停 Agent 进程（超时自动 `KILL`），并清理 PID 文件
- `restart` / `toggle`：一键重启或切换启停状态
- `logs`：优先实时跟踪 `data/logs/devops-bot.log`（不存在时自动回退至 `data/worker.log`）

## 快速开始

将 `grape-ctl.sh` 复制到你的 Grape Worker 目录（例如 `~/grape`）：

```bash
cp grape-ctl.sh ~/grape/grape-ctl.sh
chmod +x ~/grape/grape-ctl.sh
```

可选：在 `~/.zshrc` 或 `~/.bashrc` 中配置 alias：

```bash
alias grape-server='~/grape/grape-ctl.sh'
```

## 用法

```bash
grape-ctl.sh status    # 查看进程、版本、LaunchAgent 与升级残留标记状态
grape-ctl.sh start     # 后台启动 Worker（若 LaunchAgent 已加载会提示防双开）
grape-ctl.sh stop      # 优雅停止守护进程与 Agent 并清理 PID 文件
grape-ctl.sh restart   # 先停再启
grape-ctl.sh toggle    # 运行中则停止，已停止则启动
grape-ctl.sh logs      # 跟踪最新运行日志（优先 devops-bot.log）
```

## 环境变量

脚本不包含任何硬编码个人路径，所有路径均动态推导，并支持通过环境变量覆盖：

| 变量 | 默认值 | 说明 |
|---|---|---|
| `GRAPE_WORKER_DIR` | 脚本所在目录 | 包含 `start-worker.sh` 与 `data/` 的 Grape Worker 安装目录 |
| `GRAPE_CONFIG_DIR` | `$HOME/.grape` | 包含 `runtime.env` 与 `upgrade_in_progress` 的配置目录 |
| `GRAPE_LAUNCHD_LABEL` | `com.gaf.grape-worker` | `status` 与 `start` 检查的 macOS LaunchAgent label |

## 禁用 macOS 开机自启动

如果你希望完全由 `grape-ctl.sh` 手动管理 Grape Worker，而不在登录时自动拉起：

```bash
launchctl disable gui/$(id -u)/com.gaf.grape-worker
launchctl bootout gui/$(id -u)/com.gaf.grape-worker
```

后续如需恢复自启动：

```bash
launchctl enable gui/$(id -u)/com.gaf.grape-worker
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.gaf.grape-worker.plist
```

## 许可证

MIT
