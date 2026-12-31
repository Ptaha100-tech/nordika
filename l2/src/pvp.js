'use strict';
/* PvP: кнопка включения, запрет в городах, красные убийцы, «отмывание» на монстрах, потери при смерти красного. */
const { Writer, S } = require('./proto');
const D = require('./data');
const X = require('./content');
const store = require('./store');

const PVP_MIN = 15;          // с этого уровня можно участвовать в PvP (и быть целью)
const LOCK_MS = 30000;       // после стычки нельзя выключить кнопку
const WASH_GAP = 8;          // монстр засчитывается, если не слабее героя больше чем на столько уровней
const dist = (a, b) => Math.hypot(a.x - b.x, a.y - b.y);
const rnd = (a, b) => a + Math.floor(Math.random() * (b - a + 1));

module.exports = World => {
  Object.assign(World.prototype, {
    isRed(e) { return e.type === 0 && (e.char.karma | 0) > 0; },
    /** бит 0: PvP включён, бит 1: красный ник */
    pvpFlags(e) { return e.type === 0 ? (e.pvp ? 1 : 0) | (this.isRed(e) ? 2 : 0) | (e.sess && e.sess.bot ? 4 : 0) : 0; },   // бит 4: герой-бот
    pvpPacket(e) { return new Writer(S.PVP).i32(e.id).u8(this.pvpFlags(e)).i32(e.char.karma | 0).done(); },
    pvpPush(e) { const pk = this.pvpPacket(e); this.tell(e, pk); },

    /** можно ли бить игрока игроком */
    pvpOk(att, def) {
      if (att.type !== 0 || def.type !== 0 || att === def) return false;
      if (this.duelOf(att) === def) return true;
      if (this.siegePvp(att, def)) return true;
      if (att.warZone && def.warZone && !D.inSafe(att) && !D.inSafe(def) && !(att.party && att.party === def.party) && !(att.char.clanId && att.char.clanId === def.char.clanId)) return true;
      if (D.inSafe(att) || D.inSafe(def)) return false;
      if (att.level < PVP_MIN || def.level < PVP_MIN) return false;
      if (att.party && att.party === def.party) return false;
      const a = att.char.clanId, b = def.char.clanId; if (a && a === b) return false;
      return !!att.pvp || this.isRed(def);
    },
    pvpWhy(att, def) {
      if (this.duelPending(att) && att.duel.with === def) return 'Дуэль начнётся через пару секунд.';
      if (D.inSafe(att) || D.inSafe(def)) return 'В городе драться нельзя.';
      if (att.level < PVP_MIN) return 'PvP доступно с ' + PVP_MIN + ' уровня.';
      if (def.level < PVP_MIN) return 'Этот игрок ещё слишком молод для PvP.';
      if (att.party && att.party === def.party) return 'Это ваш товарищ по группе.';
      if (att.char.clanId && att.char.clanId === def.char.clanId) return 'Это ваш соклановец.';
      if (!att.pvp) return 'Включите кнопку PvP, чтобы бить игроков.';
      return 'Бить этого игрока нельзя.';
    },
    pvpToggle(sess, on) {
      const e = sess.ent; if (!e || e.dead) return;
      const now = Date.now();
      if (on) {
        if (e.level < PVP_MIN) return this.sysmsg(sess, 'PvP открывается с ' + PVP_MIN + ' уровня.');
        if (e.pvp) return;
        e.warAuto = false; e.pvp = true; this.pvpPush(e);
        this.sysmsg(sess, 'PvP включён: вы можете бить игроков вне городов. Убийство игрока без PvP сделает вас красным убийцей.');
      } else {
        if (!e.pvp) return;
        if (e.warZone) return this.sysmsg(sess, 'На Поле Раздора PvP выключить нельзя.');
        if (now < (e.pvpLock || 0)) return this.sysmsg(sess, 'Нельзя выключить PvP сразу после схватки: ещё ' + Math.ceil((e.pvpLock - now) / 1000) + ' с.');
        e.pvp = false; this.pvpPush(e); this.sysmsg(sess, 'PvP выключен.');
      }
    },
    /** любой удар игрока по игроку: запрет выключения на время и бой для обоих */
    pvpHit(att, def) {
      const now = Date.now(); att.pvpLock = def.pvpLock = now + LOCK_MS;
    },
    /** убийца: красный ник и долг монстров; жертва красная: часть вещей теряется */
    pvpDeath(e, killer) {
      const k = killer && killer.type === 0 && killer !== e ? killer : null;
      if (k) {
        const fair = e.pvp || this.isRed(e) || this.siegePvp(k, e);
        const fair2 = fair || (k.warZone && e.warZone);
        if (fair2) this.honorKill(k, e);
        if (!fair2) {
          const c = k.char, was = this.isRed(k);
          c.pkn = (c.pkn | 0) + 1; c.karma = (c.karma | 0) + c.pkn;
          this.sysmsg(k.sess, 'Вы убили игрока, который не воевал. Ник стал красным: чтобы очиститься, убейте монстров: ' + c.karma + '.');
          this.sysmsg(e.sess, k.name + ' убил вас, не включив вызов. Теперь он красный убийца.');
          if (!was) this.pvpPush(k); else this.tell(k, this.pvpPacket(k));
          store.save();
        }
      }
      if (this.isRed(e)) this.pvpLoot(e, k);
    },
    /** случайные потери красного: может ничего не выпасть, может выпасть много */
    pvpLoot(e, k) {
      const c = e.char, lost = [];
      if (c.adena > 0 && Math.random() < 0.65) {
        const ad = Math.max(1, Math.floor(c.adena * (0.02 + Math.random() * 0.23)));
        c.adena -= ad; lost.push({ ad });
      }
      const bag = c.items.filter(i => !i.eq);
      const tries = rnd(0, 3);
      for (let i = 0; i < tries && bag.length; i++) {
        if (Math.random() > 0.5) continue;
        const it = bag.splice(rnd(0, bag.length - 1), 1)[0];
        const stack = X.ITEMS[it.t] && it.n > 1;
        const n = stack ? rnd(1, it.n) : 1;
        it.n -= n; if (it.n <= 0) c.items.splice(c.items.indexOf(it), 1);
        lost.push({ t: it.t, n });
      }
      if (!lost.length) { this.sysmsg(e.sess, 'Красному убийце повезло: ничего не выпало.'); return; }
      const names = [], got = [];
      for (const l of lost) {
        if (l.ad) { names.push(l.ad + ' адены'); if (k) { k.char.adena += l.ad; got.push(l.ad + ' адены'); } }
        else {
          const nm = X.ITEMS[l.t].name + (l.n > 1 ? ' ×' + l.n : ''); names.push(nm);
          if (k) { if (this.addItem(k.char, l.t, l.n)) got.push(nm); }
        }
      }
      this.sysmsg(e.sess, 'Вы потеряли: ' + names.join(', ') + '.'); this.sendInv(e.sess);
      if (k) { this.sysmsg(k.sess, got.length ? 'С убийцы выпало: ' + got.join(', ') + '.' : 'С убийцы что-то выпало, но сумка полна.'); this.sendInv(k.sess); }
      store.save();
    },
    /** убийство монстра сокращает долг красного */
    pvpWash(p, m) {
      const c = p.char; if (!((c.karma | 0) > 0) || !m || m.type !== 1) return;
      if (m.level < p.level - WASH_GAP) return;
      c.karma--;
      if (c.karma <= 0) { c.karma = 0; c.pkn = 0; this.sysmsg(p.sess, 'Вы очистились: красный ник снят.'); this.pvpPush(p); }
      else { this.sysmsg(p.sess, 'Очищение: осталось убить монстров — ' + c.karma + '.'); this.tell(p, this.pvpPacket(p)); }
    }
  });
};
module.exports.PVP_MIN = PVP_MIN;
