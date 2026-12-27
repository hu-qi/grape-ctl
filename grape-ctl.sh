#!/usr/bin/env bash
# Grape Worker 一键启停（macOS）
# 用法: grape-ctl.sh start|stop|restart|status|toggle|logs
set -u

DIR="${GRAPE_WORKER_DIR:-$(cd "$(dirname "$0")" && pwd)}"
CONFIG_DIR="${GRAPE_CONFIG_DIR:-$HOME/.grape}"
LAUNCHD_LABEL="${GRAPE_LAUNCHD_LABEL:-com.gaf.grape-worker}"
DAEMON_PID_FILE="$DIR/data/worker.pid"
AGENT_PID_FILE="$DIR/data/worker.agent.pid"
LOG="$DIR/data/worker.log"
BOT_LOG="$DIR/data/logs/devops-bot.log"
OUT="$DIR/data/worker.out"
UPGRADE_MARKER="$CONFIG_DIR/upgrade_in_progress"
VERSION_FILE="$DIR/VERSION"
AGENT_MATCH="src.domains.runtime.engine.agent"
DAEMON_MATCH="start-worker.sh"

say() { printf '%s\n' "$*"; }
alive() { [ -n "${1:-}" ] && kill -0 "$1" 2>/dev/null; }
cmdline() { ps -p "$1" -o command= 2>/dev/null; }
read_pid() { [ -f "$1" ] && tr -dc '0-9' < "$1"; }

cwd_of() { lsof -a -p "$1" -d cwd -Fn 2>/dev/null | sed -n 's/^n//p'; }

is_agent() { alive "${1:-}" && cmdline "$1" | grep -q "$AGENT_MATCH"; }
is_daemon() { alive "${1:-}" && cmdline "$1" | grep -q "$DAEMON_MATCH"; }

find_agent() {
  local p
  p=$(read_pid "$AGENT_PID_FILE")
  if is_agent "$p"; then printf '%s' "$p"; return; fi
  for p in $(pgrep -f "$AGENT_MATCH" 2>/dev/null); do
    [ "$(cwd_of "$p")" = "$DIR" ] && { printf '%s' "$p"; return; }
  done
}

find_daemon() {
  local p
  p=$(read_pid "$DAEMON_PID_FILE")
  if is_daemon "$p"; then printf '%s' "$p"; return; fi
  for p in $(pgrep -f "$DAEMON_MATCH" 2>/dev/null); do
    [ "$(cwd_of "$p")" = "$DIR" ] && { printf '%s' "$p"; return; }
  done
}

server_url() {
  [ -f "$CONFIG_DIR/runtime.env" ] && sed -n 's/^RUNTIME_SERVER_URL=//p' "$CONFIG_DIR/runtime.env" | head -1
}

launchd_state() {
  command -v launchctl >/dev/null 2>&1 || { printf 'n/a'; return; }
  local uid enabled loaded
  uid=$(id -u)
  enabled=$(launchctl print-disabled "gui/${uid}" 2>/dev/null | grep -F "\"${LAUNCHD_LABEL}\"" | sed -n 's/.*=>[[:space:]]*\([a-z]*\).*/\1/p' | head -1)
  [ -n "$enabled" ] || enabled="unknown"
  if launchctl list "$LAUNCHD_LABEL" >/dev/null 2>&1; then
    loaded="loaded"
  else
    loaded="unloaded"
  fi
  printf '%s (%s)' "$enabled" "$loaded"
}

launchd_loaded() {
  command -v launchctl >/dev/null 2>&1 && launchctl list "$LAUNCHD_LABEL" >/dev/null 2>&1
}

uptime_of() { ps -p "$1" -o etime= 2>/dev/null | tr -d ' '; }

recent_ts() {
  local f ts
  for f in "$BOT_LOG" "$LOG"; do
    ts=$(tail -1 "$f" 2>/dev/null | sed -n 's/.*"ts": "\([^"]*\)".*/\1/p')
    [ -n "$ts" ] && { printf '%s' "$ts"; return; }
  done
}

local_version() {
  [ -f "$VERSION_FILE" ] && tr -d '[:space:]' < "$VERSION_FILE"
}

active_log() {
  if [ -f "$BOT_LOG" ]; then
    printf '%s' "$BOT_LOG"
  else
    printf '%s' "$LOG"
  fi
}

conn_count() {
  [ -n "${1:-}" ] || { printf '0'; return; }
  lsof -nP -a -p "$1" -iTCP -sTCP:ESTABLISHED 2>/dev/null | grep -c ':443' || true
}

