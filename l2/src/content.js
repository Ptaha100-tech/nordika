'use strict';
/* Содержимое игры: предметы, добыча с монстров, умения, жители деревни, задания. */

// слоты: 0 оружие, 1 доспех, 2 шлем, 3 сапоги
const SLOTS = ['Оружие', 'Доспех', 'Шлем', 'Сапоги'];
const GRADES = { 0: 'Без ранга', 1: 'D' };
const ITEMS = {
  // оружие воина
  1: { name: 'Ржавый меч', slot: 0, lvl: 1, patk: 6, price: 40, cls: 0 },
  3: { name: 'Бронзовый меч', slot: 0, lvl: 5, patk: 14, price: 600, cls: 0, grade: 1 },
  4: { name: 'Железный меч', slot: 0, lvl: 10, patk: 26, price: 3200, cls: 0, grade: 1 },
  5: { name: 'Стальной клинок', slot: 0, lvl: 15, patk: 42, price: 9500, cls: 0, grade: 1 },
  // оружие мага
  2: { name: 'Посох новичка', slot: 0, lvl: 1, matk: 8, price: 40, cls: 1 },
  6: { name: 'Посох ученика', slot: 0, lvl: 5, matk: 16, price: 600, cls: 1, grade: 1 },
  7: { name: 'Посох адепта', slot: 0, lvl: 10, matk: 30, price: 3200, cls: 1, grade: 1 },
  8: { name: 'Посох мудреца', slot: 0, lvl: 15, matk: 48, price: 9500, cls: 1, grade: 1 },
  // доспехи
  10: { name: 'Кожаная куртка', slot: 1, lvl: 1, pdef: 6, mdef: 3, price: 60 },
  11: { name: 'Кольчуга', slot: 1, lvl: 8, pdef: 16, mdef: 7, price: 1500, grade: 1 },
  12: { name: 'Латный доспех', slot: 1, lvl: 14, pdef: 32, mdef: 14, price: 7000, grade: 1 },
  20: { name: 'Кожаный шлем', slot: 2, lvl: 3, pdef: 3, mdef: 1, price: 150 },
  21: { name: 'Стальной шлем', slot: 2, lvl: 12, pdef: 9, mdef: 4, price: 2600, grade: 1 },
  30: { name: 'Кожаные сапоги', slot: 3, lvl: 3, pdef: 2, mdef: 1, price: 150 },
  31: { name: 'Стальные сапоги', slot: 3, lvl: 12, pdef: 7, mdef: 3, price: 2400, grade: 1 },
  // расходуемые
  100: { name: 'Малое зелье здоровья', use: { hp: 80 }, price: 30 },
  101: { name: 'Зелье здоровья', use: { hp: 250 }, price: 90 },
  102: { name: 'Малое зелье маны', use: { mp: 60 }, price: 40 },
  // трофеи (продаются торговцу)
  200: { name: 'Волчья шкура', price: 8, junk: true },
  201: { name: 'Крысиный хвост', price: 15, junk: true },
  202: { name: 'Старая кость', price: 40, junk: true },
  203: { name: 'Осколок камня', price: 90, junk: true },
  204: { name: 'Клык тролля', price: 220, junk: true }
};
const SELL_K = 0.3;

// добыча: адена [от, до], предметы [шаблон, шанс, от, до]
const DROPS = {
  1: { adena: [6, 16], items: [[200, 0.55, 1, 1], [100, 0.08, 1, 1]] },
  2: { adena: [18, 40], items: [[201, 0.55, 1, 1], [20, 0.04, 1, 1], [30, 0.04, 1, 1], [102, 0.07, 1, 1]] },
  3: { adena: [45, 100], items: [[202, 0.55, 1, 2], [3, 0.03, 1, 1], [6, 0.03, 1, 1], [101, 0.08, 1, 1], [11, 0.025, 1, 1]] },
  4: { adena: [110, 240], items: [[203, 0.55, 1, 2], [4, 0.025, 1, 1], [7, 0.025, 1, 1], [21, 0.03, 1, 1], [31, 0.03, 1, 1], [101, 0.1, 1, 2]] },
  5: { adena: [260, 560], items: [[204, 0.55, 1, 2], [5, 0.02, 1, 1], [8, 0.02, 1, 1], [12, 0.02, 1, 1], [101, 0.15, 1, 3]] }
};
const RATE_ADENA = 3, RATE_DROP = 2;

