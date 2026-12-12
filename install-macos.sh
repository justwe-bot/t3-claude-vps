#!/usr/bin/env bash
set -euo pipefail

ROOT="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
PYTHON_BIN="${PYTHON_BIN:-python3}"
CONFIG_FILE="$ROOT/bridge-config.local.json"

SSH_HOST=""
NODE_EXECUTABLE=""
REMOTE_CLAUDE=""
REMOTE_NODE=""
REMOTE_ROOT=""
REMOTE_WORKSPACE_ROOT=""
T3_HOME=""
SHIM_DIR=""
UNINSTALL=0
STATUS_ONLY=0
OFFLINE=0

usage() {
  cat <<'EOF'
Usage: ./install-macos.sh [options]

Options:
  --ssh-host <alias>              SSH host alias (required if bridge-config.local.json does not exist)
  --node-executable <path>        Local Node.js 24+ executable (auto-detected if omitted)
  --remote-claude <path>          Remote Claude CLI path on VPS
  --remote-node <path>            Remote Node.js 24+ path on VPS
  --remote-root <path>            Remote bridge root on VPS
  --remote-workspace-root <path>  Remote workspace root on VPS
  --t3-home <dir>                 T3 Code home directory (default: ~/.t3)
  --shim-dir <dir>                Neutral shim directory (default: ~/.claude-vps/shim)
  --offline                       Pass --offline to native shim install/status
  --status                        Print T3 native integration status and exit
  --uninstall                     Uninstall T3 native registration and disable local bridge
  -h, --help                      Show this help
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --ssh-host) SSH_HOST="${2:?missing value for --ssh-host}"; shift 2 ;;
    --node-executable) NODE_EXECUTABLE="${2:?missing value for --node-executable}"; shift 2 ;;
    --remote-claude) REMOTE_CLAUDE="${2:?missing value for --remote-claude}"; shift 2 ;;
    --remote-node) REMOTE_NODE="${2:?missing value for --remote-node}"; shift 2 ;;
    --remote-root) REMOTE_ROOT="${2:?missing value for --remote-root}"; shift 2 ;;
    --remote-workspace-root) REMOTE_WORKSPACE_ROOT="${2:?missing value for --remote-workspace-root}"; shift 2 ;;
    --t3-home) T3_HOME="${2:?missing value for --t3-home}"; shift 2 ;;
    --shim-dir) SHIM_DIR="${2:?missing value for --shim-dir}"; shift 2 ;;
    --offline) OFFLINE=1; shift ;;
    --status) STATUS_ONLY=1; shift ;;
    --uninstall) UNINSTALL=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
  esac
done

resolve_local_node() {
  if [ -n "$NODE_EXECUTABLE" ]; then
    printf '%s\n' "$NODE_EXECUTABLE"
    return 0
  fi
  if [ -f "$CONFIG_FILE" ]; then
    local configured
    configured="$("$PYTHON_BIN" "$ROOT/installer/bridge_config.py" --node 2>/dev/null || true)"
    if [ -n "$configured" ] && [ -x "$configured" ]; then
      printf '%s\n' "$configured"
      return 0
    fi
  fi
  for candidate in /opt/homebrew/bin/node /usr/local/bin/node "$(command -v node 2>/dev/null || true)"; do
    if [ -n "$candidate" ] && [ -x "$candidate" ]; then
      local major
      major="$("$candidate" -p "process.versions.node.split('.')[0]" 2>/dev/null || echo 0)"
      if [ "${major:-0}" -ge 24 ] 2>/dev/null; then
        printf '%s\n' "$candidate"
        return 0
      fi
    fi
  done
  echo "Node.js 24+ is required. Install it (e.g. brew install node) or pass --node-executable <path>." >&2
  return 1
}

T3_ARGS=()
[ -n "$T3_HOME" ] && T3_ARGS+=(--t3-home "$T3_HOME")
[ -n "$SHIM_DIR" ] && T3_ARGS+=(--shim-dir "$SHIM_DIR")
[ "$OFFLINE" -eq 1 ] && T3_ARGS+=(--offline)

NODE_BIN="$(resolve_local_node)"

if [ "$STATUS_ONLY" -eq 1 ]; then
  exec "$NODE_BIN" "$ROOT/t3-native/manage-native.mjs" status ${T3_ARGS[@]+"${T3_ARGS[@]}"}
fi

if [ "$UNINSTALL" -eq 1 ]; then
  "$NODE_BIN" "$ROOT/t3-native/manage-native.mjs" uninstall ${T3_ARGS[@]+"${T3_ARGS[@]}"}
  "$PYTHON_BIN" "$ROOT/installer/disable.py"
  exit 0
fi

if [ ! -f "$CONFIG_FILE" ]; then
  if [ -z "$SSH_HOST" ]; then
    echo "bridge-config.local.json not found. Pass --ssh-host <alias> to configure first." >&2
    exit 1
  fi
  CFG_ARGS=(--ssh-host "$SSH_HOST" --t3-only --node-executable "$NODE_BIN")
  [ -n "$REMOTE_CLAUDE" ] && CFG_ARGS+=(--remote-claude "$REMOTE_CLAUDE")
  [ -n "$REMOTE_NODE" ] && CFG_ARGS+=(--remote-node "$REMOTE_NODE")
  [ -n "$REMOTE_ROOT" ] && CFG_ARGS+=(--remote-root "$REMOTE_ROOT")
  [ -n "$REMOTE_WORKSPACE_ROOT" ] && CFG_ARGS+=(--remote-workspace-root "$REMOTE_WORKSPACE_ROOT")
  "$PYTHON_BIN" "$ROOT/installer/configure.py" "${CFG_ARGS[@]}"
fi

"$PYTHON_BIN" "$ROOT/installer/bridge_config.py" --check-roots
"$PYTHON_BIN" "$ROOT/installer/prepare-local.py"
"$PYTHON_BIN" "$ROOT/installer/deploy-transaction.py"
"$NODE_BIN" "$ROOT/t3-native/manage-native.mjs" install ${T3_ARGS[@]+"${T3_ARGS[@]}"}

echo "Installed Claude VPS for macOS T3 Code. Check with: $NODE_BIN $ROOT/t3-native/manage-native.mjs status"
