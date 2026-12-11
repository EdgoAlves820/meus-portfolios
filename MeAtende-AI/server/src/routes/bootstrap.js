'use strict';
const express = require('express');
const { asyncHandler, authRequired } = require('../middleware');
const { can, publicUser, ROLE_PERMISSIONS } = require('../rbac');
const { sanitizeIntegration, ensureEncrypted } = require('../secrets');
const { publicSetting } = require('../settings-json');

/* Bootstrap filtrado por permissão (M1):
   - clinic completa só com settings:read; senão mínimo {id,name,timezone}
     (timezone é o mínimo para a agenda da recepcionista).
   - setting: operacional para todos os autenticados (horários, feriados,
     buffer, câmbio, autopilot/mode/options, playbook, quickReplies);
     aiAgent (prompt/guardrails/conhecimento) só com settings:read.
   - doctors/apptTypes só com catalog:read; patients/appointments/leads/
     users/audit/integrations conforme permissão. Sem segredos, sempre.
   Limites: patients 500, appointments 1000, leads 500, audit 50 —
   truncamento sinalizado em payload.limits (ver docs/backend-v1.2.0.md). */
function build(prisma) {
  const router = express.Router();
  router.use(authRequired(prisma));
  router.get('/', asyncHandler(async (req, res) => {
    const clinicId = req.user.clinicId;
    const role = req.user.role;
    const clinic = await prisma.clinic.findUnique({ where: { id: clinicId }, include: { setting: true } });
    if (!clinic) return res.status(404).json({ error: 'Clínica não encontrada.' });
    const { setting, ...clinicRow } = clinic;
    const fullSettings = can(role, 'settings:read');

    const payload = {
      mode: 'api',
      user: publicUser(req.user),
      permissions: ROLE_PERMISSIONS[role] || [],
      clinic: fullSettings
        ? clinicRow
        : { id: clinicRow.id, name: clinicRow.name, timezone: clinicRow.timezone },
      setting: publicSetting(setting, { full: fullSettings }),
      doctors: [],
      apptTypes: [],
      integrations: [],
      limits: { patients: 500, appointments: 1000, leads: 500, audit: 50 }
    };

    if (can(role, 'catalog:read')) {
      const [doctors, apptTypes] = await Promise.all([
        prisma.doctor.findMany({ where: { clinicId }, orderBy: { name: 'asc' } }),
        prisma.appointmentType.findMany({ where: { clinicId }, orderBy: { name: 'asc' } })
      ]);
      payload.doctors = doctors;
      payload.apptTypes = apptTypes;
    }
    if (can(role, 'integrations:read')) {
      const rows = await prisma.integration.findMany({ where: { clinicId } });
      const migrated = [];
      for (const row of rows) migrated.push(await ensureEncrypted(prisma, row));
      payload.integrations = migrated.map(sanitizeIntegration);
    }
    if (can(role, 'patients:read')) {
      payload.patients = await prisma.patient.findMany({ where: { clinicId }, orderBy: { name: 'asc' }, take: 500 });
    }
    if (can(role, 'appointments:read')) {
      payload.appointments = await prisma.appointment.findMany({
        where: { clinicId }, orderBy: [{ date: 'asc' }, { time: 'asc' }], take: 1000
      });
    }
    if (can(role, 'leads:read') && prisma.lead) {
      payload.leads = await prisma.lead.findMany({
        where: { clinicId }, orderBy: { createdAt: 'desc' }, take: 500
      });
    }
    if (can(role, 'users:read')) {
      payload.users = (await prisma.user.findMany({ where: { clinicId } })).map(publicUser);
    }
    if (can(role, 'audit:read')) {
      payload.audit = await prisma.auditLog.findMany({
        where: { clinicId }, orderBy: { createdAt: 'desc' }, take: 50
      });
    }
    res.json(payload);
  }));
  return router;
}
module.exports = { build };
