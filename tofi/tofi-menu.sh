#!/bin/bash

cd ${HOME}/scripts/tofi
if [ -z $1 ]; then
  echo -n "Argument required. Available arguments are:"
  for i in $(find -type d); do
    i=$(echo $i | sed -E 's/^\.\/?//')
    echo "  $i"
  done
  cd ${HOME}/.private-scripts/tofi
  $(find -type d)
  for i in $(find -type d); do
    i=$(echo $i | sed -E 's/^\.\/?//')
    echo "  $i"
  done
  exit
fi
if [ ! -e $1 ]; then
  cd ${HOME}/.private-scripts/tofi
  if [ ! -e $1 ]; then
    echo "$PWD/$1 is not a tofi directory"
    exit
  fi
fi
cd $1

ITEMS=$(find ./ -executable -type f | sed -E 's/\.\///' | sort)
HEIGHT=$(echo $ITEMS | wc -l)
HEIGHT=$((HEIGHT+2))
HEIGHT=$((HEIGHT*40))

ACTION=$(echo $ITEMS | tofi --output $(swaymsg -t get_outputs | jq -r '.[] | select(.focused ).name') --ascii-input true --prompt-text "${1^}: " --height $HEIGHT --width 380 --config ${HOME}/.dotfiles/.config/tofi/center.toml)

[ "$ACTION" == '' ] && exit
./"$ACTION"
