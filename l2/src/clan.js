'use strict';
/* Кланы: создание, приглашения, чат клана, бонус к опыту от размера клана. Добавляется к World. */
const { Writer, S } = require('./proto');
const store = require('./store');
const CREATE_LVL = 8, CREATE_PRICE = 5000, MAX_MEMBERS = 20, INVITE_MS = 30000;
const json = (op, o) => new Writer(op).str(JSON.stringify(o)).done();
const okClanName = s => /^[A-Za-zА-Яа-я0-9]{3,14}$/.test(s) && /^[A-Za-zА-Яа-я]/.test(s);
const clanLevel = n => Math.min(4, 1 + Math.floor(n / 5));

module.exports = function (World) {
  Object.assign(World.prototype, {
    clanOf(e) { const id = e && e.char && e.char.clanId; return id ? store.raw().clans[id] || null : null; },
    clanBonus(e) { const cl = this.clanOf(e); return cl ? 1 + 0.03 * clanLevel(cl.members.length) + (this.castleOfClan(cl.id) ? 0.15 : 0) : 1; },
    clanOnline(cl) { return cl.members.map(id => { const ch = store.charById(id); const s = ch && this.byName.get(ch.name.toLowerCase()); return s || null; }).filter(Boolean); },
    clanPacket(cl, forChar) {
      if (!cl) return json(S.CLAN, { has: 0 });
      const mem = cl.members.map(id => store.charById(id)).filter(Boolean).map(ch => ({ id: ch.id, name: ch.name, lvl: ch.level, on: this.byName.has(ch.name.toLowerCase()) ? 1 : 0, lead: ch.id === cl.leader ? 1 : 0 }));
      mem.sort((a, b) => b.lead - a.lead || b.on - a.on || b.lvl - a.lvl);
      return json(S.CLAN, { has: 1, name: cl.name, lvl: clanLevel(cl.members.length), bonus: Math.round(3 * clanLevel(cl.members.length)), me: forChar, leader: cl.leader === forChar ? 1 : 0, cap: MAX_MEMBERS, price: CREATE_PRICE, members: mem, castle: (() => { const k = this.castleOfClan(cl.id); return k ? { id: k.id, name: k.name, tax: Math.floor(this.castleState(k.id).tax || 0) } : null; })() });
    },
    clanPush(cl) { for (const s of this.clanOnline(cl)) s.send(this.clanPacket(cl, s.ent.char.id)); },
    clanLogin(sess) {
      const c = sess.ent.char;
      if (c.clanId && !store.raw().clans[c.clanId]) c.clanId = 0;
      const cl = this.clanOf(sess.ent);
      if (cl) { for (const s of this.clanOnline(cl)) this.sysmsg(s, 'В клане: ' + c.name + ' вошёл в игру.'); this.clanPush(cl); }
      else sess.send(this.clanPacket(null, c.id));
    },
    clanAction(sess, act, text) {
      const e = sess.ent; if (!e) return;
      text = String(text || '').trim().slice(0, 160);
      const c = e.char, cl = this.clanOf(e);
      if (act === 0) { // создать
        if (cl) return this.sysmsg(sess, 'Вы уже в клане.');
        if (e.level < CREATE_LVL) return this.sysmsg(sess, 'Создать клан можно с ' + CREATE_LVL + ' уровня.');
        if (!okClanName(text)) return this.sysmsg(sess, 'Название: 3–14 букв или цифр, первая буква обязательна.');
        const db = store.raw();
        if (Object.values(db.clans).some(x => x.name.toLowerCase() === text.toLowerCase())) return this.sysmsg(sess, 'Такое название уже занято.');
        if (c.adena < CREATE_PRICE) return this.sysmsg(sess, 'Создание клана стоит ' + CREATE_PRICE + ' адены.');
        c.adena -= CREATE_PRICE; const id = db.nextClanId++;
        db.clans[id] = { id, name: text, leader: c.id, members: [c.id], created: Date.now() }; c.clanId = id;
        this.sendInv(sess); store.save(); this.sysmsg(sess, 'Клан «' + text + '» основан!'); return this.clanPush(db.clans[id]);
      }
      if (act === 1) { // пригласить
        if (!cl || cl.leader !== c.id) return this.sysmsg(sess, 'Приглашать может только предводитель клана.');
        if (cl.members.length >= MAX_MEMBERS) return this.sysmsg(sess, 'Клан полон.');
        const t = this.byName.get(text.toLowerCase());
        if (!t || t === sess) return this.sysmsg(sess, 'Игрок «' + text + '» не в сети.');
        if (t.ent.char.clanId && this.clanOf(t.ent)) return this.sysmsg(sess, 'Игрок уже состоит в клане.');
        if (t.clanInvite && Date.now() < t.clanInvite.until) return this.sysmsg(sess, 'Игроку уже отправлено приглашение.');
        t.clanInvite = { clan: cl.id, until: Date.now() + INVITE_MS };
        t.send(new Writer(S.CLAN_INVITE).str(cl.name).str(c.name).done());
        return this.sysmsg(sess, 'Приглашение в клан отправлено: ' + t.ent.name + '.');
      }
      if (act === 2) { // принять
        const inv = sess.clanInvite; sess.clanInvite = null;
        if (!inv || Date.now() > inv.until) return this.sysmsg(sess, 'Приглашение устарело.');
        const k = store.raw().clans[inv.clan]; if (!k) return this.sysmsg(sess, 'Этого клана уже нет.');
        if (cl || k.members.length >= MAX_MEMBERS) return this.sysmsg(sess, 'Вступить не получилось.');
        k.members.push(c.id); c.clanId = k.id; store.save();
        for (const s of this.clanOnline(k)) this.sysmsg(s, c.name + ' вступает в клан.');
        return this.clanPush(k);
      }
      if (act === 3) { if (sess.clanInvite) { sess.clanInvite = null; this.sysmsg(sess, 'Приглашение отклонено.'); } return; }
      if (!cl) return;
      if (act === 4) return this.clanRemove(cl, c.id, 'вышел из клана');
      if (act === 5) { // исключить
        if (cl.leader !== c.id) return this.sysmsg(sess, 'Исключать может только предводитель.');
        const ch = [...cl.members].map(id => store.charById(id)).find(x => x && x.name.toLowerCase() === text.toLowerCase());
        if (!ch || ch.id === c.id) return;
        return this.clanRemove(cl, ch.id, 'исключён из клана');
      }
      if (act === 6) { // чат клана
        if (!text) return;
        const now = Date.now(); if (now - (sess.lastChat || 0) < 700) return; sess.lastChat = now;
        const pk = new Writer(S.CHAT).u8(6).i32(e.id).str(c.name).str(text).done();
        for (const s of this.clanOnline(cl)) s.send(pk); return;
      }
      if (act === 7) return sess.send(this.clanPacket(cl, c.id));
      if (act === 8) { // распустить
        if (cl.leader !== c.id) return this.sysmsg(sess, 'Распустить клан может только предводитель.');
        const on = this.clanOnline(cl);
        for (const id of cl.members) { const ch = store.charById(id); if (ch) ch.clanId = 0; }
        delete store.raw().clans[cl.id]; store.save();
        for (const s of on) { this.sysmsg(s, 'Клан «' + cl.name + '» распущен.'); s.send(this.clanPacket(null, s.ent.char.id)); }
      }
    },
    clanRemove(cl, charId, how) {
      const ch = store.charById(charId); if (!ch) return;
      const on = this.clanOnline(cl);
      cl.members = cl.members.filter(x => x !== charId); ch.clanId = 0;
      const gone = this.byName.get(ch.name.toLowerCase());
      if (!cl.members.length) { delete store.raw().clans[cl.id]; store.save(); if (gone) { this.sysmsg(gone, 'Клан распущен.'); gone.send(this.clanPacket(null, charId)); } return; }
      if (cl.leader === charId) cl.leader = cl.members[0];
      store.save();
      for (const s of on) this.sysmsg(s, ch.name + ' ' + how + '.');
      if (gone) gone.send(this.clanPacket(null, charId));
      this.clanPush(cl);
    },
  });
};
