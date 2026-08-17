#!/bin/zsh
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_PATH="$PROJECT_ROOT/.build/Precision Mapping.app"

"$PROJECT_ROOT/Scripts/build-selector-app.sh" >/dev/null
/usr/bin/open -W -n "$APP_PATH" --args select "$@"
