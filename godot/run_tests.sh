#!/bin/sh
# Runs the GUT unit tests headless.
cd "$(dirname "$0")" && godot --headless --path . -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit "$@"
