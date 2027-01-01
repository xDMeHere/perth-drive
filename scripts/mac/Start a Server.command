#!/bin/sh
# Runs Perth Drive as a server with no window of the game. Friends join with the code it prints. Close this window to stop.
cd "$(dirname "$0")" || exit 1
"./Perth Drive.app/Contents/MacOS/Godot" --headless -- --server --router
