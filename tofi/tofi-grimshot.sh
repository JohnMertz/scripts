#!/usr/bin/env bash
# vim: set ts=2 sw=2 expandtab :

SAVE="Save:"
[ -z $1 ] || [ "$1" == "copy" ] && SAVE="Copy:"

cd ${HOME}/scripts/tofi/grimshot

if [[ "$(swaymsg -t get_outputs | jq length)" == 1 ]]; then
  OPTIONS="$(find ./ -type f -exec basename {} \; | grep -v 'All Outputs' | sort)"
else
  OPTIONS="$(find ./ -type f -exec basename {} \; | sort)"
fi

INPUT=$(echo "$OPTIONS" | ${HOME}/.local/bin/tofi --output $(swaymsg -t get_outputs | jq -r '.[] | select(.focused ).name') --prompt-text $SAVE --height 200 --width 380 --config ${HOME}/.dotfiles/.config/tofi/center.toml)

[ "$INPUT" == '' ] && exit

[ "$SAVE" == 'Save:' ] && "./$INPUT" save || "./$INPUT" copy
