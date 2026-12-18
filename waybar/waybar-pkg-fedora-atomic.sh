#!/bin/bash

COUNTFILE=${HOME}/.local/state/$(hostname)-upgradeable
COUNT=0
REBOOT=""

function count() {
  RESULTS="`rpm-ostree upgrade --check 2> /dev/null | grep Diff: | sed 's/.*\([0-9][0-9]*\).*/\1/'`"
  COUNT=0
  for i in $RESULTS; do
    i=`echo $i | sed 's/;//'`
    let COUNT=$COUNT+$i
  done
}

REBOOT="$(rpm-ostree status | grep Diff | sed -r 's/.*Diff: //')"

if [ -e $COUNTFILE ] && [[ "$(date +%s) - $(stat -c %Y -- $COUNTFILE)" -gt 3600 ]]; then
  echo $COUNTFILE is older than 1h. Forcing refresh. >2&
  rm $COUNTFILE
fi

if [ "$1" == 'bar' ]; then
  if [ ! -e $COUNTFILE ]; then
    count
    echo $COUNT > $COUNTFILE
  else
    COUNT=`cat $COUNTFILE`
  fi
  if [[ "$COUNT" -gt 0 ]]; then
    echo '{"text": "⭳'$COUNT'", "tooltip": "'$COUNT' updates available (right-click to download)", "class": "updateable"}'
  elif [ "$REBOOT" ]; then
    echo '{"text": "↻", "tooltip": "'$REBOOT' (right-click to reboot)", "class": "needs-reboot"}'
  else
    echo '{"text": "🗹", "tooltip": "Up-to-date (click to check again)", "class": "up-to-date"}'
  fi
elif [ "$SUDO_USER" != '' ]; then
  echo "Don't run with sudo. Run normally, but with a sudoer user"
elif [ $UID -eq 0 ]; then
  echo "Don't run as root. Run normally, but with a sudoer user"
elif [ "$1" == 'upgrade' ]; then
  if [ "$REBOOT" ]; then
    ACTION=$(notify-send --wait --category=package-updates --icon=${HOME}/.local/share/icons/Gruvbox/Gruvbox-Plus-Light/apps/symbolic/packages-app-symbolic.svg --action=Reboot "Package Updates" "$REBOOT")
    [ $ACTION ] && systemctl reboot
  else
    notify-send -e --category=package-updates --icon=${HOME}/.local/share/icons/Gruvbox/Gruvbox-Plus-Light/apps/symbolic/packages-app-symbolic.svg "Package Updates" "Installing updates...\nwait for another notification"
    sudo rpm-ostree upgrade
    count
    echo $COUNT > $COUNTFILE
    flatpak --user upgrade -y
    flatpak --user uninstall --unused -y
    $0 upgrade
  fi
elif [ "$1" == 'update' ]; then
  notify-send -e --category=package-updates --icon=${HOME}/.local/share/icons/Gruvbox/Gruvbox-Plus-Light/apps/symbolic/packages-app-symbolic.svg "Package Updates" "Checking for updates...\nwait for another notification"
  count
  echo $COUNT > $COUNTFILE
  if [[ "$COUNT" -gt 0 ]]; then
    ACTION=$(notify-send --wait --category=package-updates --icon=${HOME}/.local/share/icons/Gruvbox/Gruvbox-Plus-Light/apps/symbolic/packages-app-symbolic.svg --action=Install "Package Updates" "$COUNT updates available")
    [ $ACTION ] && $0 upgrade
  else
    notify-send --category=package-updates --icon=${HOME}/.local/share/icons/Gruvbox/Gruvbox-Plus-Light/apps/symbolic/packages-app-symbolic.svg "Package Updates" "Already up-to-date"
  fi
else
  echo "Missing argument: update, upgrade, bar"
fi

