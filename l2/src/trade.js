'use strict';
/* Обмен между игроками: оба видят предложения друг друга, обмен происходит, когда подтвердили оба. Добавляется к World. */
const { Writer, S } = require('./proto');
const X = require('./content');
const store = require('./store');
const CAP = 60, TRADE_R = 700, REQ_MS = 30000, MAX_LINES = 12;
const dist = (a, b) => Math.hypot(a.x - b.x, a.y - b.y);
const json = (op, o) => new Writer(op).str(JSON.stringify(o)).done();
const stackable = t => (X.ITEMS[t] || {}).slot === undefined;

module.exports = function (World) {
  Object.assign(World.prototype, {
    tradeState(e) {
      const tr = e.trade; if (!tr) return json(S.TRADE, { open: 0 });
      const o = tr.a === e ? tr.b : tr.a, mine = tr.offer[e.id], theirs = tr.offer[o.id];
      return json(S.TRADE, { open: 1, with: o.name, mine, theirs, myOk: tr.ok[e.id] ? 1 : 0, theirOk: tr.ok[o.id] ? 1 : 0 });
    },
    tradePush(tr) { for (const e of [tr.a, tr.b]) if (this.ents.has(e.id)) e.sess.send(this.tradeState(e)); },
    tradeEnd(tr, why) {
      for (const e of [tr.a, tr.b]) {
        if (e.trade === tr) { e.trade = null; if (this.ents.has(e.id)) { e.sess.send(json(S.TRADE, { open: 0 })); if (why) this.sysmsg(e.sess, why); } }
      }
    },
    tradeAction(sess, act, body) {
      const e = sess.ent; if (!e) return;
      if (act === 0) return this.tradeRequest(sess, String(body || '').trim().slice(0, 20));
      if (act === 1) {
        const rq = sess.tradeReq; sess.tradeReq = null;
        if (!rq || Date.now() > rq.until || !this.ents.has(rq.from.id)) return this.sysmsg(sess, 'Предложение обмена устарело.');
        const f = rq.from; if (e.trade || f.trade || e.dead || f.dead || dist(e, f) > TRADE_R) return this.sysmsg(sess, 'Сейчас обмен невозможен.');
        const tr = { a: f, b: e, offer: { [f.id]: { items: [], adena: 0 }, [e.id]: { items: [], adena: 0 } }, ok: {} };
        f.trade = tr; e.trade = tr; return this.tradePush(tr);
      }
      if (act === 2) { if (sess.tradeReq) { sess.tradeReq = null; return this.sysmsg(sess, 'Предложение отклонено.'); } if (e.trade) this.tradeEnd(e.trade, 'Обмен отменён.'); return; }
      const tr = e.trade; if (!tr) return;
      if (act === 3) return this.tradeOffer(sess, tr, body);
      if (act === 4) { tr.ok[e.id] = true; if (tr.ok[tr.a.id] && tr.ok[tr.b.id]) return this.tradeDone(tr); this.tradePush(tr); }
    },
    tradeRequest(sess, name) {
      const e = sess.ent, t = this.byName.get(name.toLowerCase());
      if (!t || t === sess) return this.sysmsg(sess, 'Игрок «' + name + '» не в сети.');
      if (e.dead || t.ent.dead) return this.sysmsg(sess, 'Сейчас обмен невозможен.');
      if (e.trade || t.ent.trade) return this.sysmsg(sess, 'Кто-то из вас уже обменивается.');
      if (dist(e, t.ent) > TRADE_R) return this.sysmsg(sess, 'Игрок слишком далеко, подойдите ближе.');
      if (t.tradeReq && Date.now() < t.tradeReq.until) return this.sysmsg(sess, 'Игроку уже отправлено предложение.');
      t.tradeReq = { from: e, until: Date.now() + REQ_MS };
      t.send(new Writer(S.TRADE_REQ).str(e.name).done());
      this.sysmsg(sess, 'Предложение обмена отправлено: ' + t.ent.name + '.');
    },
    /** body: JSON {items:[{u,n}], adena}; любое изменение сбрасывает подтверждения */
    tradeOffer(sess, tr, body) {
      const e = sess.ent, c = e.char; let d; try { d = JSON.parse(body); } catch (x) { return; }
      const items = [], seen = new Set();
      for (const l of (Array.isArray(d.items) ? d.items : []).slice(0, MAX_LINES)) {
        const u = l.u | 0, it = c.items.find(i => i.u === u); if (!it || it.eq || seen.has(u)) continue;
        const n = Math.max(1, Math.min(it.n, l.n | 0)); seen.add(u); items.push({ u, t: it.t, n, p: it.p || 0 });
      }
      const adena = Math.max(0, Math.min(c.adena, Math.floor(Number(d.adena) || 0)));
      tr.offer[e.id] = { items, adena }; tr.ok = {}; this.tradePush(tr);
    },
    tradeDone(tr) {
      const A = tr.a, B = tr.b, oa = tr.offer[A.id], ob = tr.offer[B.id];
      const bad = (E, o) => o.adena > E.char.adena || o.items.some(l => { const it = E.char.items.find(i => i.u === l.u); return !it || it.eq || it.n < l.n; });
      if (bad(A, oa) || bad(B, ob)) { tr.ok = {}; this.sysmsg(A.sess, 'Предложение изменилось, проверьте его снова.'); this.sysmsg(B.sess, 'Предложение изменилось, проверьте его снова.'); return this.tradePush(tr); }
      const slotsAfter = (E, o) => E.char.items.length - o.items.filter(l => E.char.items.find(i => i.u === l.u).n === l.n).length;
      const needs = (E, inc) => inc.filter(l => !(stackable(l.t) && E.char.items.some(i => i.t === l.t))).length;
      if (slotsAfter(A, oa) + needs(A, ob.items) > CAP || slotsAfter(B, ob) + needs(B, oa.items) > CAP) {
        tr.ok = {}; this.sysmsg(A.sess, 'В сумке не хватит места для обмена.'); this.sysmsg(B.sess, 'В сумке не хватит места для обмена.'); return this.tradePush(tr);
      }
      const take = (E, o) => { for (const l of o.items) { const it = E.char.items.find(i => i.u === l.u); it.n -= l.n; if (it.n <= 0) E.char.items = E.char.items.filter(i => i !== it); } E.char.adena -= o.adena; };
      const give = (E, o) => { for (const l of o.items) { const ni = this.addItem(E.char, l.t, l.n); if (ni && l.p && !X.ITEMS[l.t].scroll && X.ITEMS[l.t].slot !== undefined) ni.p = l.p; } E.char.adena += o.adena; };
      take(A, oa); take(B, ob); give(A, ob); give(B, oa);
      this.sendInv(A.sess); this.sendInv(B.sess); store.save();
      this.tradeEnd(tr, 'Обмен завершён.');
    },
    tradeTick() {
      const seen = new Set();
      for (const s of this.players.values()) {
        const tr = s.ent && s.ent.trade; if (!tr || seen.has(tr)) continue; seen.add(tr);
        if (tr.a.dead || tr.b.dead || dist(tr.a, tr.b) > TRADE_R + 300) this.tradeEnd(tr, 'Обмен прерван.');
      }
    },
  });
};
