'use strict';
const express = require('express');
const { z } = require('zod');
const { asyncHandler, authRequired, requirePerm } = require('../middleware');

const querySchema = z.object({
  limit: z.coerce.number().int().transform(n => Math.min(500, Math.max(1, n))).default(100)
}).strict();

function build(prisma) {
  const router = express.Router();
  router.use(authRequired(prisma));
  router.get('/', requirePerm('audit:read'), asyncHandler(async (req, res) => {
    const { limit } = querySchema.parse(req.query);
    const logs = await prisma.auditLog.findMany({
      where: { clinicId: req.user.clinicId },
      orderBy: { createdAt: 'desc' }, take: limit,
      include: { user: { select: { name: true, email: true } } }
    });
    res.json(logs.map(l => ({ ...l, meta: safeParse(l.meta) })));
  }));
  return router;
}
function safeParse(s) { try { return JSON.parse(s); } catch { return {}; } }
module.exports = { build };
