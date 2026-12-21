'use strict';
/* Расчёт характеристик монстров под ожидаемое снаряжение игрока. Одна формула на все уровни, чтобы бои были ровными. */
const X = require('./content');
const cfg = require('./config');

const GEAR_LAG = 3;        // ожидаем снаряжение на 3 уровня ниже уровня монстра
const MOB_HIT_MS = 2000;
const TTK = L => 6 + 0.3 * L;            // за сколько секунд игрок убивает монстра своего уровня
const TAKEN = 0.3;                        // какую долю здоровья воина монстр снимает за это время
const KILLS = L => 4 + 0.6 * L;           // сколько убийств на уровень в «родной» зоне

function gear(cls, L) {
  const best = {}, g = { patk: 0, matk: 0, pdef: 0, mdef: 0 };
  for (const k in X.ITEMS) {
    const T = X.ITEMS[k];
    if (T.slot === undefined || T.lvl > L) continue;
    if (T.cls !== undefined && T.cls !== cls) continue;
    const sc = (T.patk || 0) + (T.matk || 0) + (T.pdef || 0);
    if (!best[T.slot] || sc > best[T.slot].sc) best[T.slot] = { T, sc };
  }
  for (const s in best) { const T = best[s].T; g.patk += T.patk || 0; g.matk += T.matk || 0; g.pdef += T.pdef || 0; g.mdef += T.mdef || 0; }
  return g;
}
function player(D, cls, L) {
  const s = D.statsOf(0, cls, L), g = gear(cls, Math.max(1, L - GEAR_LAG));
  s.patk += g.patk; s.matk += g.matk; s.pdef += g.pdef; s.mdef += g.mdef; return s;
}
// средний урон в секунду игрока класса cls уровня L по монстру с защитой def
function dps(D, cls, L, def) {
  const s = player(D, cls, L), k = 70 / (def + 20);
  const autoBase = cls === 1 ? s.matk * 0.7 : s.patk;
  let d = autoBase * k / (500000 / s.atkSpd / 1000);
  let buff = 1;
  for (const sk of X.SKILLS) {
    if (sk.cls !== cls || sk.prof || sk.lvl > L || X.SKILLS.some(o => o.repl === sk.id && o.cls === cls && !o.prof && o.lvl <= L)) continue;
    if (sk.kind === 'dmg') d += (sk.magic ? s.matk : s.patk) * sk.mult * k / (sk.cd / 1000);
    else if (sk.kind === 'buff') buff += (sk.patk - 1) * Math.min(1, sk.dur / sk.cd);
  }
  return d * (cls === 0 ? buff : 1);
}
function fill(m, D) {
  const L = m.level;
  m.def = Math.round(4 + 3.6 * L);
  const dw = dps(D, 0, L, m.def), dm = dps(D, 1, L, m.def), ttk = TTK(L);
  m.hp = Math.max(20, Math.round((dw + dm) / 2 * ttk / 5) * 5);
  const w = player(D, 0, L), hit = TAKEN * w.maxHp / (ttk * (1000 / MOB_HIT_MS));
  m.atk = Math.max(3, Math.round(hit * (w.pdef + 20) / 70));
  m.exp = Math.max(1, Math.round((D.expFor(L + 1) - D.expFor(L)) / KILLS(L) / cfg.rates.xp));
  return m;
}
module.exports = { fill, dps, player, gear, TTK, TAKEN, MOB_HIT_MS };
