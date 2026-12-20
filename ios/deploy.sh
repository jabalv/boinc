#!/bin/bash
# Install the latest ios-boinc-arm64 CI artifact on the phone, restart the
# client in its own data directory and print its state. Fork-only experiment.
#
# Overrides: REPO, PHONE (ssh destination), SSH_KEY (identity file).
set -euo pipefail

REPO="${REPO:-jabalv/boinc}"
PHONE="${PHONE:-mobile@iphone7}"
# binaries only run from under /var/jb on this device; elsewhere they are killed.
# That includes project apps, so the data directory lives there too.
BIN=/var/jb/usr/local/bin
DATA=/var/jb/var/lib/boinc
SSH_OPTS=(-o BatchMode=yes ${SSH_KEY:+-i "$SSH_KEY"})

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

run="$(gh run list -R "$REPO" -w ios.yml -s success -L 1 --json databaseId --jq '.[0].databaseId')"
echo "deploying from run $run"
gh run download "$run" -R "$REPO" -n ios-boinc-arm64 -D "$tmp"
scp "${SSH_OPTS[@]}" "$tmp/boinc" "$tmp/boinccmd" "$PHONE:/var/mobile/"

ssh "${SSH_OPTS[@]}" "$PHONE" "
    sudo mkdir -p $DATA && sudo chown mobile $DATA && cd $DATA || exit 1
    $BIN/boinccmd --quit >/dev/null 2>&1 && sleep 3
    # projects publish Apple Silicon apps as arm64-apple-darwin; the client reports aarch64-apple-darwin
    [ -f cc_config.xml ] || echo '<cc_config><options><alt_platform>arm64-apple-darwin</alt_platform></options></cc_config>' > cc_config.xml
    # delete first: a binary overwritten in place keeps its old cached signature and is killed
    sudo rm -f $BIN/boinc $BIN/boinccmd &&
        sudo cp /var/mobile/boinc /var/mobile/boinccmd $BIN/ &&
        sudo chmod 755 $BIN/boinc $BIN/boinccmd &&
        rm /var/mobile/boinc /var/mobile/boinccmd || exit 1
    # the client verifies HTTPS against ca-bundle.crt in its data directory
    [ -f ca-bundle.crt ] || cp /var/jb/etc/ssl/certs/cacert.pem ca-bundle.crt
    (nohup $BIN/boinc --dir $DATA > client.log 2>&1 &)
    sleep 10
    $BIN/boinccmd --get_state
"
