'use strict';
/* Честь, Поле Раздора и дуэли. Добавляется к World (вместе с pvp.js). */
const { Writer, S } = require('./proto');
const X = require('./content');
const store = require('./store');
const json = (op, o) => new Writer(op).str(JSON.stringify(o)).done();
const dist = (a, b) => Math.hypot(a.x - b.x, a.y - b.y);

const BASE_HONOR = 12;          // базовая честь за убийство ровни
const SAME_VICTIM_MS = 15 * 60000;   // одну и ту же жертву повторно в течение этого времени не считаем
const DAILY_VICTIM_MAX = 3;     // и не больше стольких раз за сутки
const WEAK_GAP = 10;            // жертва слабее на столько уровней и больше — чести нет
const DEATH_WINDOW = 10 * 60000, DEATH_MAX = 3;  // жертва, которую убивают подряд, даёт в 4 раза меньше
const DUEL_REQ_MS = 20000, DUEL_COUNT_MS = 3000, DUEL_MAX_MS = 120000, DUEL_RANGE = 900, DUEL_FAR = 1500;
const STREAK_STEP = 5;
const PVP_MIN = 15;
const KILLS_PER_MIN = 60, BOT_MINUTES = 8;

module.exports = World => {
  Object.assign(World.prototype, {
    // ---------- честь
    /** звание и значения для окна персонажа */
    honorInfo(e) {
      const c = e.char, h = c.honorTotal | 0;
      let next = 0; for (const [n] of X.HONOR_RANKS) if (n > h) { next = n; break; }
      return { honor: c.honor | 0, total: h, title: X.honorRank(h), next, kills: c.kills | 0, deaths: c.deaths | 0, best: c.bestStreak | 0, streak: e.streak | 0 };
    },
    /** сколько чести даёт убийство; 0 — не засчитано (причина в why) */
    honorFor(k, v) {
      const now = Date.now(), why = [];
      if (k.char.account && k.char.account === v.char.account) return { n: 0, why: 'тот же аккаунт' };
      if (k.sess && v.sess && k.sess.ip && k.sess.ip === v.sess.ip) return { n: 0, why: 'тот же адрес' };
      if (v.level <= k.level - WEAK_GAP) return { n: 0, why: 'слабая жертва' };
      k.vics = k.vics || new Map();
      const list = (k.vics.get(v.char.id) || []).filter(t => now - t < 86400000);
      k.vics.set(v.char.id, list);
      if (list.length && now - list[list.length - 1] < SAME_VICTIM_MS) return { n: 0, why: 'повтор' };
      if (list.length >= DAILY_VICTIM_MAX) return { n: 0, why: 'лимит за сутки' };
      let n = BASE_HONOR * Math.max(0.3, Math.min(2, 1 + (v.level - k.level) * 0.1));
      n *= 1 + Math.min(0.5, 0.1 * Math.max(0, (k.streak | 0)));
      if (this.isRed(v)) n *= 1.5;
      if (k.warZone && v.warZone) n *= X.WAR.honorK;
      v.deathsAt = (v.deathsAt || []).filter(t => now - t < DEATH_WINDOW);
      if (v.deathsAt.length >= DEATH_MAX - 1) n *= 0.25;
      list.push(now);
      return { n: Math.max(1, Math.round(n)), why };
    },
    /** вызывается из pvpDeath, когда бой был честным (оба воевали) */
    honorKill(k, v) {
      const c = k.char, vc = v.char, now = Date.now();
      v.deathsAt = (v.deathsAt || []).filter(t => now - t < DEATH_WINDOW); v.deathsAt.push(now);
      vc.deaths = (vc.deaths | 0) + 1;
      const lost = v.streak | 0; v.streak = 0;
      if (lost >= STREAK_STEP) this.broadcast(k.name + ' остановил серию побед игрока ' + v.name + ' (' + lost + ' подряд)!');
      const r = this.honorFor(k, v);
      c.kills = (c.kills | 0) + 1;
      if (r.n > 0) {
        k.streak = (k.streak | 0) + 1; if (k.streak > (c.bestStreak | 0)) c.bestStreak = k.streak;
        const before = X.honorRank(c.honorTotal | 0);
        c.honor = (c.honor | 0) + r.n; c.honorTotal = (c.honorTotal | 0) + r.n;
        this.questPvp(k);
        this.sysmsg(k.sess, 'Честь +' + r.n + ' (всего ' + c.honor + '). Серия: ' + k.streak + '.');
        const after = X.honorRank(c.honorTotal);
        if (after !== before) this.sysmsg(k.sess, 'Новое звание: «' + after + '»!');
      } else this.sysmsg(k.sess, 'Победа без чести: убийство не засчитано (' + r.why + ').');
      if (r.n > 0 && k.streak % STREAK_STEP === 0) this.broadcast(k.name + ' — серия побед: ' + k.streak + '!');
      if (k.st) this.charInfo(k.sess); if (v.st) this.charInfo(v.sess);
      store.save();
    },

    // ---------- Поле Раздора
    /** раз в секунду: вход и выход из зоны войны */
    pvpTick(now) {
      for (const s of this.players.values()) {
        const e = s.ent; if (!e || e.dead || !e.char) continue;
        const inside = e.level >= PVP_MIN && X.inWar(e);
        if (inside && !e.warZone) {
          e.warZone = true;
          if (!e.pvp) { e.pvp = true; e.warAuto = true; this.pvpPush(e); }
          this.sysmsg(s, 'Вы на Поле Раздора: здесь воюют все со всеми. Честь вдвое больше, опыт +25%.');
        } else if (!inside && e.warZone) {
          e.warZone = false;
          this.sysmsg(s, 'Вы покинули Поле Раздора.');
        }
        if (!inside && e.warAuto && now >= (e.pvpLock || 0)) { e.warAuto = false; e.pvp = false; this.pvpPush(e); }
        if (e.duel) this.duelTick(e, now);
        if (e.duelReq && now > e.duelReq.until) e.duelReq = null;
      }
    },

    // ---------- дуэли
    duelOf(e) { const d = e.duel; return d && Date.now() >= d.startAt ? d.with : null; },
    duelPending(e) { const d = e.duel; return !!d && Date.now() < d.startAt; },
    duelSend(e, o) { if (e.sess) e.sess.send(json(S.DUEL, o)); },
    /** a — действие игрока: 2 вызвать, 3 принять, 4 отказаться/сдаться */
    duelAction(sess, a, id) {
      const e = sess.ent; if (!e || e.dead) return;
      if (a === 2) {
        const t = this.ents.get(id | 0);
        if (!t || t.type !== 0 || t === e || t.dead || !t.sess) return this.sysmsg(sess, 'Выберите игрока для дуэли.');
        if (e.duel || t.duel) return this.sysmsg(sess, 'Кто-то из вас уже в дуэли.');
        if (dist(e, t) > DUEL_RANGE) return this.sysmsg(sess, 'Слишком далеко для вызова.');
        if (e.level < PVP_MIN || t.level < PVP_MIN) return this.sysmsg(sess, 'Дуэли доступны с ' + PVP_MIN + ' уровня.');
        if (t.duelReq && t.duelReq.from !== e.id && Date.now() < t.duelReq.until) return this.sysmsg(sess, 'Этого игрока уже вызвали.');
        t.duelReq = { from: e.id, until: Date.now() + DUEL_REQ_MS };
        this.duelSend(t, { st: 'req', id: e.id, name: e.name });
        this.sysmsg(sess, 'Вызов отправлен: ' + t.name + '.');
        return;
      }
      if (a === 3) {
        const rq = e.duelReq; e.duelReq = null;
        if (!rq || Date.now() > rq.until) return this.sysmsg(sess, 'Вызов уже устарел.');
        const f = this.ents.get(rq.from);
        if (!f || f.dead || f.duel || e.duel || !f.sess) return this.sysmsg(sess, 'Дуэль не состоится.');
        if (dist(e, f) > DUEL_RANGE * 1.5) return this.sysmsg(sess, 'Соперник слишком далеко.');
        const now = Date.now(), d = { startAt: now + DUEL_COUNT_MS, until: now + DUEL_COUNT_MS + DUEL_MAX_MS };
        e.duel = { with: f, ...d }; f.duel = { with: e, ...d };
        this.duelSend(e, { st: 'start', id: f.id, name: f.name, wait: DUEL_COUNT_MS, ms: DUEL_MAX_MS });
        this.duelSend(f, { st: 'start', id: e.id, name: e.name, wait: DUEL_COUNT_MS, ms: DUEL_MAX_MS });
        this.sysmsg(e.sess, 'Дуэль с ' + f.name + ' начнётся через 3 секунды!'); this.sysmsg(f.sess, 'Дуэль с ' + e.name + ' начнётся через 3 секунды!');
        return;
      }
      if (a === 4) {
        if (e.duelReq) { const f = this.ents.get(e.duelReq.from); e.duelReq = null; if (f) this.sysmsg(f.sess, e.name + ' отказался от дуэли.'); return; }
        if (e.duel) this.duelEnd(e.duel.with, e, ' сдался');
      }
    },
    /** победил w, проиграл l: у проигравшего здоровье остаётся 1 */
    duelEnd(w, l, how) {
      if (!w.duel && !l.duel) return;
      w.duel = l.duel = null;
      this.duelSend(w, { st: 'end', win: 1, name: l.name }); this.duelSend(l, { st: 'end', win: 0, name: w.name });
      this.broadcastNear(w, w.name + ' победил в дуэли игрока ' + l.name + (how || '') + '!');
      w.char.duelsWon = (w.char.duelsWon | 0) + 1; l.char.duelsLost = (l.char.duelsLost | 0) + 1;
      w.combatUntil = l.combatUntil = 0; store.save();
    },
    duelCancel(e, msg) {
      const d = e.duel; if (!d) return;
      const o = d.with; e.duel = null; if (o) o.duel = null;
      this.duelSend(e, { st: 'end', win: -1, name: o ? o.name : '' }); if (o) this.duelSend(o, { st: 'end', win: -1, name: e.name });
      if (msg && o) this.sysmsg(o.sess, msg);
    },
    duelTick(e, now) {
      const d = e.duel, o = d.with;
      if (!o || !o.sess || !o.sess.ent) return this.duelCancel(e);
      if (now > d.until) return this.duelCancel(e, 'Время дуэли вышло: ничья.');
      if (dist(e, o) > DUEL_FAR) this.duelEnd(o, e, ' (соперник сбежал)');
    },
    /** слежение за ботами: слишком много убийств подряд минута за минутой — запись в журнал для администратора */
    botWatch(p) {
      const s = p.sess; if (!s) return;
      const now = Date.now(), w = s.kw || (s.kw = { t: now, n: 0, streak: 0, flagged: 0 });
      if (now - w.t >= 60000) { w.streak = w.n >= KILLS_PER_MIN ? w.streak + 1 : 0; w.t = now; w.n = 0; }
      if (++w.n === 1 && w.streak >= BOT_MINUTES && !w.flagged) {
        w.flagged = 1; if (this.flagFn) this.flagFn(s, 'похоже на бота: ' + KILLS_PER_MIN + '+ убийств в минуту уже ' + w.streak + ' мин. подряд');
      }
    },
    /** рядом стоящим игрокам */
    broadcastNear(e, text) { for (const s of new Set([...this.watchers(e), e.sess])) this.sysmsg(s, text); }
  });
};
module.exports.PVP_MIN = PVP_MIN;
