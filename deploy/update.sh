#!/usr/bin/env bash
# Ручное обновление: bash deploy/update.sh (обычно не нужно, игра обновляется сама из GitHub).
set -euo pipefail
SRC="$(cd "$(dirname "$0")/.." && pwd)"
if [ ! -f /var/lib/l2/switched ]; then
  cp -r "$SRC/server.js" "$SRC/admin.js" "$SRC/backup.js" "$SRC/admin.json" "$SRC/package.json" "$SRC/public" /opt/nordika/
  systemctl restart nordika
fi
bash "$SRC/deploy/l2.sh" || echo "l2: не удалось, см. вывод выше"
echo "Обновлено."
