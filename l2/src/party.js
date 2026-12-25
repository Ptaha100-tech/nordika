'use strict';
/* Группа до 5 игроков: общий опыт, общий счётчик заданий, список в углу экрана. Добавляется к World. */
const { Writer, S } = require('./proto');
const MAX = 5, SHARE_R = 1500, INVITE_MS = 30000;
const dist = (a, b) => Math.hypot(a.x - b.x, a.y - b.y);
const json = (op, o) => new Writer(op).str(JSON.stringify(o)).done();

module.exports = function (World) {
  Object.assign(World.prototype, {
    partyOf(e) { return e && e.party ? e.party : null; },
    partyPacket(e) {
      const p = e.party;
      return json(S.PARTY, { members: p ? p.members.map(m => ({ id: m.id, name: m.name, lvl: m.level, hp: m.hp, mhp: m.maxHp, lead: m === p.leader ? 1 : 0 })) : [] });
    },
    partySend(p) { for (const m of p.members) m.sess.send(this.partyPacket(m)); },
    partySay(p, text) { for (const m of p.members) this.sysmsg(m.sess, text); },

    partyAction(sess, act, name) {
      const e = sess.ent; if (!e) return;
      name = String(name || '').trim().slice(0, 20);
      if (act === 0) return this.partyInvite(sess, name);
      if (act === 1) return this.partyAccept(sess);
      if (act === 2) { if (sess.invite) { sess.invite = null; this.sysmsg(sess, 'Приглашение отклонено.'); } return; }
      if (act === 3) return this.partyLeave(e);
      if (act === 4) return this.partyKick(sess, name);
    },
    partyInvite(sess, name) {
      const e = sess.ent, t = this.byName.get(name.toLowerCase());
      if (!t || t === sess) return this.sysmsg(sess, 'Игрок «' + name + '» не в сети.');
      if (e.party && e.party.leader !== e) return this.sysmsg(sess, 'Приглашать может только вожак группы.');
      if (e.party && e.party.members.length >= MAX) return this.sysmsg(sess, 'Группа полна.');
      if (t.ent.party) return this.sysmsg(sess, 'Игрок уже состоит в группе.');
      if (t.invite && Date.now() < t.invite.until) return this.sysmsg(sess, 'Игроку уже отправлено приглашение.');
      t.invite = { from: e, until: Date.now() + INVITE_MS };
      t.send(new Writer(S.PARTY_INVITE).str(e.name).done());
      this.sysmsg(sess, 'Приглашение отправлено: ' + t.ent.name + '.');
    },
    partyAccept(sess) {
      const e = sess.ent, inv = sess.invite; sess.invite = null;
      if (!inv || Date.now() > inv.until) return this.sysmsg(sess, 'Приглашение устарело.');
      if (e.party) return;
      const from = inv.from; if (!this.ents.has(from.id)) return this.sysmsg(sess, 'Пригласивший уже вышел.');
      let p = from.party;
      if (!p) { p = { leader: from, members: [from] }; from.party = p; }
      if (p.members.length >= MAX) return this.sysmsg(sess, 'Группа полна.');
      p.members.push(e); e.party = p;
      this.partySay(p, e.name + ' вступает в группу.');
      this.partySend(p);
    },
    partyLeave(e) {
      const p = e.party; if (!p) return;
      e.party = null; p.members = p.members.filter(m => m !== e);
      e.sess.send(this.partyPacket(e)); this.sysmsg(e.sess, 'Вы покинули группу.');
      if (p.members.length < 2) { for (const m of p.members) { m.party = null; this.sysmsg(m.sess, 'Группа распалась.'); m.sess.send(this.partyPacket(m)); } return; }
      if (p.leader === e) { p.leader = p.members[0]; }
      this.partySay(p, e.name + ' покидает группу.'); this.partySend(p);
    },
    partyKick(sess, name) {
      const e = sess.ent, p = e.party; if (!p || p.leader !== e) return this.sysmsg(sess, 'Исключать может только вожак.');
      const m = p.members.find(x => x.name.toLowerCase() === name.toLowerCase()); if (!m || m === e) return;
      this.partyLeave(m);
    },
    /** опыт за убитого монстра: делится между членами группы рядом; задания засчитываются всем рядом */
    partyKill(killer, mob) {
      const p = killer.party;
      if (!p) { this.giveExp(killer, mob); this.onKill(killer, mob); return; }
      const near = p.members.filter(m => !m.dead && dist(m, killer) <= SHARE_R);
      const bonus = 1 + 0.15 * (near.length - 1);
      for (const m of near) {
        this.giveExp(m, mob, bonus / near.length);
        if (m === killer || mob.boss) this.onKill(m, mob); else this.onKill(m, mob, true);
      }
    },
    partyTick() {
      const seen = new Set();
      for (const e of this.players.values()) { const p = e.ent && e.ent.party; if (p && !seen.has(p)) { seen.add(p); this.partySend(p); } }
    },
  });
};
