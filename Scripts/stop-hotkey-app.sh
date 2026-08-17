#!/bin/zsh
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PROCESS_COMMANDS=(
    "$HOME/Applications/Precision Mapping.app/Contents/MacOS/wacom-map hotkey"
    "$HOME/Applications/Precision Mapping.app/Contents/MacOS/wacom-map"
    "$PROJECT_ROOT/.build/Precision Mapping.app/Contents/MacOS/wacom-map hotkey"
    "$PROJECT_ROOT/.build/Precision Mapping.app/Contents/MacOS/wacom-map"
    "$PROJECT_ROOT/.build/Precision Mapping Selector.app/Contents/MacOS/wacom-map hotkey"
    "$PROJECT_ROOT/.build/Precision Mapping Selector.app/Contents/MacOS/wacom-map"
)
FOUND_PROCESS=false

for PROCESS_COMMAND in "${PROCESS_COMMANDS[@]}"; do
    if /usr/bin/pgrep -f -x "$PROCESS_COMMAND" >/dev/null; then
        /usr/bin/pkill -TERM -f -x "$PROCESS_COMMAND"
        FOUND_PROCESS=true
    fi
done

if [[ "$FOUND_PROCESS" == true ]]; then
    echo "Precision Mapping received a safe stop request."
else
    echo "Precision Mapping is not running."
fi