print_meta() {
  local ver
  ver=$(local_version)
  [ -n "$ver" ] && say "  版本     : $ver"
  command -v launchctl >/dev/null 2>&1 && say "  自启动   : $(launchd_state)  [$LAUNCHD_LABEL]"
  if [ -f "$UPGRADE_MARKER" ]; then
    say "  ⚠ 升级标记残留 : $UPGRADE_MARKER ($(tr -d '[:space:]' < "$UPGRADE_MARKER"))"
  fi
}

status() {
  local d a n
  d=$(find_daemon); a=$(find_agent)
  say "Grape Worker 状态"
  if [ -z "$d$a" ]; then
    say "  ● 已停止"
    print_meta
    return 1
  fi
  say "  ● 运行中"
  n=0
  [ -n "$d" ] && say "  守护进程 : $d  (已运行 $(uptime_of "$d"))"
  [ -n "$a" ] && say "  Agent    : $a  (已运行 $(uptime_of "$a"))"
  if [ -n "$a" ]; then
    n=$(conn_count "$a")
    say "  服务端   : $(server_url)  (${n} 条连接)"
  fi
  say "  最近日志 : $(recent_ts)"
  print_meta
  [ "$n" -gt 0 ] 2>/dev/null || say "  ⚠ 尚未连上服务端（可能正在重连）"
}

do_start() {
  local a d
  d=$(find_daemon); a=$(find_agent)
  if [ -n "$d$a" ]; then
    say "已在运行，无需启动。"
    status; return 0
  fi
  if launchd_loaded; then
    say "⚠ 检测到 LaunchAgent ($LAUNCHD_LABEL) 已加载；为避免双开，请先用 launchctl bootout gui/$(id -u)/$LAUNCHD_LABEL 卸载后再手动启动，或直接通过 launchctl kickstart 启动。"
    return 1
  fi
  if [ -f "$UPGRADE_MARKER" ]; then
    say "⚠ 检测到残留升级标记: $UPGRADE_MARKER（如确认当前无升级在跑，可手动删除）"
  fi
  mkdir -p "$DIR/data"
  printf '\n=== [%s] start via grape-ctl ===\n' "$(date '+%F %T')" >> "$OUT"
  nohup "$DIR/start-worker.sh" >> "$OUT" 2>&1 &
  disown || true
  say "启动中，等待连接服务端..."
  local i
  for i in $(seq 1 45); do
    a=$(find_agent)
    if [ -n "$a" ] && [ "$(conn_count "$a")" -gt 0 ]; then
      say "启动完成。"
      status; return 0
    fi
    sleep 1
  done
  say "⚠ 45 秒内未确认连接，请查看 $OUT 与 $LOG"
  status; return 1
}

do_stop() {
  local d a i
  d=$(find_daemon); a=$(find_agent)
  if [ -z "$d$a" ]; then
    say "当前未运行。"
    rm -f "$DAEMON_PID_FILE" "$AGENT_PID_FILE" 2>/dev/null
    return 0
  fi
  # 必须先杀守护循环，否则子进程会被 5s 后重启
  [ -n "$d" ] && kill -TERM "$d" 2>/dev/null
  [ -n "$a" ] && kill -TERM "$a" 2>/dev/null
  for i in $(seq 1 15); do
    [ -z "$(find_daemon)$(find_agent)" ] && break
    sleep 1
  done
  d=$(find_daemon); a=$(find_agent)
  if [ -n "$d$a" ]; then
    say "优雅退出超时，强制结束..."
    [ -n "$d" ] && kill -KILL "$d" 2>/dev/null
    [ -n "$a" ] && kill -KILL "$a" 2>/dev/null
    sleep 1
  fi
  if [ -z "$(find_daemon)$(find_agent)" ]; then
    rm -f "$DAEMON_PID_FILE" "$AGENT_PID_FILE" 2>/dev/null
    say "已停止。"
    return 0
  fi
  say "⚠ 仍有进程残留，请手动检查：pgrep -fl '$AGENT_MATCH'"
  return 1
}

case "${1:-status}" in
  start)   do_start ;;
  stop)    do_stop ;;
  restart) do_stop; do_start ;;
  toggle)  if [ -n "$(find_daemon)$(find_agent)" ]; then do_stop; else do_start; fi ;;
  status)  status ;;
  logs)
    log_file=$(active_log)
    say "正在查看日志: $log_file"
    tail -n 80 -f "$log_file"
    ;;
  -h|--help|help)
    say "用法: $(basename "$0") {start|stop|restart|status|toggle|logs}"
    ;;
  *) say "未知命令: $1"; say "用法: $(basename "$0") {start|stop|restart|status|toggle|logs}"; exit 2 ;;
esac
