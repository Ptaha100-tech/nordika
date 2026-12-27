'use strict';
/* Осада замков: клан, дольше всех державший крепость в одиночку, получает замок. Добавляется к World. */
const { Writer, S } = require('./proto');
const store = require('./store');
const X = require('./content');
const SIEGE_MIN = 40;              // длительность осады, минут
const MIN_POINTS = 60;             // сколько секунд надо продержаться, чтобы претендовать на замок
const TAX_HOUR = 40000;            // налог замка в час, адены
const TAX_CAP_H = 24;              // налог копится не дольше суток
const json = (op, o) => new Writer(op).str(JSON.stringify(o)).done();
const dist = (a, b) => Math.hypot(a.x - b.x, a.y - b.y);

module.exports = function (World) {
  Object.assign(World.prototype, {
    castleState(id) {
      const db = store.raw(); db.castles = db.castles || {};
      return db.castles[id] || (db.castles[id] = { owner: 0, since: 0, tax: 0, lastDay: '' });
    },
    castleOwner(id) { const st = this.castleState(id); return st.owner ? store.raw().clans[st.owner] || null : null; },
    castleOfClan(clanId) { return clanId ? X.CASTLES.find(c => this.castleState(c.id).owner === clanId) || null : null; },
    /** можно ли бить игрока игроком: только в осаждаемой крепости, разным кланам, не из одной группы */
    siegePvp(att, def) {
      const s = this.siege; if (!s || att.type !== 0 || def.type !== 0 || att === def) return false;
      const a = att.char.clanId, b = def.char.clanId; if (!a || !b || a === b) return false;
      if (att.party && att.party === def.party) return false;
      return dist(att, s.castle) <= s.castle.r + 40 && dist(def, s.castle) <= s.castle.r + 40;
    },
    siegePacket() {
      const now = Date.now(), act = this.siege;
      return json(S.SIEGE, {
        castles: X.CASTLES.map(c => {
          const ow = this.castleOwner(c.id), on = act && act.castle.id === c.id;
          const o = { id: c.id, name: c.name, x: c.x, y: c.y, r: c.r, hour: c.hour, lvl: c.lvl, owner: ow ? ow.name : '', on: on ? 1 : 0 };
          if (on) {
            o.left = Math.max(0, Math.round((act.endsAt - now) / 1000));
            o.top = [...act.pts.entries()].sort((a, b) => b[1] - a[1]).slice(0, 3).map(([id, p]) => ({ n: (store.raw().clans[id] || {}).name || '?', p }));
            o.hold = act.holder ? (store.raw().clans[act.holder] || {}).name || '' : '';
          }
          return o;
        })
      });
    },
    siegePush() { const pk = this.siegePacket(); for (const s of this.players.values()) s.send(pk); },
    broadcast(text) { for (const s of this.players.values()) this.sysmsg(s, text); },
    siegeStart(id, endsAt) {
      const c = X.CASTLES.find(x => x.id === id); if (!c || this.siege) return false;
      const now = Date.now(); this.siege = { castle: c, endsAt: endsAt || now + SIEGE_MIN * 60000, pts: new Map(), holder: 0, nextTalk: now + 300000 };
      const d = new Date(now); this.castleState(id).lastDay = d.getFullYear() + '-' + (d.getMonth() + 1) + '-' + d.getDate(); store.save();
      this.broadcast('Началась осада: ' + c.name + '! Кланы, держите крепость.'); this.siegePush(); return true;
    },
    siegeEnd() {
      const s = this.siege; if (!s) return false;
      const c = s.castle, st = this.castleState(c.id), list = [...s.pts.entries()].sort((a, b) => b[1] - a[1]);
      let msg = 'Осада завершена: ' + c.name + ' остаётся ' + (st.owner ? 'за кланом «' + (this.castleOwner(c.id) || {}).name + '».' : 'без хозяина.');
      if (list.length && list[0][1] >= MIN_POINTS) {
        const top = list.filter(([, p]) => p === list[0][1]).map(([id]) => id);
        const win = top.includes(st.owner) ? st.owner : top[0];
        if (win !== st.owner) {
          const old = this.castleOwner(c.id); st.owner = win; st.since = Date.now(); st.tax = 0;
          msg = 'Осада завершена: ' + c.name + ' переходит к клану «' + store.raw().clans[win].name + '»!';
          if (old) this.clanPush(old); this.clanPush(store.raw().clans[win]);
          for (const cl of [old, store.raw().clans[win]]) if (cl) for (const sx of this.clanOnline(cl)) { this.recalc(sx.ent); sx.send(this.userInfo(sx.ent)); this.tell(sx.ent, this.statusPacket(sx.ent)); }
        }
      }
      this.siege = null; store.save(); this.broadcast(msg); this.siegePush(); return true;
    },
    /** вызывается раз в секунду */
    siegeTick(now) {
      const d = new Date(now), key = d.getFullYear() + '-' + (d.getMonth() + 1) + '-' + d.getDate();
      for (const c of X.CASTLES) {
        const st = this.castleState(c.id);
        if (!this.siege && d.getHours() === c.hour && d.getMinutes() < SIEGE_MIN && st.lastDay !== key) this.siegeStart(c.id, now + ((SIEGE_MIN - d.getMinutes()) * 60 - d.getSeconds()) * 1000);
        if (st.owner) st.tax = Math.min(TAX_HOUR * TAX_CAP_H, (st.tax || 0) + TAX_HOUR / 3600);
      }
      const s = this.siege; if (!s) return;
      if (now >= s.endsAt) return this.siegeEnd();
      const cnt = new Map();
      for (const p of this.players.values()) {
        const e = p.ent; if (e.dead || !e.char.clanId || e.level < s.castle.lvl || dist(e, s.castle) > s.castle.r) continue;
        cnt.set(e.char.clanId, (cnt.get(e.char.clanId) || 0) + 1);
      }
      const prev = s.holder; s.holder = 0;
      if (cnt.size === 1) { s.holder = [...cnt.keys()][0]; s.pts.set(s.holder, (s.pts.get(s.holder) || 0) + 1); }
      if (now >= s.nextTalk) {
        s.nextTalk = now + 300000;
        const top = [...s.pts.entries()].sort((a, b) => b[1] - a[1])[0];
        this.broadcast('Осада: ' + s.castle.name + ', осталось ' + Math.ceil((s.endsAt - now) / 60000) + ' мин. ' + (top ? 'Впереди клан «' + (store.raw().clans[top[0]] || {}).name + '» (' + top[1] + ' с).' : 'Крепость пока никто не держит.'));
      }
      if (s.holder !== prev || Math.floor(now / 1000) % 10 === 0) this.siegePush();
    },
    castleAction(sess, act, id) {
      const e = sess.ent, c = e && e.char; if (!c) return;
      const cl = this.clanOf(e), castle = cl && this.castleOfClan(cl.id);
      if (act === 1) {
        if (!cl || !castle || castle.id !== id) return this.sysmsg(sess, 'Ваш клан не владеет этим замком.');
        if (cl.leader !== c.id) return this.sysmsg(sess, 'Налог забирает предводитель клана.');
        const st = this.castleState(id), n = Math.floor(st.tax || 0);
        if (n <= 0) return this.sysmsg(sess, 'В казне замка пока пусто.');
        c.adena = (c.adena || 0) + n; st.tax -= n; store.save(); this.sendInv(sess);
        this.sysmsg(sess, 'Получен налог замка: ' + n + ' адены.'); this.clanPush(cl);
      }
    },
  });
};
