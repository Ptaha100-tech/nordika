'use strict';
/* Бинарный протокол. Кадр: u16 длина (вместе с этими двумя байтами, little-endian) | u8 код | тело.
   Строки: UTF-16LE с нулевым символом в конце. Числа: little-endian. */
class Writer {
  constructor(op) { this.b = []; this.u8(op); }
  u8(v) { this.b.push(v & 255); return this; }
  u16(v) { this.b.push(v & 255, (v >> 8) & 255); return this; }
  i32(v) { const t = Buffer.alloc(4); t.writeInt32LE(v | 0); this.b.push(...t); return this; }
  i64(v) { const t = Buffer.alloc(8); t.writeBigInt64LE(BigInt(Math.floor(v))); this.b.push(...t); return this; }
  f32(v) { const t = Buffer.alloc(4); t.writeFloatLE(v); this.b.push(...t); return this; }
  str(s) { const t = Buffer.from(String(s) + '\0', 'utf16le'); this.b.push(...t); return this; }
  done() { const body = Buffer.from(this.b); const out = Buffer.alloc(body.length + 2); out.writeUInt16LE(out.length, 0); body.copy(out, 2); return out; }
}
class Reader {
  constructor(buf) { this.b = buf; this.p = 0; }
  need(n) { if (this.p + n > this.b.length) throw new Error('короткий пакет'); }
  u8() { this.need(1); return this.b[this.p++]; }
  u16() { this.need(2); const v = this.b.readUInt16LE(this.p); this.p += 2; return v; }
  i32() { this.need(4); const v = this.b.readInt32LE(this.p); this.p += 4; return v; }
  i64() { this.need(8); const v = Number(this.b.readBigInt64LE(this.p)); this.p += 8; return v; }
  f32() { this.need(4); const v = this.b.readFloatLE(this.p); this.p += 4; return v; }
  str(max = 200) {
    let e = this.p;
    while (e + 1 < this.b.length && !(this.b[e] === 0 && this.b[e + 1] === 0)) { e += 2; if (e - this.p > max * 2) throw new Error('длинная строка'); }
    if (e + 1 >= this.b.length) throw new Error('строка без конца');
    const s = this.b.toString('utf16le', this.p, e); this.p = e + 2; return s;
  }
}
class Framer {
  constructor(max = 4096) { this.buf = Buffer.alloc(0); this.max = max; }
  push(chunk) {
    this.buf = Buffer.concat([this.buf, chunk]);
    const out = [];
    while (this.buf.length >= 2) {
      const len = this.buf.readUInt16LE(0);
      if (len < 3 || len > this.max) throw new Error('плохая длина кадра');
      if (this.buf.length < len) break;
      out.push(this.buf.subarray(2, len)); this.buf = this.buf.subarray(len);
    }
    return out;
  }
}
const C = { AUTH: 0x01, CHAR_LIST: 0x02, CHAR_CREATE: 0x03, CHAR_DELETE: 0x04, CHAR_SELECT: 0x05, ENTER: 0x06,
  MOVE: 0x10, TARGET: 0x11, ATTACK: 0x12, CHAT: 0x13, PING: 0x14, SKILL: 0x15, RESTART: 0x16, LOGOUT: 0x17, STOP: 0x18,
  USE_ITEM: 0x20, BUY: 0x21, SELL: 0x22, NPC: 0x23, QUEST: 0x24, TELEPORT: 0x25, PARTY: 0x26, PROF: 0x27, TRADE: 0x28, CLAN: 0x29, CASTLE: 0x2A, ENCHANT: 0x2B, DAILY: 0x2C, RANK: 0x2D, PVP: 0x2E, BUFF: 0x2F, GATE: 0x30, EMBLEM: 0x31, EMBLEM_SET: 0x32, CHARINFO: 0x33, DUEL: 0x34 };
const S = { AUTH_OK: 0x01, CHAR_LIST: 0x02, CHAR_CREATE_OK: 0x03, CHAR_CREATE_FAIL: 0x04, CHAR_SELECTED: 0x05, USER_INFO: 0x06,
  SPAWN: 0x10, DESPAWN: 0x11, MOVE: 0x12, STATUS: 0x13, ATTACK: 0x14, DIE: 0x15, CHAT: 0x16, PONG: 0x17, EXP: 0x18, SYSMSG: 0x19,
  TARGET: 0x1A, TELEPORT: 0x1B, STOP: 0x1C, KICK: 0x1F,
  INV: 0x20, ITEMDEF: 0x21, QUESTS: 0x22, NPC: 0x23, SKILL_USE: 0x24, SKILLS: 0x25, PARTY: 0x26, PARTY_INVITE: 0x27, TRADE: 0x28, TRADE_REQ: 0x29, CLAN: 0x2A, CLAN_INVITE: 0x2B, SIEGE: 0x2C, DAILY: 0x2D, RANK: 0x2E, PVP: 0x2F, BUFFS: 0x30, EMBLEM: 0x31, CLANTAG: 0x32, CHARINFO: 0x33, DUEL: 0x34 };
module.exports = { Writer, Reader, Framer, C, S };
