'use strict';
/* Боты-герои. Живут внутри сервера как обычные игроки: ходят, бьют монстров, берут и сдают задания,
   покупают зелья и снаряжение, дерутся на Поле Раздора, меняются с игроками и общаются в чате.
   Всё делают теми же вызовами, что и настоящий клиент, поэтому действуют все обычные правила и ограничения.
   Боты помечены: значок у ника, метка «Бот» в окне героя, счётчик в онлайне, честный ответ на вопрос «ты бот?».
   Нейросети на сервере нет: разговор строится по правилам (см. botchat.js). */
const { Reader, S } = require('./proto');
const X = require('./content');
const D = require('./data');
const store = require('./store');
const cfg = require('./config');
const talk = require('./botchat');

const dist = (a, b) => Math.hypot(a.x - b.x, a.y - b.y);
const rnd = (a, b) => a + Math.floor(Math.random() * (b - a + 1));
const chance = p => Math.random() < p;
const NPC_R = 260, TALK_R = 1200, THINK_MS = 1100;

// индекс мест охоты: (моб, координаты); подземелья и Поле Раздора не берём
const HUNT = D.SPAWNS.map(s => ({ s, m: D.MOBS.find(m => m.id === s.mob) })).filter(o => o.m && !o.m.boss && !X.dungeonAt(o.s) && !X.inWar(o.s));
const mobName = id => (D.MOBS.find(m => m.id === id) || {}).name || 'монстров';
const townName = pos => { const t = D.nearestTown(pos); return t ? t.name : 'карте'; };

const PERSONAS = [
  { style: 'casual', chatty: 0.8, pvp: false, trader: false },
  { style: 'casual', chatty: 0.6, pvp: true, trader: false },
  { style: 'laconic', chatty: 0.3, pvp: true, trader: false },
  { style: 'formal', chatty: 0.5, pvp: false, trader: true },
  { style: 'casual', chatty: 0.9, pvp: false, trader: false },
  { style: 'laconic', chatty: 0.4, pvp: true, trader: false },
  { style: 'casual', chatty: 0.7, pvp: true, trader: true }
];

// ники ботов свободные (значки, пробелы, символы), но без управляющих знаков и в пределах поля чата
const okBotName = s => typeof s === 'string' && s.length >= 3 && s.length <= 24 && !/[\u0000-\u001f|<>]/.test(s) && s === s.trim();

class Bots {
  constructor(world) {
    this.world = world; this.list = []; this.claims = new Map(); this.lastWide = 0; this.now = () => Date.now();
    world.botCount = 0; this.npcs = [...world.ents.values()].filter(e => e.type === 2);
  }

  // ---------- создание и вход
  start(names) {
    const w = this.world, db = store.raw();
    // герои-боты прежнего списка, которых больше нет, убираем из базы, чтобы не висели в рейтингах
    const keep = new Set(names.map(n => 'bot:' + String(n).toLowerCase()));
    for (const acc of Object.values(db.accounts)) if (acc.login.startsWith('bot:') && !keep.has(acc.login)) for (const id of [...acc.chars]) store.delChar(acc.login, id);
    names.forEach((name, i) => {
      if (!okBotName(name) || this.list.some(b => b.name.toLowerCase() === name.toLowerCase())) return;
      const login = 'bot:' + name.toLowerCase();
      if (!db.accounts[login]) db.accounts[login] = { login, salt: 'bot', hash: '!', created: Date.now(), chars: [], banned: true };
      let c = store.charsOf(login)[0];
      if (!c) {
        if (store.nameTaken(name)) { console.log('бот «' + name + '»: имя занято игроком, пропускаю'); return; }
        const race = i % 5, cls = i % 3 === 0 ? 1 : 0, st = D.statsOf(race, cls, 1), t0 = X.startTown(race);
        c = store.addChar(login, { name, race, cls, sex: i % 2, level: 1, exp: 0, sp: 0, x: t0.x + rnd(-80, 80), y: t0.y + rnd(40, 120), hp: st.maxHp, mp: st.maxMp, created: Date.now(), bot: true });
      }
      c.bot = true;
      const sess = { ip: 'bot', bot: true, close() {}, last: Date.now(), send: buf => this.onPacket(b, buf) };
      const b = { name: c.name, char: c, sess, e: null, persona: PERSONAS[i % PERSONAS.length], mem: {}, recent: [], outbox: [], goal: null, doing: 'стою в городе', nextThink: Date.now() + rnd(500, 8000) + i * 700,
        nextAmbient: Date.now() + rnd(60000, 240000), chains: {}, potAt: 0, equipAt: 0, shopAt: 0, warAt: Date.now() + rnd(120000, 600000), lvAt: c.level, quest: null, wantParty: null, deal: null };
      b.potCount = () => this.potCount(b, 'hp'); b.wantsPotion = tpl => this.wantsPotion(b, tpl);
    b.e = w.join(sess, c); w.botCount++; this.list.push(b);
    });
    if (this.list.length) console.log('боты в игре: ' + this.list.map(b => b.name).join(', '));
  }
  isBot(e) { return !!(e && e.sess && e.sess.bot); }
  count() { return this.list.length; }

