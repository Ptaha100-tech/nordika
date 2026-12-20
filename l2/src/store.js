'use strict';
/* Хранилище в JSON-файле: аккаунты и персонажи. Запись атомарная. */
const fs = require('fs'), path = require('path'), crypto = require('crypto');
const cfg = require('./config');
fs.mkdirSync(cfg.dataDir, { recursive: true });
const FILE = path.join(cfg.dataDir, 'db.json');
let db = { nextCharId: 1, nextClanId: 1, accounts: {}, chars: {}, clans: {} };
try { db = Object.assign(db, JSON.parse(fs.readFileSync(FILE, 'utf8'))); } catch (e) { /* первый запуск */ }
let dirty = false;
const save = () => { dirty = true; };
function flush() { if (!dirty) return; dirty = false; const tmp = FILE + '.tmp'; fs.writeFileSync(tmp, JSON.stringify(db)); fs.renameSync(tmp, FILE); }
setInterval(flush, 5000).unref();
process.on('exit', flush);
const hashPass = (pass, salt) => crypto.scryptSync(pass, salt, 32).toString('hex');
const okLogin = s => /^[A-Za-z0-9_]{3,16}$/.test(s);
const okName = s => /^[A-Za-zА-Яа-я0-9]{3,14}$/.test(s) && /^[A-Za-zА-Яа-я]/.test(s);
function register(login, pass) {
  login = String(login || '').trim().toLowerCase();
  if (!okLogin(login)) return { err: 'Логин: 3–16 символов, латиница, цифры и _' };
  if (typeof pass !== 'string' || pass.length < 6 || pass.length > 64) return { err: 'Пароль: от 6 до 64 символов' };
  if (db.accounts[login]) return { err: 'Такой логин уже занят' };
  const salt = crypto.randomBytes(16).toString('hex');
  db.accounts[login] = { login, salt, hash: hashPass(pass, salt), created: Date.now(), chars: [], banned: false };
  save(); return { ok: true, login };
}
function checkLogin(login, pass) {
  login = String(login || '').trim().toLowerCase();
  const a = db.accounts[login]; if (!a || typeof pass !== 'string' || pass.length > 64) return null;
  return crypto.timingSafeEqual(Buffer.from(hashPass(pass, a.salt), 'hex'), Buffer.from(a.hash, 'hex')) ? a : null;
}
const account = login => db.accounts[login] || null;
const charsOf = login => (db.accounts[login] ? db.accounts[login].chars : []).map(id => db.chars[id]).filter(Boolean);
const charById = id => db.chars[id] || null;
const nameTaken = name => Object.values(db.chars).some(c => c.name.toLowerCase() === name.toLowerCase());
function addChar(login, c) { const a = db.accounts[login]; c.id = db.nextCharId++; c.account = login; db.chars[c.id] = c; a.chars.push(c.id); save(); return c; }
function delChar(login, id) { const a = db.accounts[login]; if (!a || !a.chars.includes(id)) return false; a.chars = a.chars.filter(x => x !== id); delete db.chars[id]; save(); return true; }
const raw = () => db;
module.exports = { raw, register, checkLogin, account, charsOf, charById, nameTaken, addChar, delChar, save, flush, okName, counts: () => ({ accounts: Object.keys(db.accounts).length, chars: Object.keys(db.chars).length }) };
