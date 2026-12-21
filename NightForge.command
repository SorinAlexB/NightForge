#!/bin/sh
set -eu
cd "$(dirname "$0")"
for py in python3 /opt/homebrew/bin/python3 "$HOME/.pyenv/shims/python3"; do
    if "$py" -c 'import sys; sys.exit(sys.version_info < (3, 11))' 2>/dev/null; then
        if [ "$#" -gt 0 ]; then exec "$py" -m nightforge "$@"; fi
        "$py" -m nightforge setup || true
        printf '\nPress Return to close. '
        read -r answer
        exit 0
    fi
done
echo "Python 3.11 or newer is required."
exit 1