  // ---------- то, что боту «приходит по сети»
  onPacket(b, buf) {
    try {
      const op = buf[2]; if (op !== S.CHAT && op !== S.TRADE && op !== S.TRADE_REQ && op !== S.PARTY_INVITE && op !== S.EXP) return;
      const r = new Reader(buf.subarray(3));
      if (op === S.CHAT) { const ch = r.u8(), id = r.i32(), who = r.str(30), text = r.str(200); this.hear(b, ch, id, who, text); }
      else if (op === S.TRADE_REQ) { b.tradeReqAt = this.now() + rnd(1200, 3500); b.tradeFrom = r.str(30); }
      else if (op === S.TRADE) { let o = null; try { o = JSON.parse(r.str(2000)); } catch (e) { return; } b.tradeState = o; b.tradeAt = this.now() + rnd(700, 1800); }
      else if (op === S.PARTY_INVITE) { b.inviteAt = this.now() + rnd(1500, 4000); }
      else if (op === S.EXP) { b.lvAt = Math.max(b.lvAt, b.e ? b.e.level : 0); }
    } catch (e) { /* чужой или повреждённый пакет не должен ронять сервер */ }
  }

  // ---------- общий ход (каждые полсекунды)
  tick() {
    const now = this.now();
    for (const b of this.list) {
      try {
        b.e = b.sess.ent; if (!b.e) continue;
        this.flush(b, now);
        if (b.tradeReqAt && now >= b.tradeReqAt) { b.tradeReqAt = 0; if (!b.e.dead && !b.e.trade) this.world.tradeAction(b.sess, 1, ''); }
        if (b.tradeAt && now >= b.tradeAt) { b.tradeAt = 0; this.tradeThink(b, now); }
        if (b.inviteAt && now >= b.inviteAt) { b.inviteAt = 0; if (!b.e.party && b.sess.invite) this.world.partyAction(b.sess, 1, ''); }
        if (now < b.nextThink) continue;
        b.nextThink = now + THINK_MS + rnd(0, 500);
        this.think(b, now);
        this.ambient(b, now);
      } catch (err) { if (!b.errLogged) { b.errLogged = 1; console.error('бот ' + b.name + ':', err && err.stack || err); } }
    }
    if (this.claims.size > 300) for (const [k, t] of this.claims) if (now - t > 60000) this.claims.delete(k);
  }

