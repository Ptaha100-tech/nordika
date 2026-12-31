'use strict';
const path = require('path');
module.exports = {
  httpPort: +process.env.HTTP_PORT || 8080,       // вход, обновления, диагностика, WebSocket
  gamePort: +process.env.GAME_PORT || 7777,       // игровой TCP (для приложения)
  gameHost: process.env.GAME_HOST || '127.0.0.1', // что отдаём клиенту в списке серверов
  wsPath: process.env.WS_PATH || '/ws',
  dataDir: process.env.DATA_DIR || path.join(__dirname, '..', 'data'),
  updatesDir: process.env.UPDATES_DIR || path.join(__dirname, '..', 'updates'),
  siteDir: process.env.SITE_DIR || path.join(__dirname, '..', 'site'),
  webDir: process.env.WEB_DIR || path.join(__dirname, '..', 'web'),
  serverName: process.env.SERVER_NAME || 'BloodMoon: Dark Side',
  rates: { xp: +process.env.RATE_XP || 10, drop: +process.env.RATE_DROP || 5 },
  tickMs: 100,
  // герои-боты (помечены значком у ника и в окне героя); BOTS=0 выключает
  bots: process.env.BOTS === '0' ? [] : (process.env.BOT_NAMES ? process.env.BOT_NAMES.split(',').map(s => s.trim()).filter(Boolean) : [
    '…::ЗаЯц₪ без ₪уШей::…', '₪ЛиЧн0сТь₪', '₩âӍâḦ', 'ℳελσℳαη', 'ℬℴИℋ', 'ТАЩЕР', 'Bamnup', 'ＫＯＫＯС', '♔Царь♔', 'EHOT', 'РЕСПЕКТ',
    'Oco6oOnaceH', 'ТТЭШNIK', 'Дикий Волк', '₭øҏøлê฿ẫ', '∏®ùņųΣ©©å', '√еDьМ()ч]{@', '≡.•*ГолУбоГлаЗа Я*•.≡', 'Олиффк@', 'Леди',
    '═╬★CoюZнuцa★╬═', 'БаРбИ__гЁрЛ']),
  maxPlayers: 500,
  tokenTtlMs: 60 * 1000
};
