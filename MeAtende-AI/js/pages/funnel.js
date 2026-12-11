/* MeAtende AI — pages/funnel.js
   Demo: kanban fictício com selo DEMO. Real: leads persistentes via
   GET/POST/PATCH/DELETE /leads, respeitando leads:write/leads:delete. */
import { t } from '../i18n.js';
import { loc } from '../content.js';
import { icon } from '../icons.js';
import { $, $$, esc, money, bus, avatar, relTime } from '../utils.js';
import { state, moveLead, addLead, deleteLead, funnelTotal, commit } from '../store.js';
import { toast, openModal, closeModal, confirmModal, badge, sectionHead, kpiCard, toggleSwitch } from '../ui.js';
import { navigate } from '../app.js';
import { isApiMode, can } from '../api.js';
import { createLeadApi, updateLeadApi, deleteLeadApi } from '../backend-sync.js';

const COLS = [
  { id: 'lead', color: '#34c98a', ic: 'users' },
  { id: 'qualified', color: '#0f766e', ic: 'message' },
  { id: 'scheduled', color: '#C9A227', ic: 'calendar' },
  { id: 'confirmed', color: '#0E9F6E', ic: 'checkCircle' },
  { id: 'done', color: '#10201a', ic: 'star' },
  { id: 'lost', color: '#9aa8a2', ic: 'xCircle' }
];
const demo = () => !isApiMode();
const canWrite = () => can('leads:write');
const canDelete = () => can('leads:delete');

let aiLog = [
  { name: 'Ana Beatriz', stage: 'scheduled', ts: Date.now() - 27 * 60000 },
  { name: 'Mariana Costa', stage: 'confirmed', ts: Date.now() - 89 * 60000 },
  { name: 'Pedro Santos', stage: 'done', ts: Date.now() - 4 * 3600e3 }
];

function colHTML(col) {
  const meta = COLS.find(c => c.id === col.id) || COLS[0];
  const total = col.items.reduce((s, i) => s + (Number(i.value) || 0), 0);
  return `<div class="kanban-col" data-col="${esc(col.id)}" style="--col-color:${meta.color}">
    <div class="kanban-head">
      <b><span>${icon(meta.ic, 13)} ${t('funnel.' + col.id)}</span><span class="kanban-count">${col.items.length}</span></b>
      <div class="kanban-total">${can('metrics:read') || demo() ? money(total, true) : '—'}</div>
    </div>
    <div class="kanban-cards" data-drop="${esc(col.id)}">
      ${col.items.length ? col.items.map(leadHTML).join('') : `<div class="kanban-empty">${canWrite() ? t('funnel.dragHint') : t('c.noData')}</div>`}
    </div>
  </div>`;
}

function leadHTML(item) {
  return `<div class="lead-card" draggable="${canWrite()}" data-lead="${esc(item.id)}">
    <div class="lead-card-top">
      ${avatar(item.name, 30)}
      <b>${esc(item.name)}</b>
      <button type="button" class="lead-menu-btn" data-menu="${esc(item.id)}" aria-label="${esc(t('c.actions'))} ${esc(item.name)}">${icon('more', 15)}</button>
    </div>
    <p>${esc(loc(item.desc || ''))}</p>
    ${item.phone ? `<p class="muted" style="font-size:11px">${esc(item.phone)}</p>` : ''}
    <div class="lead-card-foot">
      <span class="lead-value">${can('metrics:read') || demo() ? money(item.value || 0, true) : '—'}</span>
      ${demo() && item.chatId ? `<span class="lead-ai">${icon('sparkles', 9)} Sophia</span>` : ''}
    </div>
  </div>`;
}

function statsHTML() {
  const pipeline = funnelTotal(['lead', 'qualified', 'scheduled', 'confirmed']);
  const won = funnelTotal(['done']);
  const totalLeads = state.funnel.reduce((s, c) => s + c.items.length, 0);
  const wonCount = state.funnel.find(c => c.id === 'done')?.items.length || 0;
  const conv = totalLeads ? Math.round(wonCount / totalLeads * 100) : null;
  const showMoney = demo() || can('metrics:read');
  return `
    ${kpiCard({ label: t('funnel.pipeline'), countTo: showMoney ? pipeline : null, value: '—', money: true, ic: 'kanban' })}
    ${kpiCard({ label: t('funnel.won'), countTo: showMoney ? won : null, value: '—', money: true, ic: 'dollar', tone: 'dark', delta: demo() ? '+12%' : '' })}
    ${kpiCard({ label: t('funnel.convRate'), value: conv === null ? '—' : conv + '%', ic: 'target', tone: 'gold', sub: conv === null ? t('c.noData') : `${wonCount} / ${totalLeads}` })}
    ${kpiCard({ label: t('c.total'), value: String(totalLeads), ic: 'users', sub: demo() ? t('funnel.autoPilot') : '' })}`;
}

