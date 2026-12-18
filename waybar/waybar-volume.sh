#!/bin/bash

# Wrapper for Pulseaudio for simpler use with Waybar

# Read it and weep...
function usage {
  cat <<EOF

$0 [sink-up|sink-down|source-up|source-down|set-sink|set-source|mute-sink|mute-source] <value> [--force]

              Return current sink volume when no argument is provided
sink-up <value>      Default 10 (percent)
sink-down <value>    Default 10 (percent)
source-up <value>    Default 10 (percent)
source-down <value>  Default 10 (percent)
set-sink <value>     Value is required (percent)
set-source <value>   Value is required (percent)
mute-sink            Default 'toggle'. Also supports 'yes', 'no'
mute-source          Default 'toggle'. Also supports 'yes', 'no'

--force              Un-mute on volume change
EOF
  rm $LOCK
  exit
}

# Prevent multiple simultaneous actions with a lock file
LOCK=/tmp/volume-lock
[ -e $LOCK ] && echo "LOCKED" && exit || touch $LOCK

# Discover ICON directory
[[ -d ${HOME}/.local/share/icons ]] && ICON_DIR=${HOME}/.local/share/icons/ || ICON_DIR=/usr/share/icons/

CATEGORY="volume"
SINK=$(pactl get-default-sink)
SINK_DESC="$(pactl list sinks | grep -A1 $SINK | tail -n1 | cut -d'"' -f2)"
SOURCE=$(pactl get-default-source)
SOURCE_DESC="$(pactl list sources | grep -A1 $SOURCE | tail -n1 | cut -d'"' -f2)"

# Detect current volume
VOLUME=$(pactl get-sink-volume $SINK | head -n 1 | awk '{print $5}' | sed 's/%//')
SENSITIVITY=$(pactl get-source-volume $SOURCE | head -n 1 | awk '{print $5}' | sed 's/%//')

# Detect current muted status of output
MUTE=$(pactl get-sink-mute $SINK | awk '{print $2}')

# Track notification ID so that we can update the same notification instead of making a new one
ID_FILE="/tmp/$CATEGORY-notification"
if [ -e $ID_FILE ]; then
  NOTIFY_ID=$(cat $ID_FILE)
  # Remove file if it does not contain a valid ID
  [ -z $NOTIFY_ID ] && rm $ID_FILE
fi

# If there is no ID yet, omit from notify-send command
[[ -z $NOTIFY_ID ]] && NOTIFY_ID="" || NOTIFY_ID=" -r $NOTIFY_ID"

## Prepare output text and action based on argument

# If no argument is given, just get current volume
if [ -z $1 ]; then
  ACTION="get-sink-volume $SINK"

# 'mute-sink' will mute output device
elif [[ "$1" == 'mute-sink' ]]; then
  ACTION="set-sink-mute $SINK"

# 'mute-source' will mute input device
elif [[ "$1" == 'mute-source' ]]; then
  CATEGORY="microphone"
  ACTION="set-source-mute $SOURCE"

# If already muted and action is not to unmute, exit early
elif [[ $MUTE == "yes" ]]; then
  if [[ "$FORCE" == 0 ]]; then
    NOTIFY_ID=$(notify-send -e --app-name=waybar-volume --category=$CATEGORY --urgency=low --icon=${HOME}/.local/share/icons/Gruvbox/48x48@2x/status/notification-audio-volume-off.svg -p ${NOTIFY_ID} -t 1000 Muted "Ignoring change")
    sleep 1
    echo $NOTIFY_ID >$ID_FILE
    rm $LOCK
    exit
  else
    pactl set-sink-mute $SINK no
  fi

# 'sink-up' increases volume of output
elif [[ "$1" == 'sink-up' ]]; then
  ACTION="set-sink-volume $SINK"

# 'sink-down' decreases volume of output
elif [[ "$1" == 'sink-down' ]]; then
  ACTION="set-sink-volume $SINK"

# 'source-up' increases volume of output
elif [[ "$1" == 'source-up' ]]; then
  ACTION="set-source-volume $SOURCE"

# 'sink-down' decreases volume of output
elif [[ "$1" == 'source-down' ]]; then
  ACTION="set-source-volume $SOURCE"

# 'set-sink' updates volume of output to precise value
elif [[ "$1" == 'set-sink' ]]; then
  ACTION="set-sink-volume $SINK"

# 'set-source' updates volume of output to precise value
elif [[ "$1" == 'set-source' ]]; then
  ACTION="set-source-volume $SOURCE"

# all other arguments print 'usage' help menu
else
  usage
fi

