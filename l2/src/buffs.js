'use strict';
/* Бафферы в городах: 24 баффа, наборы под роли, действуют по времени, их число ограничено. */
const { Writer, S } = require('./proto');
const store = require('./store');
const json = (op, o) => new Writer(op).str(JSON.stringify(o)).done();

const DUR_MS = 20 * 60 * 1000;     // длительность баффа
const SLOTS = 12;                  // сколько баффов может действовать одновременно
const FREE_LVL = 10;               // до этого уровня баффы бесплатные
const SET_K = 0.85;                // скидка набора
const price = lvl => lvl <= FREE_LVL ? 0 : Math.round(12 + 2.5 * lvl);
const CAPS = { crit: 0.3, dmgRed: 0.2, evade: 0.2, cdr: 0.3, atkSpd: 0.45, pvpDmg: 0.25, pvpRed: 0.25 };

const BUFFS = [
  { id: 1, name: 'Сила титана', desc: 'Физ. атака +12%', fx: { patk: 0.12 } },
  { id: 2, name: 'Каменная кожа', desc: 'Физ. защита +12%', fx: { pdef: 0.12 } },
  { id: 3, name: 'Живучесть', desc: 'Здоровье +15%', fx: { maxHp: 0.15 } },
  { id: 4, name: 'Быстрая рука', desc: 'Скорость атаки +10%', fx: { atkSpd: 0.10 } },
  { id: 5, name: 'Меткий глаз', desc: 'Крит +6%, меньше промахов', fx: { crit: 0.06, acc: 0.05 } },
  { id: 6, name: 'Хищный взгляд', desc: 'Шанс крита +8%', fx: { crit: 0.08 } },
  { id: 7, name: 'Ветер в спину', desc: 'Скорость бега +10%', fx: { speed: 0.10 } },
  { id: 8, name: 'Стальной щит', desc: 'Получаемый урон −6%', fx: { dmgRed: 0.06 } },
  { id: 9, name: 'Ярость волка', desc: 'Физ. атака +8%, скорость атаки +5%', fx: { patk: 0.08, atkSpd: 0.05 } },
  { id: 10, name: 'Стальная воля', desc: 'Физ. и маг. защита +8%', fx: { pdef: 0.08, mdef: 0.08 } },
  { id: 11, name: 'Мудрость', desc: 'Маг. атака +12%', fx: { matk: 0.12 } },
  { id: 12, name: 'Поток маны', desc: 'Мана +20%', fx: { maxMp: 0.20 } },
  { id: 13, name: 'Ясный разум', desc: 'Маг. защита +12%', fx: { mdef: 0.12 } },
  { id: 14, name: 'Быстрое чтение', desc: 'Перезарядка умений −10%', fx: { cdr: 0.10 } },
  { id: 15, name: 'Источник сил', desc: 'Восстановление маны +50%', fx: { mpRegen: 0.5 } },
  { id: 16, name: 'Искра', desc: 'Маг. атака +6%, крит +5%', fx: { matk: 0.06, crit: 0.05 } },
  { id: 17, name: 'Бодрость', desc: 'Восстановление здоровья +50%', fx: { hpRegen: 0.5 } },
  { id: 18, name: 'Дар мудрецов', desc: 'Опыт за монстров +8%', fx: { exp: 0.08 } },
  { id: 19, name: 'Золотая рука', desc: 'Адена с монстров +12%', fx: { adena: 0.12 } },
  { id: 20, name: 'Звериный нюх', desc: 'Шанс добычи +10%', fx: { drop: 0.10 } },
  { id: 21, name: 'Щит духа', desc: 'Урон −4%, маг. защита +5%', fx: { dmgRed: 0.04, mdef: 0.05 } },
  { id: 22, name: 'Уклонение', desc: 'Шанс увернуться +8%', fx: { evade: 0.08 } },
  { id: 23, name: 'Страж', desc: 'Здоровье +8%, физ. защита +5%', fx: { maxHp: 0.08, pdef: 0.05 } },
  { id: 24, name: 'Воля героя', desc: 'Все атаки и защиты +4%', fx: { patk: 0.04, matk: 0.04, pdef: 0.04, mdef: 0.04 } }
];
const PRESETS = [
  { id: 1, name: 'Воин', desc: 'Сила, защита, здоровье, скорость атаки', ids: [1, 2, 3, 4, 6, 9, 10, 17] },
  { id: 2, name: 'Маг', desc: 'Маг. атака, мана, защита, быстрые умения', ids: [11, 12, 13, 14, 15, 16, 21, 17] },
  { id: 3, name: 'Лучник', desc: 'Атака, критический удар, скорость, уклонение', ids: [1, 4, 5, 6, 7, 9, 22, 24] },
  { id: 4, name: 'Танк', desc: 'Защита, здоровье, меньше урона', ids: [2, 3, 8, 10, 21, 23, 17, 24] }
];
// особый бафф с вывески «Neff»: в списке баффера его нет, действует 15 минут
const NEFF = { id: 25, name: 'Свет Neff', desc: 'Скорость атаки +15%', fx: { atkSpd: 0.15 }, dur: 15 * 60 * 1000 };
BUFFS.push(NEFF);
const byId = new Map(BUFFS.map(b => [b.id, b]));