// умения: cls 0 воин, 1 маг; kind: dmg | buff | heal
const SKILLS = [
  { id: 1, cls: 0, name: 'Мощный удар', lvl: 1, mp: 8, cd: 6000, kind: 'dmg', mult: 2.2, range: 50, desc: 'Сильный удар по цели, урон ×2,2.' },
  { id: 2, cls: 0, name: 'Боевой клич', lvl: 5, mp: 15, cd: 60000, kind: 'buff', dur: 30000, patk: 1.25, desc: 'Физическая атака +25% на 30 секунд.' },
  { id: 3, cls: 0, name: 'Смертельный удар', lvl: 10, mp: 20, cd: 12000, kind: 'dmg', mult: 3.6, range: 50, desc: 'Тяжёлый удар, урон ×3,6.' },
  { id: 11, cls: 1, name: 'Ветряной удар', lvl: 1, mp: 10, cd: 3000, kind: 'dmg', magic: true, mult: 2.0, range: 600, desc: 'Магический удар издалека, урон ×2.' },
  { id: 12, cls: 1, name: 'Ледяная стрела', lvl: 5, mp: 18, cd: 6000, kind: 'dmg', magic: true, mult: 3.2, range: 600, desc: 'Ледяной снаряд, урон ×3,2.' },
  { id: 14, cls: 1, name: 'Лечение', lvl: 8, mp: 25, cd: 15000, kind: 'heal', heal: 0.35, desc: 'Восстанавливает 35% здоровья.' },
  { id: 13, cls: 1, name: 'Огненный шар', lvl: 10, mp: 32, cd: 10000, kind: 'dmg', magic: true, mult: 5.0, range: 600, desc: 'Огненный шар, урон ×5.' }
];

// жители деревни
const NPCS = [
  { tpl: 1, name: 'Торговец Борис', kind: 'shop', x: 2075, y: 1935, stock: [100, 101, 102, 3, 6, 11, 20, 30] },
  { tpl: 2, name: 'Староста Ивар', kind: 'quest', x: 1925, y: 1935 }
];

// задания (выдаёт староста)
const QUESTS = [
  { id: 1, name: 'Охота на волков', mob: 1, need: 6, lvl: 1, prev: 0, text: 'Волки подходят к самой деревне. Убей шестерых, и я заплачу.', exp: 150, adena: 120, items: [[100, 3]] },
  { id: 2, name: 'Крысиная напасть', mob: 2, need: 8, lvl: 3, prev: 1, text: 'Болотные крысы портят запасы. Избавь нас от восьми.', exp: 700, adena: 350, items: [[102, 3]] },
  { id: 3, name: 'Тревога на границе', mob: 3, need: 8, lvl: 6, prev: 2, text: 'Костяные стрелки обстреливают дозорных. Нужно убить восьмерых.', exp: 3000, adena: 900, items: [[101, 3]] },
  { id: 4, name: 'Каменные гоблины', mob: 4, need: 10, lvl: 10, prev: 3, text: 'Гоблины вышли из пещер. Десять голов, и дорога будет свободна.', exp: 10000, adena: 2600, byCls: [4, 7] },
  { id: 5, name: 'Хозяин пещер', mob: 5, need: 6, lvl: 15, prev: 4, text: 'Пещерные тролли самые опасные. Справишься с шестью, станешь героем деревни.', exp: 32000, adena: 9000, byCls: [5, 8] }
];
module.exports = { SLOTS, GRADES, ITEMS, SELL_K, DROPS, RATE_ADENA, RATE_DROP, SKILLS, NPCS, QUESTS };
