#!/bin/zsh
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_APP_PATH="$PROJECT_ROOT/.build/Precision Mapping.app"
INSTALLED_APP_PATH="$HOME/Applications/Precision Mapping.app"
INSTALLED_EXECUTABLE_PATH="$INSTALLED_APP_PATH/Contents/MacOS/wacom-map"
LAUNCH_AGENT_PATH="$HOME/Library/LaunchAgents/com.alexbush.WacomPrecisionMapping.plist"
LAUNCH_AGENT_TEMPLATE="$PROJECT_ROOT/AppResources/LaunchAgent.plist"
LOG_PATH="$HOME/Library/Logs/Precision Mapping.log"
USER_ID="$(/usr/bin/id -u)"
SERVICE_TARGET="gui/$USER_ID/com.alexbush.WacomPrecisionMapping"

"$PROJECT_ROOT/Scripts/build-selector-app.sh" >/dev/null
/bin/launchctl bootout "$SERVICE_TARGET" 2>/dev/null || true
"$PROJECT_ROOT/Scripts/stop-hotkey-app.sh" >/dev/null

/bin/mkdir -p "$HOME/Applications" "$HOME/Library/LaunchAgents" "$HOME/Library/Logs"
/usr/bin/ditto "$BUILD_APP_PATH" "$INSTALLED_APP_PATH"
/bin/cp "$LAUNCH_AGENT_TEMPLATE" "$LAUNCH_AGENT_PATH"
/usr/libexec/PlistBuddy -c "Set :ProgramArguments:0 $INSTALLED_EXECUTABLE_PATH" "$LAUNCH_AGENT_PATH"
/usr/libexec/PlistBuddy -c "Set :StandardOutPath $LOG_PATH" "$LAUNCH_AGENT_PATH"
/usr/libexec/PlistBuddy -c "Set :StandardErrorPath $LOG_PATH" "$LAUNCH_AGENT_PATH"
/usr/bin/plutil -lint "$LAUNCH_AGENT_PATH" >/dev/null
/bin/launchctl bootstrap "gui/$USER_ID" "$LAUNCH_AGENT_PATH"

echo "Installed: $INSTALLED_APP_PATH"
echo "Starts automatically at login via: $LAUNCH_AGENT_PATH"
echo "Menu-bar icon: scope"
