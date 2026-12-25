#!/bin/sh
# Starts the server on Linux. Use:  GODOT=/path/to/godot sh start_server.sh
GODOT="${GODOT:-godot}"
DIR="$(cd "$(dirname "$0")" && pwd)"
[ -d "$DIR/.godot" ] || "$GODOT" --headless --path "$DIR" --import
exec "$GODOT" --headless --path "$DIR" -- --server --data="$DIR/server_data"