  // ---------- чат
  say(b, ch, text, to, delay) {
    if (!text) return;
    b.outbox.push({ at: this.now() + (delay != null ? delay : 1200 + text.length * 55 + rnd(0, 1500)), ch, text, to });
    if (b.outbox.length > 5) b.outbox.shift();
  }
  flush(b, now) {
    if (!b.outbox.length || b.e.dead) return;
    const m = b.outbox[0]; if (now < m.at) return;
    const wide = m.ch === 1 || m.ch === 2;
    if (wide && (b.e.level < 3 || now - this.lastWide < 20000)) { if (now - m.at > 30000) b.outbox.shift(); return; }
    b.outbox.shift(); if (wide) this.lastWide = now;
    const text = m.ch === 5 ? '/г ' + m.text : m.text;
    this.world.chat(b.sess, m.ch === 5 ? 0 : m.ch, text, m.to || '');
  }
  hear(b, ch, id, who, text) {
    if (id === b.e.id || !b.e || b.e.dead) return;
    const sp = this.world.ents.get(id), fromBot = this.isBot(sp), now = this.now();
    const near = !!sp && dist(sp, b.e) <= TALK_R;
    const tn = talk.norm(text), named = talk.names(b).some(n => tn.includes(n));
    const mem = b.mem[who] || (b.mem[who] = { t: 0 });
    // человек ответил боту без обращения по имени, пока шёл разговор: продолжаем
    const cont = !fromBot && ch === 0 && near && now - (mem.t || 0) < 45000 && mem.last;
    let p = talk.shouldAnswer(b, { ch, text, near });
    if (cont) p = Math.max(p, 0.85);
    if (fromBot) {                                // разговор двух ботов: только если обратились к этому боту, и не дольше четырёх реплик подряд
      const k = [b.name, who].sort().join('|'), c = (b.chains[k] = b.chains[k] || { n: 0, t: 0 });
      if (now - c.t > 600000) c.n = 0;
      if (!named || c.n >= 4) return;
      c.n++; c.t = now; p = 0.85;
    }
    if (!p || !chance(p)) return;
    if (!named && !cont && ch !== 3) { const key = ch + ':' + who + ':' + text; if (this.claims.has(key)) return; this.claims.set(key, now); }
    const lvl = sp ? sp.level : 0;
    const out = talk.reply(b, { who, text, ch, lvl, fromBot });
    if (!out) return;
    if (ch === 3) this.say(b, 3, out, who);
    else this.say(b, ch === 5 ? 5 : ch, ch === 0 && named && !fromBot ? out : out);
    if (!fromBot && b.wantParty === who) { b.wantParty = null; if (!b.e.party && !b.e.dead) this.world.partyAction(b.sess, 0, who); }
    if (b.deal && b.deal.with === who) b.deal.until = now + 120000;
  }
  /** бот сам заводит разговор, если рядом другой бот, и иногда пишет в торговый чат о том, что у него правда есть */
  ambient(b, now) {
    if (now < b.nextAmbient || b.e.dead || b.goal && b.goal.type === 'war') return;
    b.nextAmbient = now + Math.round((240000 + rnd(0, 300000)) / Math.max(0.3, b.persona.chatty));
    if (b.e.level < 3) return;
    const mate = this.list.find(o => o !== b && o.e && !o.e.dead && dist(o.e, b.e) < 800);
    if (mate && chance(0.7)) { this.say(b, 0, talk.opener(b, mate.e)); return; }
    const sale = this.surplus(b);
    if (sale && chance(0.5)) { b.deal = { tpl: sale.t, price: Math.max(1, X.ITEMS[sale.t].price), with: null, until: now + 240000 }; this.say(b, 2, 'Продам ' + X.ITEMS[sale.t].name + ' ×' + sale.n + ' по ' + b.deal.price + 'а за штуку, обмен у ' + townName(b.e) + '.'); return; }
    if (chance(0.3)) this.say(b, 0, talk.opener(b, null));
  }
  surplus(b) { return b.char.items.filter(i => !i.eq && X.ITEMS[i.t].use && i.n >= 12).sort((a, c) => c.n - a.n)[0] || null; }
  wantsPotion(b, tpl) { const T = X.ITEMS[tpl]; const have = b.char.items.filter(i => i.t === tpl).reduce((s, i) => s + i.n, 0); return !!(T && T.use) && have < 15; }

