#!/usr/bin/env bash

# Flag file to suppress notifications
DND_FLAG=${HOME}/.local/state/no-mpris-notifications

# Start playerctld daemon if it is not already running to track latest players
[[ "$(pgrep playerctld)" == "" ]] && playerctld daemon

# Automatically pause all other players if a new player starts
previous_list=""
while sleep 1; do
  current_list=$(playerctl --list-all 2>/dev/null || true)
  current_state=$(playerctl status)

  mapfile -t players <<< "$current_list"
  leader=${players[0]}

  # Skip further actions if same players are in the same states
  [[ "$current_state" == "$previous_state" ]] && [[ "$current_list" == "$previous_list" ]] && continue

  # Skip further actions if nothing is playing
  [[ -z "$current_list" ]] && continue

  for player in "${players[@]:1}"; do
    status=$(playerctl --player="$player" status 2>/dev/null || true)
    if [[ "$status" == "Playing" ]]; then
      playerctl --player="$player" pause 2>/dev/null || true
      printf '%s Paused: %s\n' "$(date '+%F %T')" "$player"
    fi
  done

  # Skip further actions if same new player given priority but in a paused states
  previous_state=$current_state
  [[ "$current_state" != "Playing" ]] && [[ "$current_list" != "$previous_list" ]] && previous_list=$current_list && continue

  previous_list=$current_list

  # Send notification if not suppressed
  if [[ ! -e $DND_FLAG ]]; then
    NAME=${leader%.*}
    # Determine Icon
    # First use Art, if provided
    ICON="$(playerctl --player="$leader" metadata --format '{{ mpris:artUrl }}')"
    [[ ! -z $ICON ]] && ICON=${ICON#file://}
    [[ -z $ICON ]] && ICON=$(find ${HOME}/.local/share/icons/${ICON_THEME}/symbolic/ -name ${NAME}.svg | head -n 1)
    [[ -z $ICON ]] && ICON=$(find ${HOME}/.local/share/icons/${ICON_THEME}/ -name ${NAME}.svg | head -n 1)
    [[ -z $ICON ]] && ICON=$(find ${HOME}/.local/share/icons/${ICON_THEME}/symbolic/ -name multimedia-audio-player.svg | head -n 1)
    [[ -z $ICON ]] && ICON=$(find ${HOME}/.local/share/icons/${ICON_THEME}/symbolic/ -name mpi.svg | head -n 1)
    [[ ! -z $ICON ]] && ICON="--icon=$ICON"
    TITLE="${NAME^} $current_state"
    TEXT="$(playerctl --player="$leader" metadata --format '{{ xesam:artist }}')"
    [[ -z $TEXT ]] && TEXT="$(playerctl --player="$leader" metadata --format '{{ xesam:url }}' | cut -d'/' -f3)"
    [[ ! -z $TEXT ]] && TEXT="${TEXT}\n"
    TRACK="$(playerctl --player="$leader" metadata --format '{{ xesam:title }}')"
    [[ ! -z $TRACK ]] && TEXT="${TEXT}$TRACK" || TEXT=$TRACK
    [[ -z $NOTIFY_ID ]] && NOTIFY="" || NOTIFY="--replace-id=$NOTIFY_ID"
    NOTIFY_ID=$(notify-send -e $ICON --app-name=playerctld --category=mpris --print-id $NOTIFY --urgency=low "$TITLE" "$TEXT")
  fi
done

