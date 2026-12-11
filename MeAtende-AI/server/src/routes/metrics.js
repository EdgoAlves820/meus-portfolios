'use strict';
const express = require('express');
const { z } = require('zod');
const { asyncHandler, authRequired, requirePerm } = require('../middleware');

/* Métricas honestas (M9): derivadas só dos agendamentos reais.
   - Janela termina "hoje" no fuso da clínica.
   - revenue = receita REALIZADA (status done, preço do tipo).
   - expectedRevenue = prevista (pending/confirmed).
   - chats/slaOk/aiShare = null (não há conversas reais; integrações são
     sandbox). O frontend deve tratar null como "sem dados", não zero.
   - days validado com Zod e limitado a 1..1825 (sem 500). */
const querySchema = z.object({
  days: z.coerce.number().int().transform(n => Math.min(1825, Math.max(1, n))).default(90)
}).strict();

function dateKeyInTimezone(date, timezone) {
  const parts = new Intl.DateTimeFormat('en-CA', {
    timeZone: timezone, year: 'numeric', month: '2-digit', day: '2-digit'
  }).formatToParts(date);
  const v = Object.fromEntries(parts.map(p => [p.type, p.value]));
  return `${v.year}-${v.month}-${v.day}`;
}

function addDaysKey(key, delta) {
  const [y, m, d] = key.split('-').map(Number);
  const dt = new Date(Date.UTC(y, m - 1, d + delta, 12));
  return dt.toISOString().slice(0, 10);
}

function build(prisma) {
  const router = express.Router();
  router.use(authRequired(prisma));
  router.get('/', requirePerm('metrics:read'), asyncHandler(async (req, res) => {
    const { days } = querySchema.parse(req.query);
    const clinic = await prisma.clinic.findUnique({ where: { id: req.user.clinicId } });
    const timezone = clinic?.timezone || 'America/Sao_Paulo';
    const todayKey = dateKeyInTimezone(new Date(), timezone);
    const fromKey = addDaysKey(todayKey, -(days - 1));

    const appts = await prisma.appointment.findMany({
      where: {
        clinicId: req.user.clinicId,
        date: { gte: fromKey, lte: todayKey },
        status: { not: 'cancelled' }
      },
      include: { type: true }
    });

    const map = new Map();
    for (let i = 0; i < days; i++) {
      const key = addDaysKey(fromKey, i);
      map.set(key, {
        date: key, revenue: 0, expectedRevenue: 0, bookings: 0,
        chats: null, slaOk: null, aiShare: null
      });
    }
    for (const a of appts) {
      const row = map.get(a.date);
      if (!row) continue;
      row.bookings += 1;
      const price = a.type?.price || 0;
      if (a.status === 'done') row.revenue += price;
      else if (a.status === 'confirmed' || a.status === 'pending') row.expectedRevenue += price;
    }
    res.json({
      days: [...map.values()],
      meta: {
        timezone, from: fromKey, to: todayKey, source: 'appointments',
        unavailable: ['chats', 'slaOk', 'aiShare'],
        note: 'chats/slaOk/aiShare indisponíveis sem conversas reais (integrações em sandbox).'
      }
    });
  }));
  return router;
}
module.exports = { build, dateKeyInTimezone, addDaysKey };
