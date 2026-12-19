#!/usr/bin/env bash
# Каждые 3 минуты смотрит, появились ли в GitHub новые файлы игры. Если да, обновляет игру.
set -euo pipefail
SRC="$(cd "$(dirname "$0")/.." && pwd)"
cd "$SRC"
git fetch --quiet origin
git fetch --quiet origin l2-web:refs/remotes/origin/l2-web 2>/dev/null || true
LOCAL="$(git rev-parse HEAD)"
REMOTE="$(git rev-parse '@{u}')"
WEB="$(git rev-parse origin/l2-web 2>/dev/null || echo none)"
SEEN="$(cat /var/lib/l2/webrev 2>/dev/null || echo none)"
if [ "$LOCAL" != "$REMOTE" ]; then
  git merge --ff-only --quiet '@{u}'
  bash "$SRC/deploy/update.sh"
  echo "Обновлено до $(git rev-parse --short HEAD)"
elif [ "$WEB" != "none" ] && [ "$WEB" != "$SEEN" ]; then
  bash "$SRC/deploy/update.sh"
  echo "Обновлён клиент игры"
fi
