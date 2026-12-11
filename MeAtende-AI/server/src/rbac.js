'use strict';

const ROLES = ['GESTOR', 'DIRETOR', 'GERENTE', 'ATENDENTE', 'RECEPCIONISTA'];

// Hierarquia para gestão de usuários: ninguém cria/promove/altera alguém
// acima do próprio nível; só GESTOR mexe em GESTOR (ver routes/users.js).
const ROLE_LEVEL = { GESTOR: 5, DIRETOR: 4, GERENTE: 3, ATENDENTE: 2, RECEPCIONISTA: 1 };

const ROLE_PERMISSIONS = {
  GESTOR: ['*'],
  DIRETOR: [
    'users:read', 'users:write',
    'patients:read', 'patients:write', 'patients:delete',
    'appointments:read', 'appointments:write', 'appointments:delete',
    'catalog:read', 'catalog:write',
    'settings:read', 'settings:write',
    'integrations:read', 'integrations:write',
    'leads:read', 'leads:write', 'leads:delete',
    'audit:read', 'metrics:read'
  ],
  GERENTE: [
    'patients:read', 'patients:write', 'patients:delete',
    'appointments:read', 'appointments:write', 'appointments:delete',
    'catalog:read', 'settings:read', 'metrics:read', 'integrations:read',
    'leads:read', 'leads:write', 'leads:delete'
  ],
  ATENDENTE: [
    'patients:read', 'patients:write',
    'appointments:read', 'appointments:write',
    'catalog:read', 'metrics:read',
    'leads:read', 'leads:write'
  ],
  RECEPCIONISTA: [
    'patients:read', 'patients:write',
    'appointments:read', 'appointments:write',
    'catalog:read',
    'leads:read'
    // Sem metrics:read, settings:*, integrations:*, users:*, audit:*.
  ]
};

function can(role, permission) {
  const perms = ROLE_PERMISSIONS[role] || [];
  if (perms.includes('*') || perms.includes(permission)) return true;
  const [resource] = String(permission).split(':');
  return perms.includes(`${resource}:*`);
}

function publicUser(user) {
  return {
    id: user.id,
    name: user.name,
    email: user.email,
    role: String(user.role).toLowerCase(),
    active: user.active,
    clinicId: user.clinicId
  };
}

module.exports = { ROLES, ROLE_LEVEL, can, publicUser, ROLE_PERMISSIONS };