function logHTML() {
  if (!demo()) {
    return `<div class="card mt-4">
      <div class="card-head">
        <div><div class="card-title">${icon('kanban', 16)} ${t('funnel.title')}</div><div class="card-sub">${t('funnel.sub')}</div></div>
        ${badge(canWrite() ? t('c.active') : t('c.readOnly'), canWrite() ? 'green' : 'gold', 'shield')}
      </div>
      <p class="field-hint">${icon('info', 12)} ${canWrite() ? t('funnel.dragHint') : t('c.readOnly')}</p>
    </div>`;
  }
  return `<div class="card mt-4">
    <div class="card-head">
      <div><div class="card-title">${icon('sparkles', 16)} ${t('funnel.autoPilot')}</div><div class="card-sub">${t('funnel.sub')}</div></div>
      <div class="flex items-center gap-2"><span style="font-size:11.5px;font-weight:700" class="muted">${t('c.active')}</span>${toggleSwitch('funnel-auto', state.funnelAuto !== false, t('funnel.autoPilot'))}</div>
    </div>
    <div class="funnel-log" id="funnel-log">${logItemsHTML()}</div>
  </div>`;
}
function logItemsHTML() {
  return aiLog.slice(0, 8).map(l => {
    const rt = relTime(l.ts);
    return `<div class="activity-item"><span class="activity-ic" style="background:var(--gold-100);color:var(--gold-700);border-color:var(--gold-200)">${icon('sparkles', 14)}</span>
      <div class="flex-1"><p>${esc(t('funnel.aiMoved', { name: l.name, stage: t('funnel.' + l.stage) }))}</p><small>${t(rt.key, rt.params)}</small></div></div>`;
  }).join('');
}

function openLeadModal(stage = 'lead') {
  if (!canWrite()) { toast(t('c.readOnly'), 'warn'); return; }
  openModal({
    title: t('funnel.newLead'), size: 'sm',
    body: `
      <div class="field"><label for="ld-name">${t('c.name')} *</label><input class="input" id="ld-name" placeholder="${esc(t('funnel.namePh'))}" autocomplete="name"></div>
      <div class="field"><label for="ld-phone">${t('c.phone')}</label><input class="input" id="ld-phone" autocomplete="tel"></div>
      <div class="field-row">
        <div class="field"><label for="ld-value">${t('funnel.value')} (R$)</label><input class="input" type="number" id="ld-value" value="200" min="0" step="1"></div>
        <div class="field"><label for="ld-stage">${t('wa.stage')}</label><select class="select" id="ld-stage">${COLS.map(c => `<option value="${c.id}" ${c.id === stage ? 'selected' : ''}>${t('funnel.' + c.id)}</option>`).join('')}</select></div>
      </div>
      <div class="field"><label for="ld-desc">${t('funnel.interest')}</label><input class="input" id="ld-desc" placeholder="${esc(t('funnel.interestPh'))}"></div>`,
    footer: `<button type="button" class="btn btn-ghost" id="ld-cancel">${t('c.cancel')}</button><button type="button" class="btn btn-primary" id="ld-save">${icon('plus', 14)} ${t('c.add')}</button>`,
    onMount: root => {
      root.querySelector('#ld-cancel').onclick = closeModal;
      root.querySelector('#ld-save').onclick = async () => {
        const btn = root.querySelector('#ld-save');
        const name = root.querySelector('#ld-name').value.trim();
        if (!name || name.length < 2) { toast(t('c.required'), 'warn'); return; }
        const lead = {
          name,
          phone: root.querySelector('#ld-phone').value.trim(),
          value: Math.max(0, Math.round(Number(root.querySelector('#ld-value').value) || 0)),
          desc: root.querySelector('#ld-desc').value.trim(),
          stage: root.querySelector('#ld-stage').value
        };
        btn.disabled = true;
        try {
          if (isApiMode()) await createLeadApi(lead);
          else addLead(lead.stage, lead);
          closeModal(); toast(t('funnel.leadAdded'), 'success');
        } catch (e) {
          toast(e.message || t('api.syncError'), 'error');
          btn.disabled = false;
        }
      };
    }
  });
}