  // ---------- обмен с игроками и ботами
  tradeThink(b, now) {
    const w = this.world, e = b.e, st = b.tradeState; if (!e.trade || !st || !st.open) { b.tradeSince = 0; return; }
    if (!b.tradeSince) { b.tradeSince = now; b.tradeNag = 0; }
    const c = b.char, mine = st.mine || { items: [], adena: 0 }, theirs = st.theirs || { items: [], adena: 0 };
    const val = (l, k) => l.reduce((s, x) => s + (X.ITEMS[x.t] ? X.ITEMS[x.t].price * x.n * k : 0), 0);
    const potionsOnly = l => l.every(x => X.ITEMS[x.t] && X.ITEMS[x.t].use);
    const offerItems = (items, adena) => w.tradeAction(b.sess, 3, JSON.stringify({ items, adena }));
    // чужие вещи: берём только зелья, платим до 60% цены
    if (theirs.items.length && potionsOnly(theirs.items) && theirs.items.every(x => this.wantsPotion(b, x.t) || true) && !mine.items.length) {
      const pay = Math.min(c.adena, Math.floor(val(theirs.items, 0.6)));
      if (mine.adena !== pay) return offerItems([], pay);
      if (st.theirOk && !st.myOk) return w.tradeAction(b.sess, 4, '');
    }
    // нас просят товар за адену: предлагаем зелья по цене магазина
    else if (theirs.adena > 0 && !theirs.items.length && !mine.adena && !mine.items.length) {
      const stock = c.items.filter(i => !i.eq && X.ITEMS[i.t].use && i.n > 0).sort((a, d) => X.ITEMS[d.t].price - X.ITEMS[a.t].price);
      const want = b.deal && b.deal.tpl ? stock.find(i => i.t === b.deal.tpl) : null;
      const fit = i => { const p = X.ITEMS[i.t].price, n = Math.min(i.n, Math.floor(theirs.adena / p)); return n * p; };   // что лучше всего ложится на сумму
      const pick = want || stock.filter(i => X.ITEMS[i.t].price <= theirs.adena).sort((a, d) => fit(d) - fit(a))[0];
      if (pick) { const p = X.ITEMS[pick.t].price, n = Math.min(pick.n, Math.max(1, Math.floor(theirs.adena / p))); return offerItems([{ u: pick.u, n }], 0); }
    }
    // продавец ждёт, пока покупатель подтвердит и заплатит не меньше цены товара
    if (mine.items.length && theirs.adena >= val(mine.items, 1) * 0.99) {
      if (theirs.adena > val(mine.items, 1) * 1.25 + 10) {   // переплата: честно предупреждаем и не подтверждаем
        if (!b.tradeNag) { b.tradeNag = 1; const o = e.trade.a === e ? e.trade.b : e.trade.a; this.say(b, 3, 'У меня столько товара нет: это на ' + Math.round(val(mine.items, 1)) + ' адены. Поправь сумму, я подожду.', o.name, 600); }
      } else if (st.theirOk && !st.myOk) return w.tradeAction(b.sess, 4, '');
    }
    // покупатель-бот: платит за то, что предложили
    if (b.buy && theirs.items.length && theirs.items.every(x => x.t === b.buy.tpl)) {
      const pay = Math.min(c.adena, Math.floor(val(theirs.items, 1)));
      if (mine.adena !== pay) return offerItems([], pay);
      if (!st.myOk) return w.tradeAction(b.sess, 4, '');
    }
    if (now - b.tradeSince > 60000) { w.tradeAction(b.sess, 2, ''); b.tradeSince = 0; }
    else b.tradeAt = now + 2500;
  }

  // ---------- мозг
  think(b, now) {
    const w = this.world, e = b.e, c = b.char;
    if (e.dead) {
      if (!b.deadAt) { b.deadAt = now; b.reviveIn = rnd(6000, 16000); }
      else if (now - b.deadAt > b.reviveIn) { b.deadAt = 0; b.goal = null; w.restart(b.sess); b.doing = 'только что воскрес'; }
      return;
    }
    if (e.level > b.lvAt) { b.lastLevelUp = now; b.lvAt = e.level; b.equipAt = 0; if (e.level >= 3 && chance(0.4)) this.say(b, 0, 'Ура, ' + e.level + '-й уровень!'); }
    if (e.trade) { b.doing = 'меняюсь'; return; }
    this.care(b, now);
    if (e.party && b.goal && b.goal.type !== 'war') { const lead = e.party.leader; if (lead && lead !== e && !this.isBot(lead) && dist(lead, e) < 5000) { this.follow(b, lead, now); return; } }
    if (!b.goal || now > b.goal.until) b.goal = this.choose(b, now);
    const g = b.goal;
    switch (g.type) {
      case 'hunt': this.hunt(b, now, g); break;
      case 'war': this.war(b, now, g); break;
      case 'rest': this.rest(b, now, g); break;
      case 'npc': this.toNpc(b, now, g); break;
      case 'wait': b.doing = g.text || 'жду у города'; if (g.deal && !(b.deal && b.deal.until > now)) g.until = 0; break;
      default: b.goal = null;
    }
  }

