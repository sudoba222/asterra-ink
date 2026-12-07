#!/bin/sh
# Runs on the server: pull the latest main and rebuild the containers.
# Install once (README "Deploy on a server"):
#   sudo install -m 755 /opt/asterra/deploy/asterra-deploy.sh /usr/local/bin/asterra-deploy
# GitHub Actions runs it through a forced-command SSH key; you can also run `asterra-deploy` by hand.
set -eu
APP_DIR="${ASTERRA_DIR:-/opt/asterra}"
exec 9>/var/lock/asterra-deploy.lock
flock 9
cd "$APP_DIR"
echo "== $(date) deploying"
git pull --ff-only
docker compose up -d --build --remove-orphans
docker image prune -f
echo "== done"
