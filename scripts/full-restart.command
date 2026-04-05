#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
bash "$SCRIPT_DIR/full-restart.sh"

echo
read -r -p "Press Enter to close..." _