  /** зелья, мана, снаряжение */
  care(b, now) {
    const w = this.world, e = b.e, c = b.char;
    if (now - b.potAt > 2500) {
      const pot = kind => c.items.filter(i => X.ITEMS[i.t].use && X.ITEMS[i.t].use[kind] && i.n > 0).sort((a, d) => X.ITEMS[d.t].use[kind] - X.ITEMS[a.t].use[kind]);
      const hpNeed = e.maxHp - e.hp, mpNeed = e.maxMp - e.mp;
      if (e.hp < e.maxHp * 0.5) { const p = pot('hp').find(i => X.ITEMS[i.t].use.hp <= Math.max(hpNeed * 1.3, 100)) || pot('hp').slice(-1)[0]; if (p) { w.useItem(b.sess, p.u); b.potAt = now; } }
      else if (e.maxMp > 0 && e.mp < e.maxMp * 0.25) { const p = pot('mp').slice(-1)[0]; if (p && X.ITEMS[p.t].use.mp <= mpNeed * 1.5) { w.useItem(b.sess, p.u); b.potAt = now; } }
    }
    if (now - b.equipAt > 25000) {
      b.equipAt = now;
      const best = {};
      for (const it of c.items) {
        const T = X.ITEMS[it.t]; if (T.slot === undefined || T.lvl > e.level || (T.cls !== undefined && T.cls !== c.cls)) continue;
        const sc = (T.patk || 0) + (T.matk || 0) + (T.pdef || 0) + (T.mdef || 0) + (it.p || 0) * 3;
        if (!best[T.slot] || sc > best[T.slot].sc) best[T.slot] = { it, sc };
      }
      for (const s in best) { const o = best[s].it; if (!o.eq && !c.items.some(i => i.eq && X.ITEMS[i.t].slot === o.slot && i !== o && this.score(i) >= best[s].sc)) w.useItem(b.sess, o.u); }
    }
  }
  score(it) { const T = X.ITEMS[it.t]; return (T.patk || 0) + (T.matk || 0) + (T.pdef || 0) + (T.mdef || 0) + (it.p || 0) * 3; }
  potCount(b, kind) { return b.char.items.filter(i => X.ITEMS[i.t].use && X.ITEMS[i.t].use[kind]).reduce((s, i) => s + i.n, 0); }

