#!/bin/zsh
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
INSTALLED_APP_PATH="$HOME/Applications/Precision Mapping.app"
LAUNCH_AGENT_PATH="$HOME/Library/LaunchAgents/com.alexbush.WacomPrecisionMapping.plist"
USER_ID="$(/usr/bin/id -u)"
SERVICE_TARGET="gui/$USER_ID/com.alexbush.WacomPrecisionMapping"
TRASH_PATH="$HOME/.Trash"
UNINSTALL_STAMP="$(/bin/date +%Y%m%d-%H%M%S)"

/bin/launchctl bootout "$SERVICE_TARGET" 2>/dev/null || true
"$PROJECT_ROOT/Scripts/stop-hotkey-app.sh" >/dev/null

if [[ -d "$INSTALLED_APP_PATH" ]]; then
    /bin/mv "$INSTALLED_APP_PATH" "$TRASH_PATH/Precision Mapping-$UNINSTALL_STAMP.app"
fi
if [[ -f "$LAUNCH_AGENT_PATH" ]]; then
    /bin/mv "$LAUNCH_AGENT_PATH" "$TRASH_PATH/com.alexbush.WacomPrecisionMapping-$UNINSTALL_STAMP.plist"
fi

echo "Precision Mapping was stopped and moved to Trash."
