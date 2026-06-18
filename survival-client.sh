#!/bin/sh
printf '\033c\033]0;%s\a' survival-client
base_path="$(dirname "$(realpath "$0")")"
"$base_path/survival-client.x86_64" "$@"