module.exports = function (World) {
  Object.assign(World.prototype, {
    /** сумма эффектов действующих баффов игрока */
    buffMods(c) {
      const m = {}, now = Date.now();
      for (const id in (c.buffs || {})) {
        if (c.buffs[id] <= now) continue; const b = byId.get(+id); if (!b) continue;
        for (const k in b.fx) m[k] = (m[k] || 0) + b.fx[k];
      }
      for (const k in CAPS) if (m[k] > CAPS[k]) m[k] = CAPS[k];
      return m;
    },
    capMods(m) { for (const k in CAPS) if (m[k] > CAPS[k]) m[k] = CAPS[k]; return m; },
    md(e, k) { return (e.mod && e.mod[k]) || 0; },
    buffList(c) {
      const now = Date.now(), l = Object.keys(c.buffs || {}).filter(id => c.buffs[id] > now).map(id => { const B = BUFFS.find(x => x.id === +id) || {}; return { id: +id, left: Math.round((c.buffs[id] - now) / 1000), n: B.name || '', d: B.desc || '' }; });
      if (c.bless > now) l.push({ id: 100, left: Math.round((c.bless - now) / 1000), n: 'Благословение', d: 'Если вас убьют, баффы не пропадут: исчезнет только это благословение.' });
      return l;
    },
    buffPush(e) { e.sess.send(json(S.BUFFS, { list: this.buffList(e.char), max: SLOTS })); },
    buffRefresh(e) {
      const fh = e.hp >= e.maxHp - 1; this.recalc(e); if (fh) e.hp = e.maxHp;
      e.sess.send(this.userInfo(e)); this.tell(e, this.statusPacket(e)); this.buffPush(e);
    },
    /** вызывается раз в секунду: снимает истёкшие */
    buffTick(now) {
      for (const s of this.players.values()) {
        const e = s.ent; if (!e) continue; const b = e.char.buffs || {};
        let gone = false; for (const id in b) if (b[id] <= now) { delete b[id]; gone = true; }
        if (e.char.bless && e.char.bless <= now) { e.char.bless = 0; this.buffPush(e); this.sysmsg(s, 'Благословение закончилось.'); }
        if (gone) { this.sysmsg(s, 'Действие одного из баффов закончилось.'); this.buffRefresh(e); }
      }
    },
    buffOpen(sess, n) {
      const e = sess.ent, lvl = e.level, p = price(lvl);
      sess.send(json(S.NPC, {
        id: n.id, name: n.name, kind: 'buff', free: p === 0 ? 1 : 0, dur: DUR_MS / 60000, slots: SLOTS,
        buffs: BUFFS.filter(b => b.id !== NEFF.id).map(b => ({ id: b.id, name: b.name, desc: b.desc, price: p })),
        presets: PRESETS.map(s => ({ id: s.id, name: s.name, desc: s.desc, ids: s.ids, price: Math.round(s.ids.length * p * SET_K) }))
      }));
      this.buffPush(e);
    },
    /** нажатие на вывеску «Neff»: бесплатный бафф скорости атаки на 15 минут (повторное нажатие обновляет время) */
    neffTap(sess) {
      const e = sess.ent; if (!e || e.dead) return;
      const c = e.char; c.buffs = c.buffs || {};
      const now = Date.now();
      const active = Object.keys(c.buffs).filter(k => c.buffs[k] > now && +k !== NEFF.id).length;
      if (!(c.buffs[NEFF.id] > now) && active >= SLOTS) return this.sysmsg(sess, 'Не хватает места: одновременно действует не больше ' + SLOTS + ' баффов. Снимите лишние.');
      c.buffs[NEFF.id] = now + NEFF.dur;
      this.buffRefresh(e); store.save();
      this.sysmsg(sess, 'Вывеска Neff светится: скорость атаки +15% на 15 минут.');
    },
    /** act: 1 — один бафф, 2 — набор, 3 — снять все */
    buffAction(sess, npcId, act, id) {
      const e = sess.ent; if (!e || e.dead) return;
      const n = this.nearNpc(sess, npcId, 'buff'); if (!n) return;
      const c = e.char; c.buffs = c.buffs || {};
      const now = Date.now(), p = price(e.level);
      if (act === 3) { c.buffs = {}; this.buffRefresh(e); return this.sysmsg(sess, 'Все баффы сняты.'); }
      let ids;
      if (act === 1) { if (!byId.has(id) || id === NEFF.id) return; ids = [id]; }
      else if (act === 2) { const s = PRESETS.find(x => x.id === id); if (!s) return; ids = s.ids; }
      else return;
      const active = new Set(Object.keys(c.buffs).filter(k => c.buffs[k] > now).map(Number));
      const fresh = ids.filter(i => !active.has(i)).length;
      if (active.size + fresh > SLOTS) return this.sysmsg(sess, 'Не хватает места: одновременно действует не больше ' + SLOTS + ' баффов. Снимите лишние.');
      const cost = act === 2 ? Math.round(ids.length * p * SET_K) : p;
      if (c.adena < cost) return this.sysmsg(sess, 'Не хватает адены: нужно ' + cost + '.');
      c.adena -= cost;
      for (const i of ids) c.buffs[i] = now + DUR_MS;
      this.buffRefresh(e); this.sendInv(sess); store.save();
      this.sysmsg(sess, act === 2 ? 'Набор «' + PRESETS.find(x => x.id === id).name + '» наложен' + (cost ? ' за ' + cost + ' адены.' : ' бесплатно.') : byId.get(id).name + ' наложен' + (cost ? ' за ' + cost + ' адены.' : ' бесплатно.'));
    }
  });
};
module.exports.BUFFS = BUFFS; module.exports.PRESETS = PRESETS; module.exports.SLOTS = SLOTS; module.exports.price = price;