  /** что делать дальше */
  choose(b, now) {
    const e = b.e, c = b.char, w = this.world, lvl = e.level;
    // 1) лавка: кончились зелья и есть деньги
    if (this.potCount(b, 'hp') < 4 && c.adena >= 120 && now - b.shopAt > 90000) return { type: 'npc', npc: 'shop', until: now + 240000, then: 'shop' };
    // 2) профессия
    if (lvl >= X.PROF_LVL && !c.prof && c.adena >= X.PROF_PRICE) return { type: 'npc', npc: 'master', until: now + 300000, then: 'prof' };
    // 3) задания: сдать готовое, взять новое, зайти к жителю «поговори»
    const q = this.questPlan(b);
    if (q) return Object.assign({ until: now + 300000 }, q);
    // 4) Поле Раздора для бойцов
    if (b.persona.pvp && lvl >= 20 && now > b.warAt && this.potCount(b, 'hp') >= 5 && chance(0.6)) { b.warAt = now + rnd(15, 40) * 60000; return { type: 'war', until: now + rnd(5, 9) * 60000 }; }
    if (b.persona.pvp && now > b.warAt) b.warAt = now + 5 * 60000;
    // 5) охота
    const act = this.activeKill(b);
    return { type: 'hunt', until: now + rnd(40, 100) * 1000, quest: act };
  }
  activeKill(b) {
    for (const d of X.QUESTS) { const s = b.char.quests[d.id]; if (s && s.s === 0 && (d.mob || d.any)) return d; }
    return null;
  }
  giverNpc(b, d) {
    let best = null, bd = 1e9;
    for (const n of this.npcs) if (n.npc.kind === 'quest' && X.giverOf(n.npc) === d.giver) { const k = dist(n, b.e); if (k < bd) { bd = k; best = n; } }
    return best;
  }
  /** следующий шаг по заданиям или null */
  questPlan(b) {
    const w = this.world, c = b.char, e = b.e;
    // сдать
    for (const d of X.QUESTS) { const s = c.quests[d.id]; if (s && s.s === 1) { const n = this.giverNpc(b, d); if (n) return { type: 'npc', npcId: n.id, then: 'turnin', qid: d.id }; } }
    // «поговори»
    for (const d of X.QUESTS) {
      const s = c.quests[d.id]; if (s && s.s === 0 && d.visit) {
        let best = null, bd = 1e9; for (const n of this.npcs) if (n.npc.kind === d.visit) { const k = dist(n, e); if (k < bd) { bd = k; best = n; } }
        if (best && bd < 12000) return { type: 'npc', npcId: best.id, then: 'visit' };
      }
    }
    // взять новое: не больше двух боевых заданий сразу
    const active = X.QUESTS.filter(d => c.quests[d.id] && c.quests[d.id].s === 0).length;
    if (active >= 2) return null;
    let bestN = null, bestQ = null, bd = 1e9;
    for (const n of this.npcs) {
      if (n.npc.kind !== 'quest') continue; const k = dist(n, e); if (k > 9000 || k > bd) continue;
      const offers = w.questOffers(c, e.level, X.giverOf(n.npc)).filter(o => o.state === 0);
      const ok = offers.map(o => X.QUESTS.find(d => d.id === o.id)).filter(d => d && (d.mob && !d.boss || d.any || d.visit) && !d.dun && !d.pvp && !(d.mob && (D.MOBS.find(m => m.id === d.mob) || {}).boss) && (!d.mob || this.spawnNear(d.mob, n, 9000)));
      if (ok.length) { bd = k; bestN = n; bestQ = ok[0]; }
    }
    if (bestN) return { type: 'npc', npcId: bestN.id, then: 'accept', qid: bestQ.id };
    return null;
  }
  spawnNear(mob, pos, r) { return HUNT.some(o => o.m.id === mob && dist(o.s, pos) < r); }