FORCE=0
## Handle default actions if no second argument is given
if [ -z $2 ]; then

  # exit with 'usage' help menu if 'set-sink' provided without value
  [ "$1" == 'set-sink' ] && usage

  # exit with 'usage' help menu if 'set-source' provided without value
  [ "$1" == 'set-source' ] && usage

  # default to 'toggle' action if 'mute' provided without second argument
  if [ "$1" == 'mute-sink' ] || [ "$1" == 'mute-source' ]; then
    ACTION="${ACTION} toggle"

  # If first argument was 'up' treat as increment value
  elif [ "$1" == 'sink-up' ]; then
    # Try to increment by 10%
    ((VOLUME += 10))
    # Clamp to 150% if this is exceeded
    [[ $VOLUME -gt 150 ]] && VOLUME=150
    ACTION="${ACTION} ${VOLUME}%"

  # If first argument was 'sink-down' treat as decrement value
  elif [ "$1" == 'sink-down' ]; then
    # Try to increment by 10%
    ((VOLUME -= 10))
    # Clamp to 0% if this is exceeded
    [[ $VOLUME -lt 0 ]] && VOLUME=0
    ACTION="${ACTION} ${VOLUME}%"

  # If first argument was 'up' treat as increment value
  elif [ "$1" == 'source-up' ]; then
    # Try to increment by 10%
    ((SENSITIVITY += 10))
    # Clamp to 150% if this is exceeded
    [[ $SENSITIVITY -gt 100 ]] && SENSITIVITY=100
    ACTION="${ACTION} ${SENSITIVITY}%"

  # If first argument was 'sink-down' treat as decrement value
  elif [ "$1" == 'source-down' ]; then
    # Try to increment by 10%
    ((SENSITIVITY -= 10))
    # Clamp to 0% if this is exceeded
    [[ $SENSITIVITY -lt 0 ]] && SENSITIVITY=0
    ACTION="${ACTION} ${SENSITIVITY}%"

  fi

## Handle second arguments when provided
else

  if [ "$1" == 'mute-sink' ] || [ "$1" == 'mute-source' ]; then
    # 'mute' actions expect 'yes', 'no' or 'toggle'
    if [ "$2" == 'yes' ] || [ "$2" == 'no' ] || [ "$2" == 'toggle' ]; then
      ACTION="${ACTION} $2"
    # All other arguement fail with 'usage' help menu
    else
      usage
    fi

  elif [ "$1" == 'sink-up' ]; then
    # 'sink-up' expects a numeric second argument
    if [[ "$2" == '--force' ]]; then
      FORCE=1
    elif [[ $2 =~ ^[0-9]+$ ]]; then
      # Attempt to increment by second argument
      ((VOLUME += $2))
      # Clamp to 150% if this is exceeded
      [[ $VOLUME -gt 150 ]] && VOLUME=150
      ACTION="${ACTION} ${VOLUME}%"
    # non-numerals fail with 'usage' help menu
    else
      usage
    fi

  elif [ "$1" == 'sink-down' ]; then
    # 'sink-down' expects a numeric second argument
    if [[ "$2" == '--force' ]]; then
      FORCE=1
    elif [[ $2 =~ ^[0-9]+$ ]]; then
      # Attempt to increment by second argument
      ((VOLUME -= $2))
      # Clamp to 150% if this is exceeded
      [[ $VOLUME -lt 0 ]] && VOLUME=0
      ACTION="${ACTION} ${VOLUME}%"
    # non-numerals fail with 'usage' help menu
    else
      usage
    fi

  elif [ "$1" == 'source-up' ]; then
    # 'source-up' expects a numeric second argument
    if [[ "$2" == '--force' ]]; then
      FORCE=1
    elif [[ $2 =~ ^[0-9]+$ ]]; then
      # Attempt to increment by second argument
      ((SENSITIVITY += $2))
      # Clamp to 100% if this is exceeded
      [[ $SENSITIVITY -gt 100 ]] && SENSITIVITY=100
      ACTION="${ACTION} ${SENSITIVITY}%"
    # non-numerals fail with 'usage' help menu
    else
      usage
    fi

  elif [ "$1" == 'source-down' ]; then
    # 'source-down' expects a numeric second argument
    if [[ "$2" == '--force' ]]; then
      FORCE=1
    elif [[ $2 =~ ^[0-9]+$ ]]; then
      # Attempt to increment by second argument
      ((SENSITIVITY -= $2))
      # Clamp to 150% if this is exceeded
      [[ $SENSITIVITY -lt 0 ]] && SENSITIVITY=0
      ACTION="${ACTION} ${SENSITIVITY}%"
    # non-numerals fail with 'usage' help menu
    else
      usage
    fi

  elif [ "$1" == 'set-sink' ]; then
    # 'set-sink' expects a numeric second argument
    if [[ "$2" =~ '^[0-9]+$' ]]; then
      # Attempt to volume to second argument
      VOLUME=$2
      # Clamp to 0% if below
      [[ $VOLUME -lt 0 ]] && VOLUME=0
      # Clamp to 150% if above
      [[ $VOLUME -gt 150 ]] && VOLUME=150
      ACTION="${ACTION} ${VOLUME}"
    # non-numerals fail with 'usage' help menu
    else
      usage
    fi

  elif [ "$1" == 'set-source' ]; then
    # 'set-source' expects a numeric second argument
    if [[ "$2" =~ '^[0-9]+$' ]]; then
      # Attempt to volume to second argument
      SENSITIVITY=$2
      # Clamp to 0% if below
      [[ $SENSITIVITY -lt 0 ]] && SENSITIVITY=0
      # Clamp to 100% if above
      [[ $SENSITIVITY -gt 100 ]] && SENSITIVITY=100
      ACTION="${ACTION} ${SENSITIVITY}"
    # non-numerals fail with 'usage' help menu
    else
      usage
    fi

  fi
