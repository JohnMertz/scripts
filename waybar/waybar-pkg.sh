#!/bin/bash

# TODO: upgradeable isn't actually updating at the moment for sway-atomic

# Identify OS and Variant
OS="$(grep '^ID=' /etc/os-release | cut -d= -f2)"
VARIANT="$(grep '^VARIANT_ID=' /etc/os-release | cut -d= -f2)"
if [ -n "$VARIANT" ]; then
  OS="${OS}-${VARIANT}"
fi
# Build log file for upgradeable package counts/errors
COUNT_FILE="$HOME/.local/state/upgradeable"
if [ -f "/run/.containerenv" ] || [ -f "/.dockerenv" ]; then
  COUNT_FILE="$COUNT_FILE.$(echo "$HOSTNAME" | cut -d'.' -f1)"
fi

# Build command
CMD=${0//pkg/pkg-$OS}

# Log error if command does not exist and exit
if [ ! -f "$CMD" ]; then
  echo "0" > "$COUNT_FILE"
  echo '{"text": "󰈜", "tooltip": "ERROR: unsupported OS/variant '$OS' due to missing script: $CMD", "class": "error"}'
  exit
fi

# Run appropriate script from same path as this one
$CMD "$@"
