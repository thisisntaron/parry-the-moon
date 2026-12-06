#!/bin/bash
# Sends the newest 3DS build from this repo to your 3DS over Wi-Fi.
#
# On the 3DS: open the Homebrew Launcher, start "ftpd", and read the address it shows,
# something like 192.168.1.23 (port 5000). Then on your Mac, from this folder:
#
#   ./tools/send3ds.sh 192.168.1.23
#
# It pulls the latest build from GitHub first, then uploads every file in builds/
# to the 3ds folder on the SD card.

set -e

if [ -z "$1" ]; then
	echo "Usage: ./tools/send3ds.sh <3DS address, like 192.168.1.23>"
	exit 1
fi

IP="$1"
PORT="${2:-5000}"

cd "$(dirname "$0")/.."

echo "Getting the latest build..."
git pull --ff-only

shopt -s nullglob
files=(builds/*.3dsx builds/*.smdh)
if [ ${#files[@]} -eq 0 ]; then
	echo "No builds found in builds/."
	exit 1
fi

for f in "${files[@]}"; do
	name="$(basename "$f")"
	echo "Sending $name..."
	curl --silent --show-error --ftp-create-dirs --max-time 60 -T "$f" "ftp://$IP:$PORT/3ds/$name"
done

echo "Done. Open the Homebrew Launcher on the 3DS to run it."
