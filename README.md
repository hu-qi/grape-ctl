[中文](README.zh-CN.md) | English

# grape-ctl

Lightweight local control script for **Grape Worker** on macOS — filling the lifecycle gaps that upstream `start-worker.sh`, `grape-cli`, and `grape-kit` don't cover:

- `status`: live daemon/agent PID, uptime, active HTTPS connections, latest log timestamp, local `VERSION`, LaunchAgent `enabled/disabled` + `loaded/unloaded` state, and stale `~/.grape/upgrade_in_progress` marker warning
- `start`: safe foreground-to-background launch via `start-worker.sh`, with LaunchAgent double-run protection and stale upgrade marker notice
- `stop`: graceful stop (daemon loop first, then agent process) with `KILL` fallback and PID cleanup
- `restart` / `toggle`: convenient one-shot restart or state flip
- `logs`: follows `data/logs/devops-bot.log` when present (falls back to `data/worker.log`)

## Quick Start

Copy `grape-ctl.sh` into your Grape Worker directory (e.g. `~/grape`):

```bash
cp grape-ctl.sh ~/grape/grape-ctl.sh
chmod +x ~/grape/grape-ctl.sh
```

Optionally add a shell alias in `~/.zshrc` or `~/.bashrc`:

```bash
alias grape-server='~/grape/grape-ctl.sh'
```

## Usage

```bash
grape-ctl.sh status    # Show process, version, LaunchAgent, and upgrade-marker status
grape-ctl.sh start     # Start Worker in background (warns if LaunchAgent is loaded)
grape-ctl.sh stop      # Stop daemon + agent gracefully and clean PID files
grape-ctl.sh restart   # Stop then start
grape-ctl.sh toggle    # Flip between running and stopped
grape-ctl.sh logs      # Tail latest runtime log (devops-bot.log preferred)
```

## Environment Variables

All paths are derived dynamically with zero hardcoded user directories:

| Variable | Default | Purpose |
|---|---|---|
| `GRAPE_WORKER_DIR` | Script directory | Grape Worker installation directory containing `start-worker.sh` and `data/` |
| `GRAPE_CONFIG_DIR` | `$HOME/.grape` | Config directory containing `runtime.env` and `upgrade_in_progress` |
| `GRAPE_LAUNCHD_LABEL` | `com.gaf.grape-worker` | macOS LaunchAgent label checked by `status` and `start` |

## Disabling LaunchAgent Auto-Start (macOS)

If you prefer managing Grape Worker manually with `grape-ctl.sh` instead of auto-starting on login:

```bash
launchctl disable gui/$(id -u)/com.gaf.grape-worker
launchctl bootout gui/$(id -u)/com.gaf.grape-worker
```

To re-enable later:

```bash
launchctl enable gui/$(id -u)/com.gaf.grape-worker
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.gaf.grape-worker.plist
```

## License

MIT
