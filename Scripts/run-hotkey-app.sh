#!/bin/zsh
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
INSTALLED_APP_PATH="$HOME/Applications/Precision Mapping.app"
DEVELOPMENT_APP_PATH="$PROJECT_ROOT/.build/Precision Mapping.app"
USER_ID="$(/usr/bin/id -u)"
SERVICE_TARGET="gui/$USER_ID/com.alexbush.WacomPrecisionMapping"

if [[ -d "$INSTALLED_APP_PATH" ]]; then
    if /bin/launchctl print "$SERVICE_TARGET" >/dev/null 2>&1; then
        /bin/launchctl kickstart "$SERVICE_TARGET"
    else
        /usr/bin/open "$INSTALLED_APP_PATH" --args hotkey "$@"
    fi
else
    "$PROJECT_ROOT/Scripts/build-selector-app.sh" >/dev/null
    APP_PATH="$DEVELOPMENT_APP_PATH"
    /usr/bin/open "$APP_PATH" --args hotkey "$@"
fi

echo "Precision Mapping is listening for Control-Option-Command-P."
