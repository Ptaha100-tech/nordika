'use strict';
/* Ежедневные задания: три цели в день, награда за каждую и бонус за все три. Добавляется к World. */
const { Writer, S } = require('./proto');
const store = require('./store');
const X = require('./content');
const D = require('./data');
const json = (op, o) => new Writer(op).str(JSON.stringify(o)).done();
const dayKey = () => { const d = new Date(); return d.getFullYear() + '-' + (d.getMonth() + 1) + '-' + d.getDate(); };
const secToMidnight = () => { const d = new Date(), n = new Date(d.getFullYear(), d.getMonth(), d.getDate() + 1); return Math.max(1, Math.round((n - d) / 1000)); };

// цели: kill, near (монстры не дальше 5 уровней от героя), skill
const KINDS = [
  { k: 'kill', name: 'Охота', need: lvl => lvl < 20 ? 15 : 25, desc: n => 'Победите ' + n + ' монстров.', exp: 0.10, ad: 250 },
  { k: 'near', name: 'Достойные враги', need: lvl => 12, desc: n => 'Победите ' + n + ' монстров не дальше 5 уровней от вашего.', exp: 0.15, ad: 350 },
  { k: 'skill', name: 'Мастер умений', need: lvl => 30, desc: n => 'Примените умения ' + n + ' раз.', exp: 0.08, ad: 200 }
];
const BONUS = [[230, 2], [231, 3]];

module.exports = function (World) {
  Object.assign(World.prototype, {
    dailyOf(e) {
      const c = e.char, key = dayKey();
      if (!c.daily || c.daily.day !== key) {
        c.daily = { day: key, bonus: 0, t: KINDS.map(K => ({ k: K.k, need: K.need(e.level), got: 0, done: 0 })) };
        store.save();
      }
      return c.daily;
    },
    dailyPacket(e) {
      const d = this.dailyOf(e), L = e.level;
      const list = d.t.map((t, i) => {
        const K = KINDS[i], exp = Math.floor((D.expFor(L + 1) - D.expFor(L)) * K.exp), ad = K.ad * Math.max(1, L);
        return { name: K.name, desc: K.desc(t.need), need: t.need, got: t.got, done: t.done, exp, adena: ad };
      });
      return json(S.DAILY, { list, all: d.t.every(t => t.done) ? 1 : 0, bonus: d.bonus ? 1 : 0, bonusText: BONUS.map(([t, n]) => X.ITEMS[t].name + ' ×' + n).join(', '), reset: secToMidnight() });
    },
    dailyOpen(sess) { const e = sess.ent; if (e && !e.dead) sess.send(this.dailyPacket(e)); },
    /** kind: kill | skill; m — убитый монстр */
    dailyEvent(e, kind, m) {
      if (!e || !e.char || e.type !== 0) return;
      const d = this.dailyOf(e); let changed = false;
      d.t.forEach((t, i) => {
        if (t.done) return;
        const K = KINDS[i];
        const hit = K.k === 'skill' ? kind === 'skill' : (kind === 'kill' && (K.k === 'kill' || (m && Math.abs(e.level - m.level) <= 5)));
        if (!hit) return;
        t.got = Math.min(t.need, t.got + 1);
        if (t.got >= t.need) {
          t.done = 1; changed = true;
          const L = e.level, ad = K.ad * Math.max(1, L), exp = Math.floor((D.expFor(L + 1) - D.expFor(L)) * K.exp);
          e.char.adena += ad; this.addExp(e, exp);
          this.sysmsg(e.sess, 'Задание дня «' + K.name + '» выполнено: ' + ad + ' адены и ' + exp + ' опыта.');
        }
      });
      if (changed) {
        if (d.t.every(t => t.done) && !d.bonus) {
          d.bonus = 1; for (const [t, n] of BONUS) this.addItem(e.char, t, n);
          this.sysmsg(e.sess, 'Все задания дня выполнены! Бонус: ' + BONUS.map(([t, n]) => X.ITEMS[t].name + ' ×' + n).join(', ') + '.');
        }
        this.sendInv(e.sess); e.sess.send(this.dailyPacket(e)); store.save();
      }
    }
  });
};