function openLeadMenu(id) {
  const item = state.funnel.flatMap(c => c.items).find(i => i.id === id);
  if (!item) return;
  const currentCol = state.funnel.find(c => c.items.some(i => i.id === id));
  openModal({
    title: item.name, subtitle: loc(item.desc || ''), size: 'sm',
    body: `<div class="field"><label for="lm-stage">${t('wa.stage')}</label>
      <select class="select" id="lm-stage" ${canWrite() ? '' : 'disabled'}>${COLS.map(c => `<option value="${c.id}" ${c.id === currentCol?.id ? 'selected' : ''}>${t('funnel.' + c.id)}</option>`).join('')}</select></div>
      ${item.phone ? `<p class="field-hint">${esc(item.phone)}</p>` : ''}
      ${demo() && item.chatId ? `<button type="button" class="btn btn-soft w-full" id="lm-chat">${icon('whatsapp', 15)} ${t('queue.open')}</button>` : ''}
      ${!canWrite() ? `<p class="field-hint">${icon('shield', 12)} ${t('c.readOnly')}</p>` : ''}`,
    footer: `${canDelete() ? `<button type="button" class="btn btn-danger btn-sm" id="lm-del">${icon('trash', 13)} ${t('c.delete')}</button>` : ''}
             ${canWrite() ? `<button type="button" class="btn btn-primary btn-sm" id="lm-move">${icon('arrowRight', 13)} ${t('c.apply')}</button>` : `<button type="button" class="btn btn-ghost btn-sm" id="lm-close">${t('c.close')}</button>`}`,
    onMount: root => {
      root.querySelector('#lm-chat')?.addEventListener('click', () => { closeModal(); navigate('whatsapp', { chatId: item.chatId }); });
      root.querySelector('#lm-close')?.addEventListener('click', closeModal);
      root.querySelector('#lm-del')?.addEventListener('click', async e => {
        e.currentTarget.disabled = true;
        try {
          if (isApiMode()) await deleteLeadApi(id); else deleteLead(id);
          closeModal(); toast(t('funnel.leadDeleted'), 'success');
        } catch (err) { toast(err.message || t('api.syncError'), 'error'); e.currentTarget.disabled = false; }
      });
      root.querySelector('#lm-move')?.addEventListener('click', async e => {
        const to = root.querySelector('#lm-stage').value;
        e.currentTarget.disabled = true;
        try {
          if (isApiMode()) await updateLeadApi(id, { stage: to }); else moveLead(id, to);
          closeModal(); toast(t('funnel.moved', { name: item.name, stage: t('funnel.' + to) }), 'success');
        } catch (err) { toast(err.message || t('api.syncError'), 'error'); e.currentTarget.disabled = false; }
      });
    }
  });
}

export default {
  render() {
    return `
      ${sectionHead(t('funnel.title'), t('funnel.sub'), `
        ${demo() ? badge(t('app.demo'), 'gold', 'flask') : badge(canWrite() ? t('c.active') : t('c.readOnly'), canWrite() ? 'green' : 'gold', 'shield')}
        ${canWrite() ? `<span class="chip">${icon('grip', 13)} ${t('funnel.dragHint')}</span>
        <button type="button" class="btn btn-primary" id="add-lead">${icon('plus', 16)} ${t('funnel.newLead')}</button>` : ''}`)}
      <div class="queue-stats" id="funnel-stats">${statsHTML()}</div>
      <div class="kanban" id="kanban">${state.funnel.map(colHTML).join('')}</div>
      ${logHTML()}`;
  },
  mount(root) {
    const rerender = () => {
      const kanban = $('#kanban'); if (kanban) kanban.innerHTML = state.funnel.map(colHTML).join('');
      const stats = $('#funnel-stats'); if (stats) stats.innerHTML = statsHTML();
      const log = $('#funnel-log'); if (log) log.innerHTML = logItemsHTML();
      wireDnD(); wireMenus();
    };
    const wireMenus = () => {
      $$('[data-menu]', root).forEach(b => b.onclick = e => { e.stopPropagation(); openLeadMenu(b.dataset.menu); });
    };
    const wireDnD = () => {
      if (!canWrite()) return;
      let dragId = null;
      $$('.lead-card', root).forEach(card => {
        card.addEventListener('dragstart', e => {
          dragId = card.dataset.lead;
          card.classList.add('dragging');
          e.dataTransfer.effectAllowed = 'move';
          e.dataTransfer.setData('text/plain', dragId);
        });
        card.addEventListener('dragend', () => card.classList.remove('dragging'));
      });
      $$('[data-drop]', root).forEach(zone => {
        zone.addEventListener('dragover', e => { e.preventDefault(); zone.closest('.kanban-col').classList.add('drag-over'); });
        zone.addEventListener('dragleave', () => zone.closest('.kanban-col').classList.remove('drag-over'));
        zone.addEventListener('drop', async e => {
          e.preventDefault();
          zone.closest('.kanban-col').classList.remove('drag-over');
          const id = e.dataTransfer.getData('text/plain') || dragId;
          const to = zone.dataset.drop;
          const from = state.funnel.find(c => c.items.some(i => i.id === id));
          if (!from || from.id === to) return;
          const item = from.items.find(i => i.id === id);
          try {
            if (isApiMode()) await updateLeadApi(id, { stage: to });
            else moveLead(id, to);
            toast(t('funnel.moved', { name: item?.name || '', stage: t('funnel.' + to) }), 'success');
          } catch (err) {
            toast(err.message || t('api.syncError'), 'error');
            rerender();
          }
        });
      });
    };
    wireDnD(); wireMenus();
    $('#add-lead')?.addEventListener('click', () => openLeadModal());
    $('#funnel-auto')?.addEventListener('change', e => {
      state.funnelAuto = e.target.checked;
      commit('funnel');
      toast(e.target.checked ? t('c.enabled') : t('c.disabled'), 'info');
    });
    const off = bus.on('funnel', data => {
      if (demo() && data?.byAI && data.lead) {
        aiLog.unshift({ name: data.lead.name, stage: data.toStage, ts: Date.now() });
        toast(t('funnel.aiMoved', { name: data.lead.name, stage: t('funnel.' + data.toStage) }), 'info', 2600);
      }
      rerender();
    });
    return () => off();
  }
};