  // ---------- ходьба и действия у жителей
  walk(b, x, y, r, now) {
    const e = b.e, d = Math.hypot(x - e.x, y - e.y); if (d <= r) { if (e.moving) this.world.stop(b.sess); return true; }
    if (!e.moving || now - (b.moveAt || 0) > 5000 || Math.hypot(x - (b.moveX || 0), y - (b.moveY || 0)) > 150) { b.moveAt = now; b.moveX = x; b.moveY = y; this.world.moveTo(b.sess, x + rnd(-30, 30), y + rnd(-30, 30)); }
    return false;
  }
  toNpc(b, now, g) {
    const w = this.world, e = b.e, c = b.char;
    let n = g.npcId ? w.ents.get(g.npcId) : null;
    if (!n && g.npc) { let bd = 1e9; for (const x of this.npcs) if (x.npc.kind === g.npc && !x.npc.cur) { const k = dist(x, e); if (k < bd) { bd = k; n = x; } } }
    if (!n) { b.goal = null; return; }
    b.doing = g.then === 'shop' ? 'иду в лавку в «' + townName(n) + '»' : g.then === 'turnin' || g.then === 'accept' ? 'иду к старосте в «' + townName(n) + '»' : g.then === 'prof' ? 'иду к наставнику' : 'иду к жителю в «' + townName(n) + '»';
    if (!this.walk(b, n.x, n.y + 60, NPC_R - 90, now)) return;
    if (g.then === 'shop') {
      w.npcOpen(b.sess, n.id); this.shop(b, n); b.shopAt = now;
    } else if (g.then === 'prof') {
      const pr = X.PROFS.filter(p => p.cls === c.cls)[rnd(0, 1)]; if (pr) w.chooseProf(b.sess, n.id, pr.id);
    } else if (g.then === 'turnin') { w.npcOpen(b.sess, n.id); w.questAction(b.sess, n.id, g.qid, 1); }
    else if (g.then === 'accept') { w.npcOpen(b.sess, n.id); w.questAction(b.sess, n.id, g.qid, 0); }
    else if (g.then === 'visit') w.npcOpen(b.sess, n.id);
    b.goal = null; b.nextThink = now + rnd(500, 1500);
  }
  shop(b, n) {
    const w = this.world, c = b.char, e = b.e, stock = n.npc.stock || [];
    const inv = k => b.char.items.filter(i => X.ITEMS[i.t].use && X.ITEMS[i.t].use[k]).reduce((s, i) => s + i.n, 0);
    // снаряжение: лучшая вещь в каждый слот не дороже половины денег
    for (let slot = 0; slot < 4; slot++) {
      const cur = c.items.filter(i => i.eq && X.ITEMS[i.t].slot === slot).map(i => this.score(i))[0] || 0;
      const cand = stock.map(t => ({ t, T: X.ITEMS[t] })).filter(o => o.T.slot === slot && o.T.lvl <= e.level && (o.T.cls === undefined || o.T.cls === c.cls) && o.T.price <= c.adena * 0.5)
        .map(o => Object.assign(o, { sc: (o.T.patk || 0) + (o.T.matk || 0) + (o.T.pdef || 0) + (o.T.mdef || 0) })).sort((a, d) => d.sc - a.sc)[0];
      if (cand && cand.sc > cur && !c.items.some(i => i.t === cand.t)) w.buy(b.sess, n.id, cand.t, 1);
    }
    // зелья: лучшее по уровню из того, что можно себе позволить
    const best = kind => stock.map(t => ({ t, T: X.ITEMS[t] })).filter(o => o.T.use && o.T.use[kind] && o.T.price * 10 <= c.adena).sort((a, d) => d.T.use[kind] - a.T.use[kind])[0];
    const hp = best('hp'), mp = best('mp');
    const target = b.persona.trader ? 40 : 20;
    if (hp && inv('hp') < target) w.buy(b.sess, n.id, hp.t, Math.min(target - inv('hp'), Math.floor(c.adena * 0.6 / hp.T.price)) || 0);
    if (mp && (c.cls === 1 || b.persona.trader) && inv('mp') < 12) w.buy(b.sess, n.id, mp.t, Math.min(12 - inv('mp'), Math.floor(c.adena * 0.3 / mp.T.price)) || 0);
    b.equipAt = 0;
  }

