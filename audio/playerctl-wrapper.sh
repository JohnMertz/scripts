#!/usr/bin/env bash

[[ $1 == "stop" ]] && [[ "$(playerctl metadata --format='{{ playerName }}')" == 'ratune' ]] && pkill ratune || playerctl $@

