'use strict';
/* Игровые системы: сумка и снаряжение, торговля, добыча, умения, задания. Добавляются к World. */
const { Writer, S } = require('./proto');
const D = require('./data');
const X = require('./content');
const store = require('./store');
const cfg = require('./config');

const CAP = 60, NPC_R = 260;
const dist = (a, b) => Math.hypot(a.x - b.x, a.y - b.y);
const rnd = (a, b) => a + Math.floor(Math.random() * (b - a + 1));
const stackable = t => X.ITEMS[t].slot === undefined;
const json = (op, obj) => new Writer(op).str(JSON.stringify(obj)).done();

module.exports = function install(World) {
  Object.assign(World.prototype, {
    // ---------- жители деревни
    spawnNpcs() {
      this.npcs = [];
      for (const n of X.NPCS) {
        const e = { id: 268400000 + n.tpl, type: 2, tpl: n.tpl, name: n.name, level: 1, x: n.x, y: n.y, hx: 0, maxHp: 1, hp: 1, maxMp: 0, mp: 0, speed: 0,
          dead: false, dx: n.x, dy: n.y, moving: false, target: 0, npc: n };
        this.ents.set(e.id, e); this.npcs.push(e);
      }
    },

    // ---------- сумка
    initChar(c) {
      if (c.items) return;
      c.items = []; c.nextUid = 1; c.adena = 0; c.quests = {};
      const w = this.addItem(c, c.cls === 1 ? 2 : 1, 1), a = this.addItem(c, 10, 1);
      if (w) w.eq = true; if (a) a.eq = true;
      this.addItem(c, 100, 5); if (c.cls === 1) this.addItem(c, 102, 5);
    },
    addItem(c, tpl, n) {
      const T = X.ITEMS[tpl]; if (!T) return null;
      if (stackable(tpl)) {
        const ex = c.items.find(i => i.t === tpl);
        if (ex) { ex.n += n; return ex; }
      }
      if (c.items.length >= CAP) return null;
      const it = { u: c.nextUid++, t: tpl, n: stackable(tpl) ? n : 1, eq: false };
      c.items.push(it);
      if (!stackable(tpl) && n > 1) for (let i = 1; i < n; i++) this.addItem(c, tpl, 1);
      return it;
    },
    invPacket(c) { return json(S.INV, { adena: c.adena, cap: CAP, items: c.items.map(i => ({ u: i.u, t: i.t, n: i.n, e: i.eq ? 1 : 0, p: i.p || 0 })) }); },
    sendInv(sess) { sess.send(this.invPacket(sess.ent.char)); },
    sendAll(sess) {
      const c = sess.ent.char;
      const defs = {}; for (const k in X.ITEMS) { const T = X.ITEMS[k]; defs[k] = Object.assign({}, T); }
      sess.send(json(S.ITEMDEF, { defs, slots: X.SLOTS, ench: X.ENCH }));
      this.sendInv(sess); this.sendSkills(sess); this.sendQuests(sess);
    },
    recalc(e) {
      const c = e.char, st = D.statsOf(c.race, c.cls, e.level);
      for (const it of c.items) {
        if (!it.eq) continue; const T = X.ITEMS[it.t];
        const k = 1 + (it.p || 0) * (T.slot === 0 ? X.ENCH.wMul : X.ENCH.aMul);
        st.patk += (T.patk || 0) * k; st.matk += (T.matk || 0) * k; st.pdef += (T.pdef || 0) * k; st.mdef += (T.mdef || 0) * k;
      }
      const pr = c.prof && X.PROFS.find(x => x.id === c.prof);
      if (pr) { const m = pr.m; st.maxHp = Math.floor(st.maxHp * (m.hp || 1)); st.maxMp = Math.floor(st.maxMp * (m.mp || 1)); st.patk = Math.floor(st.patk * (m.patk || 1) * 10) / 10; st.pdef = Math.floor(st.pdef * (m.pdef || 1) * 10) / 10; st.matk = Math.floor(st.matk * (m.matk || 1) * 10) / 10; st.mdef = Math.floor(st.mdef * (m.mdef || 1) * 10) / 10; }
      const m = this.buffMods(c); e.mod = m;
      for (const it of c.items) { if (!it.eq) continue; const fx = (X.ITEMS[it.t] || {}).fx; if (fx) for (const k in fx) m[k] = (m[k] || 0) + fx[k]; }
      for (const k of X.SKILLS) if (k.kind === 'passive' && this.skillMine(k, c) && e.level >= k.lvl) for (const f in k.fx) m[f] = (m[f] || 0) + k.fx[f];
      this.groupMods(e, m);
      this.capMods(m);
      st.patk *= 1 + (m.patk || 0); st.pdef *= 1 + (m.pdef || 0); st.matk *= 1 + (m.matk || 0); st.mdef *= 1 + (m.mdef || 0);
      st.maxHp = Math.floor(st.maxHp * (1 + (m.maxHp || 0))); st.maxMp = Math.floor(st.maxMp * (1 + (m.maxMp || 0)));
      st.atkSpd = Math.round(st.atkSpd * (1 + (m.atkSpd || 0))); st.speed *= 1 + (m.speed || 0); e.speed = st.speed;
      e.st = st; e.maxHp = st.maxHp; e.maxMp = st.maxMp; e.hp = Math.min(e.hp, e.maxHp); e.mp = Math.min(e.mp, e.maxMp);
    },
    /** воскресить павшего героя на месте; frac — доля здоровья */
    resurrect(t, frac) {
      t.dead = false; t.hp = Math.max(1, Math.ceil(t.maxHp * frac)); t.mp = Math.ceil(t.maxMp * 0.25); t.target = 0; t.auto = false; t.moving = false; t.queued = null;
      t.sess.send(this.userInfo(t)); this.tell(t, this.spawnPacket(t)); this.tell(t, this.statusPacket(t));
    },
    /** цель для воскрешения: павший игрок рядом, которого видит воскрешающий */
    resTarget(sess, range) {
      const e = sess.ent, t = this.ents.get(e.target);
      if (!t || t.type !== 0 || !t.dead || t === e || !sess.known.has(t.id)) { this.sysmsg(sess, 'Выберите павшего героя: нажмите на него.'); return null; }
      if (dist(e, t) > range) { this.sysmsg(sess, 'Он слишком далеко: подойдите ближе.'); return null; }
      return t;
    },
    useItem(sess, uid) {
      const e = sess.ent; if (!e || e.dead) return;
      const c = e.char, it = c.items.find(i => i.u === uid); if (!it) return;
      const T = X.ITEMS[it.t];
      if (T.res) {
        const t = this.resTarget(sess, 450); if (!t) return;
        it.n -= 1; if (it.n <= 0) c.items = c.items.filter(i => i !== it);
        this.resurrect(t, T.res); this.sendInv(sess); store.save();
        this.sysmsg(sess, 'Вы воскресили героя ' + t.name + '.'); this.sysmsg(t.sess, e.name + ' воскресил вас свитком.');
        return;
      }
      if (T.slot !== undefined) {
        if (it.eq) it.eq = false;
        else {
          if (e.level < T.lvl) return this.sysmsg(sess, 'Нужен уровень ' + T.lvl + '.');
          if (T.cls !== undefined && T.cls !== c.cls) return this.sysmsg(sess, 'Это оружие для другого класса.');
          const same = c.items.filter(o => o.eq && X.ITEMS[o.t].slot === T.slot), mx = X.SLOT_MAX[T.slot] || 1;
          while (same.length >= mx) same.shift().eq = false;
          it.eq = true;
        }
        this.recalc(e); sess.send(this.userInfo(e)); this.sendInv(sess); store.save(); return;
      }
      if (T.use) {
        const now = Date.now(), kinds = [T.use.hp ? 'hp' : null, T.use.mp ? 'mp' : null].filter(Boolean);
        sess.potAt = sess.potAt || {};
        if (kinds.some(k => now < (sess.potAt[k] || 0))) return this.sysmsg(sess, 'Зелье перезаряжается.');
        for (const k of kinds) { sess.potAt[k] = now + X.POT_CD[k]; sess.send(new Writer(S.SKILL_USE).i32(k === 'hp' ? -1 : -2).i32(X.POT_CD[k]).done()); }
        if (T.use.hp) e.hp = Math.min(e.maxHp, e.hp + T.use.hp);
        if (T.use.mp) e.mp = Math.min(e.maxMp, e.mp + T.use.mp);
        if (--it.n <= 0) c.items = c.items.filter(i => i !== it);
        this.tell(e, this.statusPacket(e)); this.sendInv(sess); store.save(); return;
      }
      this.sysmsg(sess, 'Этот предмет можно продать торговцу.');
    },

    /** Усиление вещи свитком: uid вещи */
    enchant(sess, uid) {
      const e = sess.ent; if (!e || e.dead) return;
      if (e.trade) return this.sysmsg(sess, 'Во время обмена усиливать нельзя.');
      const c = e.char, it = c.items.find(i => i.u === uid); if (!it) return;
      const T = X.ITEMS[it.t], E = X.ENCH;
      if (!T || T.slot === undefined || T.slot >= 4) return this.sysmsg(sess, 'Усиливать можно оружие и броню, бижутерию нельзя.');
      const p = it.p || 0; if (p >= E.max) return this.sysmsg(sess, 'Вещь уже усилена до максимума.');
      const sc = T.slot === 0 ? 230 : 231, need = E.need(T.lvl || 1), have = c.items.find(i => i.t === sc);
      if (!have || have.n < need) return this.sysmsg(sess, 'Нужно свитков: ' + need + ' (' + X.ITEMS[sc].name + ').');
      have.n -= need; if (have.n <= 0) c.items = c.items.filter(i => i !== have);
      const next = p + 1, ok = next <= E.safe || Math.random() < E.chance[next];
      const nm = T.name;
      if (ok) { it.p = next; this.sysmsg(sess, nm + ' усилено до +' + next + '.'); if (next >= 8) for (const o of this.players.values()) this.sysmsg(o, e.name + ' усилил ' + nm + ' до +' + next + '!'); }
      else { it.p = Math.max(E.safe, p - E.drop); this.sysmsg(sess, 'Не получилось. ' + nm + ' теперь +' + it.p + '.'); }
      if (it.eq) { this.recalc(e); sess.send(this.userInfo(e)); }
      this.sendInv(sess); store.save();
    },

    // ---------- торговля
    nearNpc(sess, id, kind) {
      const n = this.ents.get(id); if (!n || n.type !== 2 || (kind && n.npc.kind !== kind)) return null;
      if (dist(sess.ent, n) > NPC_R) { this.sysmsg(sess, 'Подойдите ближе.'); return null; }
      return n;
    },
    npcOpen(sess, id) {
      const e = sess.ent; if (!e || e.dead) return;
      const n = this.nearNpc(sess, id); if (!n) return;
      this.questVisit(sess, n.npc.kind);
      if (n.npc.kind === 'shop') {
        if (n.npc.cur === 'honor') sess.send(json(S.NPC, { id: n.id, name: n.name, kind: 'shop', cur: 'honor', have: e.char.honor | 0, title: X.honorRank(e.char.honorTotal | 0), stock: n.npc.stock.map(t => ({ t, price: X.ITEMS[t].honor })), sellk: 0 }));
        else sess.send(json(S.NPC, { id: n.id, name: n.name, kind: 'shop', stock: n.npc.stock.map(t => ({ t, price: X.ITEMS[t].price })), sellk: X.SELL_K }));
      } else if (n.npc.kind === 'master') {
        const c = e.char, opts = X.PROFS.filter(x => x.cls === c.cls);
        sess.send(json(S.NPC, { id: n.id, name: n.name, kind: 'master', lvl: X.PROF_LVL, price: X.PROF_PRICE, cur: c.prof || 0, curName: (X.PROFS.find(x => x.id === c.prof) || {}).name || '', can: !c.prof && e.level >= X.PROF_LVL ? 1 : 0, opts: opts.map(x => ({ id: x.id, name: x.name, desc: x.desc })) }));
      } else if (n.npc.kind === 'gate') {
        { const dg = X.DUNGEONS.find(d => d.id === n.npc.dg) || X.DUNGEON; sess.send(json(S.NPC, { id: n.id, name: n.name, kind: 'gate', dun: n.npc.dun ? 1 : 0, dname: dg.name, lvl: dg.lvl, tier: dg.tier })); }
      } else if (n.npc.kind === 'sign') {
        this.neffTap(sess);
      } else if (n.npc.kind === 'buff') {
        this.buffOpen(sess, n);
      } else if (n.npc.kind === 'tp') {
        sess.send(json(S.NPC, { id: n.id, name: n.name, kind: 'tp', price: X.TP_PRICE, dests: this.tpDests(e.char, n.npc.town).map(t => ({ id: t.id, name: t.name, lvl: t.lvl, lv: t.lv, spot: t.spot ? 1 : 0, price: this.tpPrice(n.npc.town, t, e.level) })) }));
      } else sess.send(json(S.NPC, { id: n.id, name: n.name, kind: 'quest', quests: this.questOffers(e.char, e.level, X.giverOf(n.npc)) }));
    },
    chooseProf(sess, npcId, profId) {
      const e = sess.ent; if (!e || e.dead) return;
      const n = this.nearNpc(sess, npcId, 'master'); if (!n) return;
      const c = e.char, pr = X.PROFS.find(x => x.id === profId);
      if (c.prof) return this.sysmsg(sess, 'Вторая профессия уже выбрана.');
      if (!pr || pr.cls !== c.cls) return;
      if (e.level < X.PROF_LVL) return this.sysmsg(sess, 'Нужен уровень ' + X.PROF_LVL + '.');
      if (c.adena < X.PROF_PRICE) return this.sysmsg(sess, 'Обучение стоит ' + X.PROF_PRICE + ' адены.');
      c.adena -= X.PROF_PRICE; c.prof = pr.id;
      const fh = e.hp >= e.maxHp; this.recalc(e); e.hp = e.maxHp; e.mp = e.maxMp; void fh;
      sess.send(this.userInfo(e)); this.tell(e, this.statusPacket(e)); this.sendSkills(sess); this.sendInv(sess); this.persist(e);
      this.sysmsg(sess, 'Теперь вы — ' + pr.name + '! Получены новые умения.');
    },
    gateAction(sess, npcId, act) {
      const e = sess.ent; if (!e || e.dead) return;
      const n = this.nearNpc(sess, npcId, 'gate'); if (!n) return;
      const dg = X.DUNGEONS.find(d => d.id === n.npc.dg) || X.DUNGEON;
      if (act === 1 && !n.npc.dun) {
        if (e.level < dg.lvl) return this.sysmsg(sess, 'В «' + dg.name + '» пускают с ' + dg.lvl + ' уровня.');
        // вместе с вами проходит группа: те, кто стоит рядом и подходит по уровню
        const crew = [e];
        if (e.party && e.party.leader === e) for (const m of e.party.members) if (m !== e && !m.dead && m.level >= dg.lvl && Math.hypot(m.x - e.x, m.y - e.y) < 700) crew.push(m);
        for (const m of crew) {
          this.teleportTo(m, dg.enter.x + Math.random() * 40, dg.enter.y + Math.random() * 40 - 20);
          this.sysmsg(m.sess, 'Вы вошли в «' + dg.name + '». Назад ведут врата у входа.');
        }
        if (crew.length > 1) this.sysmsg(sess, 'Группа вошла вместе с вами: ' + crew.length + ' чел.');
      } else if (act === 2 && n.npc.dun) {
        this.teleportTo(e, dg.exit.x + Math.random() * 60 - 30, dg.exit.y + Math.random() * 20);
        this.sysmsg(sess, 'Вы вышли из подземелья.');
      }
    },
    /** куда можно переправиться из города: общие города и свой стартовый (чужие стартовые закрыты) */
    /** куда можно перенестись из города: все открытые города и места охоты не дальше 24 000 шагов */
    tpDests(c, here) {
      const h = X.TOWNS.find(t => t.id === here);
      const towns = X.TOWNS.filter(t => t.id !== here && (!t.closed || t.start === c.race));
      const spots = X.SPOTS.filter(sp => !h || Math.hypot(sp.x - h.x, sp.y - h.y) <= 24000).map(sp => Object.assign({ spot: 1 }, sp));
      const d = t => (h ? Math.hypot(t.x - h.x, t.y - h.y) : 0);
      return towns.sort((a, b) => d(a) - d(b)).concat(spots.sort((a, b) => d(a) - d(b)));
    },
    /** цена зависит от расстояния и уровня (новичкам дешевле); из стартового города ближайший общий город — бесплатно */
    tpPrice(here, to, level) {
      const h = X.TOWNS.find(t => t.id === here); if (!h) return X.TP_PRICE;
      if (h.closed && !to.spot) {
        const open = X.TOWNS.filter(t => !t.closed).sort((a, b) => Math.hypot(a.x - h.x, a.y - h.y) - Math.hypot(b.x - h.x, b.y - h.y))[0];
        if (open && open.id === to.id) return 0;
      }
      const k = Math.min(1, 0.35 + (level || 80) / 50);
      return Math.max(50, Math.round((80 + Math.hypot(to.x - h.x, to.y - h.y) / 22) * k / 10) * 10);
    },
    teleport(sess, npcId, townId) {
      const e = sess.ent; if (!e || e.dead) return;
      const n = this.nearNpc(sess, npcId, 'tp'); if (!n) return;
      const c = e.char, t = this.tpDests(c, n.npc.town).find(x => x.id === townId); if (!t) return;
      if (e.level < t.lvl) return this.sysmsg(sess, 'Для этого селения нужен уровень ' + t.lvl + '.');
      const price = this.tpPrice(n.npc.town, t, e.level); if (c.adena < price) return this.sysmsg(sess, 'Телепорт стоит ' + price + ' адены.');
      c.adena -= price;
      this.teleportTo(e, t.x + (Math.random() * 60 - 30), t.y + (t.spot ? 60 : 110) + Math.random() * 30);
      this.sendInv(sess); this.sysmsg(sess, 'Вы перенеслись: ' + t.name + '.'); store.save();
    },
    /** мгновенный перенос игрока в точку: сбрасывает цель и обновляет окружение у него и у соседей */
    teleportTo(e, x, y) {
      const sess = e.sess;
      e.x = x; e.y = y; e.dx = x; e.dy = y; e.moving = false; e.auto = false; e.target = 0; e.queued = null;
      sess.send(new Writer(S.TELEPORT).i32(e.id).f32(e.x).f32(e.y).done());
      for (const id of [...sess.known]) { sess.known.delete(id); sess.send(new Writer(S.DESPAWN).i32(id).done()); }
      this.refreshView(sess);
      for (const o of this.players.values()) if (o !== sess && o.known.delete(e.id)) o.send(new Writer(S.DESPAWN).i32(e.id).done());
    },
    buy(sess, id, tpl, n) {
      const e = sess.ent; if (!e || e.dead) return;
      const npc = this.nearNpc(sess, id, 'shop'); if (!npc) return;
      n = Math.max(1, Math.min(99, n | 0)); if (!npc.npc.stock.includes(tpl)) return;
      const T = X.ITEMS[tpl], c = e.char;
      if (npc.npc.cur === 'honor') {
        const hc = T.honor * n;
        if ((c.honor | 0) < hc) return this.sysmsg(sess, 'Не хватает чести: нужно ' + hc + ', у вас ' + (c.honor | 0) + '.');
        if (T.lvl && e.level < T.lvl) return this.sysmsg(sess, 'Нужен ' + T.lvl + ' уровень.');
        if (!this.addItem(c, tpl, n)) return this.sysmsg(sess, 'Сумка заполнена.');
        c.honor -= hc; this.sendInv(sess); if (e.st) this.charInfo(sess); this.sysmsg(sess, 'Куплено за честь: ' + T.name + (n > 1 ? ' ×' + n : '') + '.'); store.save(); return;
      }
      const cost = T.price * n;
      if (c.adena < cost) return this.sysmsg(sess, 'Не хватает адены.');
      if (!this.addItem(c, tpl, n)) return this.sysmsg(sess, 'Сумка заполнена.');
      c.adena -= cost; this.sendInv(sess); this.sysmsg(sess, 'Куплено: ' + T.name + (n > 1 ? ' ×' + n : '') + '.'); store.save();
    },
    sell(sess, uid, n) {
      const e = sess.ent; if (!e || e.dead) return;
      const c = e.char, it = c.items.find(i => i.u === uid); if (!it || it.eq) return;
      const near = this.npcs.find(x => x.npc.kind === 'shop' && !x.npc.cur && dist(e, x) <= NPC_R); if (!near) return this.sysmsg(sess, 'Подойдите к торговцу.');
      n = Math.max(1, Math.min(it.n, n | 0)); const T = X.ITEMS[it.t], gain = Math.max(1, Math.floor(T.price * X.SELL_K)) * n;
      it.n -= n; if (it.n <= 0) c.items = c.items.filter(i => i !== it);
      c.adena += gain; this.sendInv(sess); this.sysmsg(sess, 'Продано: ' + T.name + (n > 1 ? ' ×' + n : '') + ', получено ' + gain + ' адены.'); store.save();
    },

    // ---------- добыча
    onKill(p, m, noDrop) {
      this.dailyEvent(p, 'kill', m); this.pvpWash(p, m); this.botWatch(p);
      const c = p.char, dr = noDrop ? null : X.DROPS[m.tpl], got = [];
      if (dr) {
        const k = p.level - m.level > 8 ? 0.3 : 1;
        const ad = Math.floor(rnd(dr.adena[0], dr.adena[1]) * X.RATE_ADENA * k * (1 + this.md(p, 'adena')));
        if (ad > 0) { c.adena += ad; got.push(ad + ' адены'); }
        for (const [t, ch, a, b] of dr.items) if (Math.random() < Math.min(1, ch * X.RATE_DROP * k * (1 + this.md(p, 'drop')))) {
          const n = rnd(a, b); if (this.addItem(c, t, n)) got.push(X.ITEMS[t].name + (n > 1 ? ' ×' + n : ''));
          else { this.sysmsg(p.sess, 'Сумка заполнена, добыча потеряна.'); }
        }
        if (got.length) this.sysmsg(p.sess, 'Добыча: ' + got.join(', ') + '.');
        this.sendInv(p.sess);
      }
      let q = false;
      const dgm = X.dungeonAt(m);
      for (const d of X.QUESTS) { const s = c.quests[d.id]; if (s && s.s === 0 && (d.mob ? d.mob === m.tpl : d.any ? (m.level >= d.any[0] && m.level <= d.any[1]) : d.dun ? !!dgm && dgm.id === d.dun : false)) { s.n = Math.min(d.need, s.n + 1); if (s.n >= d.need) { s.s = 1; this.sysmsg(p.sess, 'Задание «' + d.name + '» выполнено. Вернитесь к ' + ((X.NPCS.find(n => n.tpl === d.giver) || {}).name || 'заказчику') + '.'); } q = true; } }
      if (q) { this.sendQuests(p.sess); store.save(); }
    },

    // ---------- задания
    /** задания «поговори с жителем»: засчитываются, когда герой открыл нужного жителя */
    questVisit(sess, kind) {
      const c = sess.ent.char; let q = false;
      for (const d of X.QUESTS) {
        const s = c.quests[d.id];
        if (s && s.s === 0 && d.visit === kind) { s.n = 1; s.s = 1; q = true; this.sysmsg(sess, 'Задание «' + d.name + '» выполнено. Вернитесь к старосте за наградой.'); }
      }
      if (q) { this.sendQuests(sess); store.save(); }
    },
    /** победа над игроком, за которую дали честь, идёт в задания «Закон арены» */
    questPvp(k) {
      const c = k.char; let q = false;
      for (const d of X.QUESTS) {
        const s = c.quests[d.id];
        if (s && s.s === 0 && d.pvp) { s.n = Math.min(d.need, s.n + 1); q = true; if (s.n >= d.need) { s.s = 1; this.sysmsg(k.sess, 'Задание «' + d.name + '» выполнено. Вернитесь к старосте за наградой.'); } }
      }
      if (q) { this.sendQuests(k.sess); store.save(); }
    },
    questExp(d) {
      const m = D.MOBS.find(x => x.id === (d.mob || d.ref));
      return Math.max(50, Math.round(d.need * m.exp * cfg.rates.xp * d.k / 50) * 50);
    },
    questOffers(c, level, giver) {
      const out = [];
      for (const d of X.QUESTS) {
        if (giver && d.giver !== giver) continue;
        const s = c.quests[d.id];
        if (s && s.s === 2) continue;
        const prevOk = !d.prev || (c.quests[d.prev] && c.quests[d.prev].s === 2);
        if (!prevOk) continue;
        out.push({ id: d.id, name: d.name, text: d.text, need: d.need, lvl: d.lvl, n: s ? s.n : 0, state: s ? s.s + 1 : (level >= d.lvl ? 0 : -1), reward: this.rewardText(d, c) });
        if (!s && level < d.lvl) break;
      }
      return out;
    },
    rewardItems(d, c) { const l = []; for (const [t, n] of d.items || []) l.push([t, n]); if (d.byCls) l.push([d.byCls[c.cls], 1]); return l; },
    rewardText(d, c) { return [this.questExp(d) + ' опыта', d.adena + ' адены'].concat(this.rewardItems(d, c).map(([t, n]) => X.ITEMS[t].name + (n > 1 ? ' ×' + n : ''))).join(', '); },
    questList(c) { return X.QUESTS.filter(d => c.quests[d.id] && c.quests[d.id].s < 2).map(d => ({ id: d.id, name: d.name, need: d.need, hint: d.hint || '', giver: d.giver, n: c.quests[d.id].n, s: c.quests[d.id].s })); },
    sendQuests(sess) { sess.send(json(S.QUESTS, { list: this.questList(sess.ent.char) })); },
    questAction(sess, npcId, qid, action) {
      const e = sess.ent; if (!e || e.dead) return;
      const npc = this.nearNpc(sess, npcId, 'quest'); if (!npc) return;
      const c = e.char, d = X.QUESTS.find(x => x.id === qid); if (!d || d.giver !== X.giverOf(npc.npc)) return;
      const s = c.quests[qid];
      if (action === 0) {
        const prevOk = !d.prev || (c.quests[d.prev] && c.quests[d.prev].s === 2);
        if (s || !prevOk || d.giver !== X.giverOf(npc.npc)) return;
        if (e.level < d.lvl) return this.sysmsg(sess, 'Нужен уровень ' + d.lvl + '.');
        c.quests[qid] = { n: 0, s: 0 }; this.sysmsg(sess, 'Задание принято: ' + d.name + '.');
      } else {
        if (!s || s.s !== 1) return;
        const items = this.rewardItems(d, c);
        if (c.items.length + items.length > CAP) return this.sysmsg(sess, 'Освободите место в сумке.');
        s.s = 2; if (d.skill === 40) { c.bless = c.bless || 0; c.blessKnown = 1; } c.adena += d.adena; for (const [t, n] of items) this.addItem(c, t, n);
        this.addExp(e, this.questExp(d)); this.sendInv(sess);
        this.sysmsg(sess, 'Задание «' + d.name + '» сдано. Награда: ' + this.rewardText(d, c) + '.');
        if (d.skill) { this.sendSkills(sess); this.sysmsg(sess, 'Вы изучили умение «Благословение»!'); }
      }
      this.sendQuests(sess); store.save();
      sess.send(json(S.NPC, { id: npc.id, name: npc.name, kind: 'quest', quests: this.questOffers(c, e.level, X.giverOf(npc.npc)) }));
    },

    // ---------- умения
    skillMine(k, c) { if (k.learn) return !!c[k.learn]; return k.cls === c.cls && (!k.prof || k.prof === c.prof); },
    /** умение заменено более сильным, которое уже изучено (в панели и в бою остаётся только оно) */
    skillOld(k, e) { return X.SKILLS.some(o => o.repl === k.id && this.skillMine(o, e.char) && e.level >= o.lvl); },
    skillsOf(e) { return X.SKILLS.filter(k => this.skillMine(k, e.char) && e.level >= k.lvl && !this.skillOld(k, e)); },
    sendSkills(sess) {
      const e = sess.ent;
      const all = X.SKILLS.filter(k => this.skillMine(k, e.char) && !this.skillOld(k, e)).map(k => ({ id: k.id, name: k.name, lvl: k.lvl, mp: k.mp, cd: k.cd, desc: k.desc, ok: e.level >= k.lvl ? 1 : 0, kind: k.kind, range: k.range || 0, dur: k.dur || 0, aoe: k.aoe ? 1 : 0, magic: k.magic ? 1 : 0 }));
      sess.send(json(S.SKILLS, { list: all }));
    },
    /** окно «Персонаж»: все показатели одним пакетом */
    charInfo(sess) {
      const e = sess.ent; if (!e) return; const c = e.char, st = e.st, m = e.mod || {}, cl = c.clanId && store.raw().clans[c.clanId];
      const r = x => Math.round(x * 100) / 100;
      sess.send(json(S.CHARINFO, {
        name: e.name, race: c.race, cls: c.cls, prof: c.prof || 0, level: e.level, exp: e.exp, expFrom: D.expFor(e.level), expTo: D.expFor(e.level + 1), sp: e.sp,
        hp: e.hp, maxHp: e.maxHp, mp: e.mp, maxMp: e.maxMp, patk: r(st.patk), pdef: r(st.pdef), matk: r(st.matk), mdef: r(st.mdef), atkSpd: st.atkSpd, speed: Math.round(st.speed), range: st.range,
        crit: r(0.08 + (m.crit || 0)), miss: r(Math.max(0, 0.05 - (m.acc || 0))), evade: r(m.evade || 0), dmgRed: r(m.dmgRed || 0), cdr: r(m.cdr || 0), hpRegen: r(m.hpRegen || 0), mpRegen: r(m.mpRegen || 0),
        expBonus: r(m.exp || 0), adenaBonus: r(m.adena || 0), dropBonus: r(m.drop || 0), adena: c.adena | 0, pk: c.pkn | 0, karma: c.karma | 0, clan: cl ? cl.name : '', pvp: e.pvp ? 1 : 0, bot: sess.bot ? 1 : 0, ...this.honorInfo(e), pvpDmg: r(m.pvpDmg || 0), pvpRed: r(m.pvpRed || 0), war: X.inWar(e) ? 1 : 0,
        passives: X.SKILLS.filter(k => k.kind === 'passive' && this.skillMine(k, c) && e.level >= k.lvl).length,
      }));
    },
    skill(sess, id) {
      const e = sess.ent; if (!e || e.dead) return;
      const sk = this.skillsOf(e).find(k => k.id === id); if (!sk) return;
      if (sk.kind === 'passive') return this.sysmsg(sess, sk.name + ' — пассивное умение, оно действует всегда.');
      const now = Date.now();
      if (now < (e.cds[id] || 0)) return this.sysmsg(sess, sk.name + ': ещё перезаряжается.');
      if (e.mp < sk.mp) return this.sysmsg(sess, 'Не хватает маны.');
      if (sk.kind === 'dmg' && sk.at === 'self') {
        const foes = this.aoeTargets(e, e, sk);
        if (!foes.length) return this.sysmsg(sess, 'Рядом нет врагов.');
        if (!this.ents.get(e.target) || !foes.includes(this.ents.get(e.target))) e.target = foes[0].id;
        this.cast(e, sk, foes[0]);
      } else if (sk.kind === 'dmg') {
        const t = this.ents.get(e.target);
        if (!t || t.dead || (t.type !== 1 && !(t.type === 0 && this.pvpOk(e, t))) || !sess.known.has(t.id)) return this.sysmsg(sess, 'Выберите цель.');
        if (dist(e, t) > sk.range + 20) { e.queued = { id, until: now + 8000 }; e.auto = true; return; }
        this.cast(e, sk, t);
      } else if (sk.kind === 'res') {
        const t = this.resTarget(sess, sk.range + 20); if (!t) return;
        this.cast(e, sk, t);
      } else if (sk.kind === 'bless') {
        let t = this.ents.get(e.target);
        if (!t || t.type !== 0 || t.dead || t === e || !sess.known.has(t.id)) t = e;
        else if (dist(e, t) > sk.range + 20) return this.sysmsg(sess, 'Цель слишком далеко.');
        this.cast(e, sk, t);
      } else this.cast(e, sk, e);
    },
    stepQueued(e, now) {
      const q = e.queued; if (!q) return;
      const sk = X.SKILLS.find(k => k.id === q.id), t = this.ents.get(e.target);
      if (!sk || !t || t.dead || now > q.until) { e.queued = null; return; }
      if (dist(e, t) <= sk.range + 20) { e.queued = null; if (now >= (e.cds[sk.id] || 0) && e.mp >= sk.mp) this.cast(e, sk, t); }
    },
    /** враги в радиусе умения вокруг центра: монстры и, во время осады, чужие игроки */
    aoeTargets(e, center, sk) {
      const out = [];
      for (const m of this.ents.values()) {
        if (m === e || m.dead || dist(m, center) > sk.aoe) continue;
        if (m.type === 1 || (m.type === 0 && this.pvpOk(e, m))) out.push(m);
      }
      out.sort((a, b) => dist(a, center) - dist(b, center));
      return out.slice(0, X.AOE_MAX);
    },
    cast(e, sk, t) {
      const now = Date.now();
      const cd = Math.round(sk.cd * (1 - this.md(e, 'cdr')));
      e.mp -= sk.mp; e.cds[sk.id] = now + cd; e.combatUntil = now + 8000; this.dailyEvent(e, 'skill');
      e.sess.send(new Writer(S.SKILL_USE).i32(sk.id).i32(cd).done());
      if (sk.kind === 'dmg' && sk.aoe) {
        e.auto = true; if (sk.at !== 'self') e.target = t.id;
        for (const m of this.aoeTargets(e, sk.at === 'self' ? e : t, sk)) { if (m.dead) continue; this.strike(e, m, { mult: sk.mult, magic: !!sk.magic }); if (!m.dead && m.type === 1) m.target = e.id; }
      }
      else if (sk.kind === 'dmg') { e.auto = true; e.target = t.id; this.strike(e, t, { mult: sk.mult, magic: !!sk.magic }); if (!t.dead) t.target = e.id; }
      else if (sk.kind === 'buff') { e.buffUntil = now + sk.dur; e.buffMul = sk.patk; this.sysmsg(e.sess, sk.name + ': ' + sk.desc); }
      else if (sk.kind === 'guard') { e.guardUntil = now + sk.dur; e.guardMul = sk.pdef; this.sysmsg(e.sess, sk.name + ': ' + sk.desc); }
      else if (sk.kind === 'gheal') {
        const grp = e.party ? e.party.members.filter(m => !m.dead && dist(m, e) <= 800) : [e];
        for (const m of grp) { m.hp = Math.min(m.maxHp, m.hp + Math.ceil(m.maxHp * sk.heal)); this.tell(m, this.statusPacket(m)); }
      }
      else if (sk.kind === 'res') {
        this.resurrect(t, sk.res);
        this.sysmsg(e.sess, 'Вы воскресили героя ' + t.name + '.'); this.sysmsg(t.sess, e.name + ' воскресил вас.');
      }
      else if (sk.kind === 'bless') {
        t.char.bless = now + sk.dur; this.buffPush(t); store.save();
        this.sysmsg(e.sess, t === e ? 'Вы благословили себя на час.' : 'Вы благословили героя ' + t.name + ' на час.');
        if (t !== e) this.sysmsg(t.sess, e.name + ' благословил вас на час: смерть не отнимет ваши баффы.');
      }
      else if (sk.kind === 'heal') { e.hp = Math.min(e.maxHp, e.hp + Math.ceil(e.maxHp * sk.heal)); }
      this.tell(e, this.statusPacket(e));
    }
  });
};