  // ---------- охота
  hunt(b, now, g) {
    const w = this.world, e = b.e, d = g.quest, L = e.level;
    if (d && !(b.char.quests[d.id] && b.char.quests[d.id].s === 0)) { b.goal = null; return; }
    const fits = m => {
      if (m.type !== 1 || m.dead || m.boss || X.dungeonAt(m) || !b.sess.known.has(m.id)) return false;
      if (d && d.mob) return m.tpl === d.mob;
      if (d && d.any) return m.level >= d.any[0] && m.level <= d.any[1];
      return m.level >= Math.max(1, L - 3) && m.level <= L + (L < 12 ? 1 : 2);
    };
    // отбиваемся от тех, кто уже напал
    let t = w.ents.get(e.target);
    if (!t || t.dead || t.type !== 1) {
      t = null; let bd = 1e9;
      for (const m of w.near(e.x, e.y)) { if (m.type !== 1 || m.dead || m.target !== e.id) continue; const k = dist(m, e); if (k < bd && b.sess.known.has(m.id)) { bd = k; t = m; } }
      if (!t) { bd = 1e9; for (const m of w.near(e.x, e.y)) { if (!fits(m)) continue; const k = dist(m, e); if (k < bd) { bd = k; t = m; } } }
      if (t) { w.setTarget(b.sess, t.id); w.attack(b.sess, t.id); }
    }
    b.doing = t ? 'охочусь на «' + t.name + '» (' + t.level + ') у «' + townName(e) + '»' : 'ищу, на кого поохотиться';
    if (t) { this.fight(b, t, now); if (e.hp < e.maxHp * 0.3 && !this.potCount(b, 'hp')) b.goal = { type: 'rest', until: now + 90000 }; return; }
    // никого рядом: идём к ближайшему подходящему месту
    if (!g.spot || now > (g.spotUntil || 0) || dist(e, g.spot) < 200) {
      const cand = HUNT.filter(o => d && d.mob ? o.m.id === d.mob : d && d.any ? o.m.level >= d.any[0] && o.m.level <= d.any[1] : o.m.level >= Math.max(1, L - 2) && o.m.level <= L + 1)
        .map(o => ({ o, k: dist(o.s, e) })).sort((a, c) => a.k - c.k).slice(0, 14);
      if (!cand.length) { b.goal = { type: 'rest', until: now + 20000 }; return; }
      const o = cand[rnd(0, Math.min(5, cand.length - 1))].o; g.spot = { x: o.s.x, y: o.s.y }; g.spotUntil = now + 60000;
    }
    this.walk(b, g.spot.x, g.spot.y, 150, now);
  }
  fight(b, t, now) {
    const w = this.world, e = b.e;
    if (e.target !== t.id || !e.auto) { w.setTarget(b.sess, t.id); w.attack(b.sess, t.id); }
    if (now - (b.skAt || 0) < 1500) return;
    b.skAt = now;
    const skills = w.skillsOf(e).filter(k => k.kind === 'dmg' || k.kind === 'buff');
    const ready = skills.filter(k => now >= (e.cds[k.id] || 0) && e.mp >= k.mp + 5);
    const buff = ready.find(k => k.kind === 'buff'), dmg = ready.filter(k => k.kind === 'dmg').sort((a, c) => (c.mult || 0) - (a.mult || 0))[0];
    const pick = buff && chance(0.5) ? buff : dmg;
    if (pick) w.skill(b.sess, pick.id);
  }
  rest(b, now, g) {
    const w = this.world, e = b.e, t = D.nearestTown(e);
    b.doing = 'отдыхаю после боя';
    if (t && dist(e, t) > 250 && !D.inSafe(e)) { this.walk(b, t.x, t.y + 100, 200, now); return; }
    if (e.hp >= e.maxHp * 0.85 && e.mp >= e.maxMp * 0.6) b.goal = null;
    else if (b.char.adena >= 120 && this.potCount(b, 'hp') < 3 && now - b.shopAt > 60000) b.goal = { type: 'npc', npc: 'shop', until: now + 240000, then: 'shop' };
  }
  follow(b, lead, now) {
    const w = this.world, e = b.e;
    b.doing = 'иду в группе с «' + lead.name + '»';
    const t = w.ents.get(lead.target);
    if (t && t.type === 1 && !t.dead && b.sess.known.has(t.id) && dist(e, t) < 700) { this.fight(b, t, now); return; }
    if (dist(e, lead) > 350) this.walk(b, lead.x, lead.y, 250, now);
  }

  // ---------- Поле Раздора
  war(b, now, g) {
    const w = this.world, e = b.e, W = X.WAR;
    b.doing = 'дерусь на Поле Раздора';
    if (!X.inWar(e)) { if (this.walk(b, W.x + rnd(-400, 400), W.y + rnd(-400, 400), 300, now) === false) return; }
    if (!e.pvp) w.pvpToggle(b.sess, 1);
    if (e.hp < e.maxHp * 0.3 && !this.potCount(b, 'hp')) { b.goal = { type: 'rest', until: now + 120000 }; return; }
    let t = w.ents.get(e.target);
    if (!t || t.dead || t.type !== 0 || !w.pvpOk(e, t)) {
      t = null; let bd = 1e9;
      for (const p of w.near(e.x, e.y, true)) { if (p === e || p.type !== 0 || p.dead || !b.sess.known.has(p.id) || !w.pvpOk(e, p)) continue; const k = dist(p, e); if (k < bd) { bd = k; t = p; } }
      if (t) { w.setTarget(b.sess, t.id); w.attack(b.sess, t.id); if (chance(0.15) && e.level >= 3) this.say(b, 0, talk.pick(b, ['Эй, кто тут смелый?', 'Бой так бой.', 'Ну, показывай, чему научился.']), '', 300); }
    }
    if (t) this.fight(b, t, now);
    else if (now - (b.wanderAt || 0) > 9000) { b.wanderAt = now; w.moveTo(b.sess, W.x + rnd(-W.r * 0.6, W.r * 0.6), W.y + rnd(-W.r * 0.6, W.r * 0.6)); }
  }
}

module.exports = { Bots, HUNT };
