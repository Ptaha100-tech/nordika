'use strict';
/* Рейтинг героев и кланов. Считается раз в 20 секунд, чтобы не нагружать сервер. Добавляется к World. */
const { Writer, S } = require('./proto');
const store = require('./store');
const X = require('./content');
const json = (op, o) => new Writer(op).str(JSON.stringify(o)).done();
const TOP = 20, CACHE_MS = 20000;

module.exports = function (World) {
  Object.assign(World.prototype, {
    rankData() {
      const now = Date.now(); if (this._rank && now - this._rank.t < CACHE_MS) return this._rank;
      const db = store.raw(), live = new Map();
      for (const s of this.players.values()) if (s.ent && s.ent.char) live.set(s.ent.char.id, s.ent);
      const heroes = [];
      for (const c of Object.values(db.chars)) {
        const a = db.accounts[c.account]; if (!a || a.banned) continue;
        const e = live.get(c.id);
        heroes.push({ id: c.id, n: c.name, l: e ? e.level : (c.level || 1), x: e ? e.exp : (c.exp || 0), r: c.race | 0, c: c.cls | 0, p: c.prof | 0, cl: c.clanId || 0, on: e ? 1 : 0 });
      }
      const war = [];
      for (const c of Object.values(db.chars)) { const a = db.accounts[c.account]; if (!a || a.banned || !(c.honorTotal > 0)) continue; war.push({ id: c.id, n: c.name, h: c.honorTotal | 0, k: c.kills | 0, d: c.deaths | 0, l: (live.get(c.id) || c).level || 1, cl: c.clanId ? (db.clans[c.clanId] ? db.clans[c.clanId].name : '') : '', on: live.has(c.id) ? 1 : 0 }); }
      war.sort((a, b) => b.h - a.h || b.k - a.k || a.id - b.id);
      const warTop = war.slice(0, TOP).map((w, i) => ({ i: i + 1, n: w.n, h: w.h, k: w.k, d: w.d, l: w.l, cl: w.cl, t: X.honorRank(w.h), on: w.on })), warRank = new Map(war.map((w, i) => [w.id, i + 1]));
      heroes.sort((a, b) => b.l - a.l || b.x - a.x || a.id - b.id);
      const top = heroes.slice(0, TOP).map((h, i) => ({ i: i + 1, id: h.id, n: h.n, l: h.l, r: h.r, c: h.c, p: h.p, cl: h.cl ? (db.clans[h.cl] ? db.clans[h.cl].name : '') : '', on: h.on }));
      const rankOf = new Map(heroes.map((h, i) => [h.id, i + 1]));
      const byId = new Map(heroes.map(h => [h.id, h]));
      const clans = Object.values(db.clans).map(cl => {
        let sum = 0, n = 0; for (const id of cl.members || []) { const h = byId.get(id); if (h) { sum += h.l; n++; } }
        const k = this.castleOfClan ? this.castleOfClan(cl.id) : null;
        return { id: cl.id, n: cl.name, m: n, s: sum, castle: k ? k.name : '' };
      }).filter(c => c.m > 0).sort((a, b) => (b.castle ? 1 : 0) - (a.castle ? 1 : 0) || b.s - a.s || a.id - b.id);
      const cr = clans.map((c, i) => ({ i: i + 1, n: c.n, m: c.m, s: c.s, castle: c.castle }));
      this._rank = { t: now, top, warTop, warRank, rankOf, clans: cr.slice(0, TOP), clanRank: new Map(clans.map((c, i) => [c.id, i + 1])), total: heroes.length };
      return this._rank;
    },
    rankPacket(e) {
      const R = this.rankData(), c = e.char;
      return json(S.RANK, { heroes: R.top, pvp: R.warTop, myPvp: R.warRank.get(c.id) || 0, clans: R.clans, total: R.total, me: R.rankOf.get(c.id) || 0, myClan: c.clanId ? (R.clanRank.get(c.clanId) || 0) : 0, myId: c.id });
    },
    rankOpen(sess) { const e = sess.ent; if (e) sess.send(this.rankPacket(e)); }
  });
};