fi

if [[ ! -z $3 ]] && [[ "$3" == '--force' ]]; then
  FORCE=1
fi

# Apply action
pactl $ACTION >/dev/null

# Fetch new mute state
MUTE_SINK=$(pactl get-sink-mute $SINK | awk '{print $2}')

# Assign appropriate icon based on new volume value
if [[ $VOLUME -eq 0 ]] || [[ $MUTE_SINK == "yes" ]]; then
  ICON="muted"
elif [[ $VOLUME -le 34 ]]; then
  ICON="low"
elif [[ $VOLUME -le 67 ]]; then
  ICON="medium"
elif [[ $VOLUME -le 100 ]]; then
  ICON="high"
else
  ICON="overamplified"
fi

# Automatic lookup is too slow. Just hard code this
#ICON=$(find $ICON_DIR -name audio-volume-${ICON}-symbolic.svg | head -n 1)
ICON=${HOME}/.local/share/icons/Gruvbox/Gruvbox-Plus-Light/status/symbolic/audio-volume-${ICON}-symbolic.svg

# Unique notifications if the action was to toggle mute
if [ "$1" == 'mute-source' ]; then
  MUTE_SOURCE=$(pactl get-source-mute $SOURCE | awk '{print $2}')
  if [ "$MUTE_SOURCE" == "yes" ]; then
    ICON=${HOME}/.local/share/icons/Gruvbox/Gruvbox-Plus-Light/status/symbolic/microphone-sensitivity-none-symbolic.svg
    echo $ICON
    NOTIFY_ID=$(notify-send -e --app-name=waybar-volume --category=$CATEGORY --urgency=low --hint=int:value:0 --icon=$ICON -p ${NOTIFY_ID} -t 1000 "$SOURCE_DESC" muted)
  else
    if [[ $SENSITIVITY -eq 0 ]]; then
      ICON="muted"
    elif [[ $SENSITIVITY -le 33 ]]; then
      ICON="low"
    elif [[ $SENSITIVITY -le 67 ]]; then
      ICON="medium"
    else
      ICON="high"
    fi
    ICON=${HOME}/.local/share/icons/Gruvbox/Gruvbox-Plus-Light/status/symbolic/microphone-sensitivity-${ICON}-symbolic.svg
    echo $ICON
    NOTIFY_ID=$(notify-send -e --app-name=waybar-volume --category=$CATEGORY --urgency=low --hint=int:value:$SENSITIVITY --icon=$ICON -p ${NOTIFY_ID} -t 1000 "$SOURCE_DESC" ${SENSITIVITY}%)
  fi

elif [ "$1" == 'mute-sink' ] && [ "$MUTE_SINK" == "yes" ]; then
  NOTIFY_ID=$(notify-send -e --app-name=waybar-volume --category=$CATEGORY --urgency=low --hint=int:value:0 --icon=$ICON -p ${NOTIFY_ID} -t 1000 "$SINK_DESC" muted)

# If sink action, provide volume
elif [ "$1" == 'set-sink' ] || [ "$1" == "sink-up" ] || [ "$1" == "sink-down" ]; then
  NOTIFY_ID=$(notify-send -e --app-name=waybar-volume --category=$CATEGORY --urgency=low --hint=int:value:$VOLUME --icon=$ICON -p ${NOTIFY_ID} -t 1000 "$SINK_DESC" ${VOLUME}%)

# Otherwise provide sensitivity
else
  NOTIFY_ID=$(notify-send -e --app-name=waybar-volume --category=$CATEGORY --urgency=low --hint=int:value:$VOLUME --icon=$ICON -p ${NOTIFY_ID} -t 1000 "$SOURCE_DESC" ${SENSITIVITY}%)
fi

# Update notification ID
echo $NOTIFY_ID >$ID_FILE

# Clean up lockfile
rm $LOCK
