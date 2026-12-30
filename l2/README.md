# Сервер «BloodMoon: Dark Side» (Interlude-подобная игра)

Свой игровой сервер без внешних зависимостей (нужен только Node.js 20+).

Запуск: `node src/index.js`
Проверка: `node test/e2e.js` (поднимает сервер, проходит весь путь игрока по TCP и WebSocket)

Настройки через переменные окружения: `HTTP_PORT` (8080), `GAME_PORT` (7777), `GAME_HOST`, `SERVER_NAME`, `RATE_XP` (10), `DATA_DIR`, `UPDATES_DIR`, `WEB_DIR`.

- `src/` сервер, `web/` сайт и браузерный клиент (сюда кладётся экспорт Godot), `updates/` файлы для окна «Обновление».
- Протокол описан в `PROTOCOL.md`.
- Файлы аккаунтов и персонажей лежат в `data/db.json`, журналы клиентов в `data/diag/`.
