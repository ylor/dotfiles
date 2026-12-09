#!/bin/sh
logdir="$HOME/Library/Logs/User/docker-puller"
mkdir -p "$logdir"
find "$logdir" -type f -mtime +30 -delete
exec > "$logdir/$(date +'%Y%m%d_%H%M%S').txt" 2>&1

cd "$HOME/Developer/stack"
docker=/usr/local/bin/docker

echo "Composing..."
$docker compose up --detach --remove-orphans && echo "Composed!"

echo "Pruning..."
$docker system prune --all --force && echo "Pruned!"
