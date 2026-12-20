#!/bin/bash
# Install the latest ios-boinc-arm64 CI artifact on the phone, restart the
# client in its own data directory and print its state. Fork-only experiment.
#
# Overrides: REPO, PHONE (ssh destination), SSH_KEY (identity file).
set -euo pipefail

REPO="${REPO:-jabalv/boinc}"
PHONE="${PHONE:-mobile@iphone7}"
# binaries only run from under /var/jb on this device; elsewhere they are killed
BIN=/var/jb/usr/local/bin
DATA=/var/mobile/boinc-data
SSH_OPTS=(-o BatchMode=yes ${SSH_KEY:+-i "$SSH_KEY"})

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

run="$(gh run list -R "$REPO" -w ios.yml -s success -L 1 --json databaseId --jq '.[0].databaseId')"
echo "deploying from run $run"
gh run download "$run" -R "$REPO" -n ios-boinc-arm64 -D "$tmp"
scp "${SSH_OPTS[@]}" "$tmp/boinc" "$tmp/boinccmd" "$PHONE:/var/mobile/"

ssh "${SSH_OPTS[@]}" "$PHONE" "
    mkdir -p $DATA && cd $DATA
    $BIN/boinccmd --quit >/dev/null 2>&1 && sleep 3
    sudo cp /var/mobile/boinc /var/mobile/boinccmd $BIN/ &&
        sudo chmod 755 $BIN/boinc $BIN/boinccmd &&
        rm /var/mobile/boinc /var/mobile/boinccmd || exit 1
    (nohup $BIN/boinc --dir $DATA > client.log 2>&1 &)
    sleep 10
    $BIN/boinccmd --get_state
"
