#!/usr/bin/env bash
# Ставит и запускает игру «BloodMoon: Dark Side» (папка l2). Если что-то не получилось, старый сайт остаётся как был.
set -uo pipefail
SRC="$(cd "$(dirname "$0")/.." && pwd)"
APP=/opt/l2
DATA=/var/lib/l2
mkdir -p "$APP" "$DATA"
id l2 >/dev/null 2>&1 || useradd --system --home "$APP" --shell /usr/sbin/nologin l2

# 1. сервер
rm -rf "$APP/src"
cp -r "$SRC/l2/src" "$SRC/l2/package.json" "$APP/"
rm -rf "$APP/site"; cp -r "$SRC/l2/site" "$APP/site"
[ -f "$SRC/admin.json" ] && cp "$SRC/admin.json" "$APP/admin.json" || true
mkdir -p "$APP/updates"
cp -r "$SRC/l2/updates/." "$APP/updates/" 2>/dev/null || true

# 2. клиент (браузер и приложение) собирает GitHub и кладёт в ветку l2-web
cd "$SRC"
if git fetch --quiet origin l2-web:refs/remotes/origin/l2-web 2>/dev/null; then
  NEW="$(git rev-parse origin/l2-web)"
  if [ "$NEW" != "$(cat "$DATA/webrev" 2>/dev/null)" ] || [ ! -f "$APP/web/index.html" ]; then
    rm -rf "$APP/web.new" && mkdir -p "$APP/web.new"
    git archive origin/l2-web | tar -x -C "$APP/web.new"
    rm -rf "$APP/web.old"
    [ -d "$APP/web" ] && mv "$APP/web" "$APP/web.old"
    mv "$APP/web.new" "$APP/web"
    # обновление для установленных приложений: свежий client-N.pck кладём в updates, старые убираем
    if ls "$APP"/web/client-*.pck >/dev/null 2>&1; then
      rm -f "$APP"/updates/client-*.pck
      cp "$APP"/web/client-*.pck "$APP/updates/"
      echo "Обновление для приложения: $(ls "$APP"/updates | grep '^client-')"
    fi
    echo "$NEW" > "$DATA/webrev"
    echo "Клиент обновлён: ${NEW:0:7}"
  fi
fi
if [ ! -f "$APP/web/index.html" ]; then
  echo "Клиент ещё не собран на GitHub, сайт остаётся прежним."
  exit 0
fi
chown -R l2:l2 "$DATA"

# 3. служба
cat > /etc/systemd/system/l2game.service <<UNIT
[Unit]
Description=Mir Rassveta game server
After=network.target

[Service]
User=l2
WorkingDirectory=$APP
Environment=HTTP_PORT=3000
Environment=GAME_PORT=7777
Environment=DATA_DIR=$DATA/data
Environment=WEB_DIR=$APP/web
Environment=UPDATES_DIR=$APP/updates
ExecStart=/usr/bin/env node src/index.js
Restart=always
RestartSec=3
NoNewPrivileges=true
ProtectSystem=strict
ReadWritePaths=$DATA
PrivateTmp=true

[Install]
WantedBy=multi-user.target
UNIT
mkdir -p "$DATA/data" && chown -R l2:l2 "$DATA"
systemctl daemon-reload

# 4. nginx: WebSocket, сжатие, размер диагностики (один раз, с проверкой)
SITE=/etc/nginx/sites-available/nordika
if [ -f "$SITE" ] && ! grep -q connection_upgrade "$SITE"; then
  cp "$SITE" "$SITE.bak-l2"
  echo 'map $http_upgrade $connection_upgrade { default upgrade; "" close; }' > /etc/nginx/conf.d/l2-ws.conf
  sed -i '/proxy_http_version 1.1;/a\        proxy_set_header Upgrade $http_upgrade;\n        proxy_set_header Connection $connection_upgrade;\n        proxy_read_timeout 3600s;' "$SITE"
  sed -i 's/client_max_body_size 64k/client_max_body_size 512k/' "$SITE"
  grep -q 'application/wasm' "$SITE" || sed -i '/gzip_types/ s/;$/ application\/wasm application\/octet-stream;/' "$SITE"
  if nginx -t >/dev/null 2>&1; then systemctl reload nginx; else cp "$SITE.bak-l2" "$SITE"; rm -f /etc/nginx/conf.d/l2-ws.conf; echo "nginx: настройка не подошла, возвращено как было"; fi
fi

# 5. запуск; переключение с игры про викингов, только если новая игра ответила
if [ ! -f "$DATA/switched" ]; then
  systemctl stop nordika 2>/dev/null || true
  systemctl enable l2game >/dev/null 2>&1
  systemctl restart l2game
  OK=0
  for i in $(seq 1 20); do
    if curl -fsS --max-time 2 http://127.0.0.1:3000/api/status >/dev/null 2>&1; then OK=1; break; fi
    sleep 1
  done
  if [ "$OK" = "1" ]; then
    systemctl disable nordika >/dev/null 2>&1 || true
    touch "$DATA/switched"
    echo "Сайт переключён на «BloodMoon: Dark Side». Данные викингов сохранены в /var/lib/nordika."
  else
    systemctl stop l2game; systemctl disable l2game >/dev/null 2>&1
    systemctl start nordika
    echo "Новая игра не ответила, оставлена прежняя."
    exit 1
  fi
else
  systemctl restart l2game
fi
