#!/bin/bash

tofi-drun --output $(swaymsg -t get_outputs | jq -r '.[] | select(.focused ).name') --prompt-text "Run: " --width 750 --height 80% --config ${HOME}/.dotfiles/.config/tofi/center.toml
