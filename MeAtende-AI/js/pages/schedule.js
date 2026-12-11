/* =====================================================================
   MeAtende AI — pages/schedule.js
   Agenda semanal/diária derivada dos horários configurados (workingHours),
   com fallback; eventos fora da grade aparecem em lista, nunca somem.
   ===================================================================== */
import { t } from '../i18n.js';
import { loc } from '../content.js';
import { icon } from '../icons.js';
import { $, $$, esc, money, dateKey, parseKey, addDays, minutesOf, hhmm, fmtDate, fmtDateNum, uid } from '../utils.js';
import { state, HOURS, DOCTORS, addAppointment, updateAppointment, deleteAppointment, commit } from '../store.js';
import { toast, openModal, closeModal, confirmModal, badge, statusBadge, sectionHead, emptyState } from '../ui.js';
import { donut } from '../charts.js';
import { isApiMode, can } from '../api.js';
import { createAppointmentApi, updateAppointmentApi, deleteAppointmentApi, createApptTypeApi, deleteApptTypeApi } from '../backend-sync.js';

const FALLBACK_START = 7 * 60, FALLBACK_END = 16 * 60 + 30, SLOT_H = 44, SLOT_MIN = 30;
/* Grade derivada dos dias exibidos: abre no menor open, fecha no maior
   close (arredondado ao slot). Sem horário configurado, usa o fallback. */
function gridRange(days) {
  const opens = [], closes = [];
  days.forEach(d => {
    const h = HOURS[d.getDay()];
    if (h?.open && h?.close) { opens.push(minutesOf(h.open)); closes.push(minutesOf(h.close)); }
  });
  if (!opens.length) return { start: FALLBACK_START, end: FALLBACK_END, rows: (FALLBACK_END - FALLBACK_START) / SLOT_MIN };
  const start = Math.max(0, Math.floor(Math.min(...opens) / SLOT_MIN) * SLOT_MIN);
  let end = Math.min(24 * 60, Math.ceil(Math.max(...closes) / SLOT_MIN) * SLOT_MIN);
  if (end <= start) end = Math.min(24 * 60, start + SLOT_MIN);
  return { start, end, rows: (end - start) / SLOT_MIN };
}
const safeColor = c => (/^#[0-9a-fA-F]{6}$/.test(String(c || '')) ? c : '#0E9F6E');
let weekOffset = 0;
let view = (typeof window !== 'undefined' && window.innerWidth < 720) ? 'day' : 'week';
let dayDate = dateKey(new Date());

function mondayOf(d) { const x = new Date(d); const dow = (x.getDay() + 6) % 7; x.setDate(x.getDate() - dow); return x; }
function hoursFor(dow) { return HOURS[dow]; }
function hoursLabel(dow) { const h = hoursFor(dow); return h ? `${h.open}–${h.close}` : t('hours.closed'); }

function eventsFor(dateStr) {
  return state.appointments.filter(a => a.date === dateStr && a.status !== 'cancelled');
}

function eventInGrid(a, range) {
  const start = minutesOf(a.time || '00:00');
  return start >= range.start && start < range.end;
}
function eventHTML(a, range) {
  if (!eventInGrid(a, range)) return '';
  const type = state.apptTypes.find(x => x.id === a.type);
  const top = (minutesOf(a.time) - range.start) / SLOT_MIN * SLOT_H;
  const maxHeight = (range.end - minutesOf(a.time)) / SLOT_MIN * SLOT_H - 4;
  const height = Math.max(24, Math.min((a.duration || 45) / SLOT_MIN * SLOT_H - 4, maxHeight));
  return `<button type="button" class="week-event ${esc(a.status)}" data-event="${esc(a.id)}" style="top:${top}px;height:${height}px;background:${safeColor(type?.color)}" aria-label="${esc(a.time)} ${esc(a.patient)}">
    <b>${esc(a.time)} · ${esc(a.patient)}</b><small>${esc(loc(type?.name || ''))}</small>
  </button>`;
}
function overflowHTML(days, range) {
  const outside = days.flatMap(d => {
    const key = dateKey(d);
    const h = hoursFor(d.getDay());
    return eventsFor(key).filter(a => !h || !eventInGrid(a, range)).map(a => ({ a, key }));
  }).sort((x, y) => (x.key + x.a.time).localeCompare(y.key + y.a.time));
  if (!outside.length) return '';
  return `<div class="card mt-3 overflow-events">
    <div class="card-head"><div class="card-title">${icon('alert', 16)} ${t('sched.outsideGrade')}</div>${badge(String(outside.length), 'gold')}</div>
    ${outside.map(({ a, key }) => {
      const type = state.apptTypes.find(x => x.id === a.type);
      return `<button type="button" class="list-row overflow-event" data-event="${esc(a.id)}" style="width:100%;text-align:left">
        <span class="appt-time">${esc(a.time)}</span>
        <span class="appt-type-dot" style="background:${safeColor(type?.color)}"></span>
        <span class="flex-1"><b>${esc(a.patient)}</b><br><small class="muted">${esc(fmtDate(parseKey(key), { weekday: 'short', day: '2-digit', month: '2-digit' }))} · ${esc(loc(type?.name || ''))} · ${esc(t('sched.status.' + a.status))}</small></span>
        ${icon('chevronRight', 15)}
      </button>`;
    }).join('')}
  </div>`;
}

function dayColumnHTML(d, range) {
  const key = dateKey(d);
  const dow = d.getDay();
  const h = hoursFor(dow);
  let slots = '';
  for (let r = 0; r < range.rows; r++) {
    const mins = range.start + r * SLOT_MIN;
    const closed = !h || mins < minutesOf(h.open) || mins >= minutesOf(h.close);
    slots += closed
      ? `<div class="week-slot closed" aria-hidden="true"></div>`
      : `<button type="button" class="week-slot" data-slot-date="${key}" data-slot-time="${hhmm(mins)}" title="${esc(t('sched.clickSlot'))}" aria-label="${esc(t('sched.clickSlot'))} ${hhmm(mins)}"></button>`;
  }
  const now = new Date();
  let nowLine = '';
  if (key === dateKey(now)) {
    const mins = now.getHours() * 60 + now.getMinutes();
    if (mins >= range.start && mins <= range.end) nowLine = `<div class="now-line" style="top:${(mins - range.start) / SLOT_MIN * SLOT_H}px"></div>`;
  }
  return `<div class="week-col" data-col="${key}">
    ${slots}
    ${h ? eventsFor(key).map(a => eventHTML(a, range)).join('') : ''}
    ${nowLine}
    ${!h ? `<div class="closed-banner"><span>${t('hours.closed')}</span></div>` : ''}
  </div>`;
}
function timesHTML(range) {
  return `<div class="week-times">${Array.from({ length: range.rows }, (_, r) => `<div class="week-time">${(range.start + r * SLOT_MIN) % 60 === 0 ? hhmm(range.start + r * SLOT_MIN) : ''}</div>`).join('')}</div>`;
}

function weekHTML() {
  const monday = addDays(mondayOf(new Date()), weekOffset * 7);
  const days = Array.from({ length: 7 }, (_, i) => addDays(monday, i));
  const range = gridRange(days);
  const todayKey = dateKey(new Date());
  return `<div class="week-scroll"><div class="week-grid">
    <div class="week-corner"></div>
    ${days.map(d => `<button type="button" class="week-day-head week-day-btn ${dateKey(d) === todayKey ? 'today' : ''}" data-day="${dateKey(d)}" title="${t('sched.listView')}">
      <small>${t('day.short.' + d.getDay())}</small><b>${d.getDate()}</b>
      <span class="day-hours">${hoursLabel(d.getDay())}</span>
    </button>`).join('')}
    ${timesHTML(range)}
    ${days.map(d => dayColumnHTML(d, range)).join('')}
  </div></div>${overflowHTML(days, range)}`;
}

function dayHTML() {
  const d = parseKey(dayDate);
  const range = gridRange([d]);
  const todayKey = dateKey(new Date());
  return `<div class="week-scroll"><div class="week-grid" style="grid-template-columns:54px 1fr;min-width:0">
    <div class="week-corner"></div>
    <div class="week-day-head ${dayDate === todayKey ? 'today' : ''}">
      <small>${t('day.' + d.getDay())}</small><b>${d.getDate()}</b>
      <span class="day-hours">${hoursLabel(d.getDay())}</span>
    </div>
    ${timesHTML(range)}
    ${dayColumnHTML(d, range)}
  </div></div>${overflowHTML([d], range)}`;
}

function rangeLabel() {
  if (view === 'day') return fmtDate(parseKey(dayDate), { weekday: 'long', day: '2-digit', month: 'long' });
  const monday = addDays(mondayOf(new Date()), weekOffset * 7);
  const sunday = addDays(monday, 6);
  return `${fmtDate(monday)} – ${fmtDate(sunday, { day: '2-digit', month: 'long' })}`;
}

/* ---------------- Faixa de datas rolável (cinematográfica) ---------------- */
function dateStripHTML() {
  const todayKey = dateKey(new Date());
  const base = view === 'week' ? addDays(mondayOf(new Date()), weekOffset * 7) : parseKey(dayDate);
  const days = Array.from({ length: 15 }, (_, i) => addDays(base, i - 7));
  const active = view === 'week' ? dateKey(addDays(mondayOf(new Date()), weekOffset * 7)) : dayDate;
  return `<div class="date-strip" id="date-strip">
    <button type="button" class="ds-arrow" id="ds-prev" aria-label="${esc(t('c.previous'))}">${icon('chevronLeft', 15)}</button>
    <div class="ds-track" id="ds-track">
      ${days.map(d => {
        const key = dateKey(d);
        const dow = d.getDay();
        const isToday = key === todayKey;
        const isActive = key === active;
        const closed = !hoursFor(dow);
        return `<button type="button" class="ds-chip ${isToday ? 'today' : ''} ${isActive ? 'active' : ''} ${closed ? 'closed' : ''}" data-day="${key}" title="${fmtDate(d, { weekday: 'long', day: 'numeric', month: 'long' })}">
          <small>${t('day.short.' + dow)}</small><b>${d.getDate()}</b>
        </button>`;
      }).join('')}
    </div>
    <button type="button" class="ds-arrow" id="ds-next" aria-label="${esc(t('c.next'))}">${icon('chevronRight', 15)}</button>
  </div>`;
}

/* Centraliza o chip do dia ativo dentro da faixa rolável de datas */
function centerActiveChip(behavior = 'smooth') {
  const track = $('#ds-track');
  const chip = track?.querySelector('.ds-chip.active');
  if (!track || !chip) return;
  const target = chip.offsetLeft - (track.clientWidth - chip.offsetWidth) / 2;
  track.scrollTo({ left: Math.max(0, target), behavior });
}

function sidePanelHTML() {
  const todayDate = new Date();
  const today = eventsFor(dateKey(todayDate));
  const hToday = hoursFor(todayDate.getDay());
  const workingMinutes = hToday ? Math.max(0, minutesOf(hToday.close) - minutesOf(hToday.open)) : 0;
  const bookedMinutes = hToday ? today.reduce((sum, a) => {
    const start = Math.max(minutesOf(a.time), minutesOf(hToday.open));
    const end = Math.min(minutesOf(a.time) + (a.duration || 45), minutesOf(hToday.close));
    return sum + Math.max(0, end - start);
  }, 0) : 0;
  const occ = workingMinutes ? Math.min(100, Math.round(bookedMinutes / workingMinutes * 100)) : null;
  const weekMonday = mondayOf(new Date());
  const weekKeys = Array.from({ length: 7 }, (_, i) => dateKey(addDays(weekMonday, i)));
  const weekAppts = state.appointments.filter(a => weekKeys.includes(a.date) && a.status !== 'cancelled');
  const weekRevenue = weekAppts.reduce((s, a) => s + (state.apptTypes.find(x => x.id === a.type)?.price || 0), 0);
  return `
    <div class="card">
      <div class="card-head"><div class="card-title">${icon('activity', 16)} ${t('sched.occupancy')}</div></div>
      <div style="display:flex;align-items:center;gap:16px">
        ${donut({ value: occ, label: occ === null ? '—' : occ + '%', sub: occ === null ? t('hours.closed') : t('c.today'), size: 104, stroke: 11 })}
        <div style="display:grid;gap:8px;font-size:12px">
          <div><b style="font-size:17px">${today.length}</b><br><span class="muted">${t('sched.todayCount')}</span></div>
          <div><b style="font-size:17px">${weekAppts.length}</b><br><span class="muted">${t('sched.perWeek')}</span></div>
          ${can('metrics:read') ? `<div><b style="font-size:15px" class="text-green">${money(weekRevenue, true)}</b><br><span class="muted">${t('sched.revenueWeek')}</span></div>` : ''}
        </div>
      </div>
    </div>
    <div class="card">
      <div class="card-head">
        <div class="card-title">${icon('layers', 16)} ${t('sched.types')}</div>
        ${can('catalog:write') ? `<button type="button" class="btn btn-soft btn-xs" id="add-type">${icon('plus', 12)} ${t('sched.addType')}</button>` : ''}
      </div>
      ${state.apptTypes.length ? state.apptTypes.map(ty => `
        <div class="type-row">
          <span class="type-color" style="background:${safeColor(ty.color)}"></span>
          <div class="type-info"><b>${esc(loc(ty.name))}</b><small>${t('sched.minutes', { n: ty.duration })}</small></div>
          <span class="type-price">${money(ty.price, true)}</span>
          ${can('catalog:write') ? `<button type="button" class="icon-btn danger" style="width:28px;height:28px" data-del-type="${esc(ty.id)}" aria-label="${esc(t('c.delete'))} ${esc(loc(ty.name))}">${icon('trash', 13)}</button>` : ''}
        </div>`).join('') : `<p class="field-hint">${t('sched.noTypes')}</p>`}
    </div>
    <div class="card">
      <div class="card-head"><div class="card-title">${icon('clock', 16)} ${t('hours.title')}</div></div>
      ${[1, 2, 3, 4, 5, 6, 0].map(dow => `
        <div class="hours-edit-row" style="grid-template-columns:1fr auto">
          <span>${t('day.' + dow)}</span>
          <b class="${hoursFor(dow) ? 'text-green' : 'text-red'}">${hoursLabel(dow)}</b>
        </div>`).join('')}
      <p class="field-hint mt-2">${icon('sparkles', 11)} ${isApiMode() ? t('hours.aiSandbox') : t('hours.aiDemo')}</p>
    </div>`;
}

/* ---------------- Modais ---------------- */
function timeOptions(dateStr, selected) {
  const dow = parseKey(dateStr).getDay();
  const h = hoursFor(dow);
  if (!h) return `<option value="">${t('hours.closed')}</option>`;
  const opts = [];
  for (let m = minutesOf(h.open); m + 30 <= minutesOf(h.close); m += 30) {
    const v = hhmm(m);
    opts.push(`<option value="${v}" ${v === selected ? 'selected' : ''}>${v}</option>`);
  }
  return opts.join('');
}

function openApptModal(prefill = {}) {
  const date = prefill.date || dateKey(new Date());
  const activeDoctors = DOCTORS.filter(d => d.active !== false);
  const patients = Array.isArray(state.patients) ? state.patients : [];
  const hoursHint = [1, 6, 0].map(dow => `${t('day.short.' + dow)}: ${hoursLabel(dow)}`).join(' · ');
  openModal({
    title: t('sched.new'), subtitle: t('sched.sub'), size: 'md',
    body: `
      ${isApiMode() && patients.length ? `<div class="field"><label for="ap-existing">${t('sched.existingPatient')}</label>
        <select class="select" id="ap-existing">
          <option value="">${t('sched.newPatient')}</option>
          ${patients.map(p => `<option value="${esc(p.id)}">${esc(p.name)}</option>`).join('')}
        </select></div>` : ''}
      <div class="field"><label for="ap-patient">${t('sched.patientName')} *</label><input class="input" id="ap-patient" placeholder="${esc(t('c.name'))}" value="${esc(prefill.patient || '')}" autocomplete="name"></div>
      <div class="field-row">
        <div class="field"><label for="ap-type">${t('sched.apptType')}</label>
          <select class="select" id="ap-type">
            ${state.apptTypes.length ? state.apptTypes.map(ty => `<option value="${esc(ty.id)}">${esc(loc(ty.name))} · ${money(ty.price, true)}</option>`).join('') : `<option value="">${t('sched.noTypes')}</option>`}
          </select></div>
        <div class="field"><label for="ap-doctor">${t('sched.professional')}</label>
          <select class="select" id="ap-doctor">
            ${activeDoctors.length ? activeDoctors.map(d => `<option value="${esc(d.id)}">${esc(d.name)}</option>`).join('') : `<option value="">${t('sched.noDoctors')}</option>`}
          </select></div>
      </div>
      <div class="field-row">
        <div class="field"><label for="ap-date">${t('c.date')}</label><input class="input" type="date" id="ap-date" value="${esc(date)}"></div>
        <div class="field"><label for="ap-time">${t('c.time')}</label><select class="select" id="ap-time">${timeOptions(date, prefill.time)}</select></div>
      </div>
      <div class="field"><label for="ap-status">${t('c.status')}</label>
        <select class="select" id="ap-status">
          <option value="confirmed">${t('sched.status.confirmed')}</option>
          <option value="pending">${t('sched.status.pending')}</option>
        </select></div>
      <p class="field-hint">${icon('info', 12)} ${esc(hoursHint)}</p>`,
    footer: `<button type="button" class="btn btn-ghost" id="ap-cancel">${t('c.cancel')}</button>
             <button type="button" class="btn btn-primary" id="ap-save">${icon('check', 15)} ${t('c.confirm')}</button>`,
    onMount: root => {
      const existingSel = root.querySelector('#ap-existing');
      const patientInput = root.querySelector('#ap-patient');
      existingSel?.addEventListener('change', () => {
        const p = patients.find(x => x.id === existingSel.value);
        if (p) { patientInput.value = p.name; patientInput.disabled = true; }
        else patientInput.disabled = false;
      });
      root.querySelector('#ap-date').addEventListener('change', e => {
        root.querySelector('#ap-time').innerHTML = timeOptions(e.target.value);
      });
      root.querySelector('#ap-cancel').onclick = closeModal;
      root.querySelector('#ap-save').onclick = async () => {
        const btn = root.querySelector('#ap-save');
        const patientId = existingSel?.value || null;
        const patient = patientInput.value.trim();
        const type = root.querySelector('#ap-type').value || '';
        const doctor = root.querySelector('#ap-doctor').value || '';
        const d = root.querySelector('#ap-date').value;
        const time = root.querySelector('#ap-time').value;
        const status = root.querySelector('#ap-status').value;
        if (!patient || patient.length < 2 || !d || !time) { toast(t('c.required'), 'warn'); return; }
        const h = hoursFor(parseKey(d).getDay());
        if (!h) { toast(t('sched.closedDay'), 'error'); return; }
        const ty = state.apptTypes.find(x => x.id === type);
        const mins = minutesOf(time);
        if (mins < minutesOf(h.open) || mins + (ty?.duration || 45) > minutesOf(h.close)) {
          toast(t('sched.outside', { range: `${h.open}–${h.close}` }), 'error'); return;
        }
        const conflict = state.appointments.find(a => a.date === d && a.doctor === doctor && doctor && a.status !== 'cancelled' &&
          mins < minutesOf(a.time) + (a.duration || 45) && minutesOf(a.time) < mins + (ty?.duration || 45));
        if (conflict) { toast(t('sched.conflict'), 'error'); return; }
        btn.disabled = true;
        try {
          const appt = { date: d, time, patient, patientId, doctor, type, status, duration: ty?.duration || 45, source: 'manual' };
          if (isApiMode()) await createAppointmentApi(appt);
          else addAppointment(appt);
          closeModal();
          toast(t('sched.created'), 'success');
          refreshPage();
        } catch (e) {
          // Erro real do servidor (ex.: 403 retroativo, conflito, paciente):
          // modal continua aberto e nenhum sucesso é anunciado.
          toast(e.message || t('api.syncError'), 'error');
          btn.disabled = false;
        }
      };
    }
  });
}

function openEventModal(id) {
  const a = state.appointments.find(x => x.id === id);
  if (!a) return;
  const ty = state.apptTypes.find(x => x.id === a.type);
  const doc = DOCTORS.find(d => d.id === a.doctor);
  openModal({
    title: a.patient, subtitle: `${fmtDate(parseKey(a.date), { weekday: 'long' })} · ${fmtDateNum(parseKey(a.date))} · ${a.time}`, size: 'sm',
    body: `
      <div style="display:grid;gap:10px;font-size:13px">
        <div class="list-row" style="margin:0">${icon('layers', 16)}<div class="flex-1"><b>${esc(loc(ty?.name || '') || t('c.other'))}</b><br><small class="muted">${t('sched.minutes', { n: a.duration || 45 })}${can('metrics:read') ? ` · ${money(ty?.price || 0)}` : ''}</small></div>${statusBadge(a.status)}</div>
        <div class="list-row" style="margin:0">${icon('user', 16)}<div class="flex-1"><b>${esc(doc?.name || '—')}</b><br><small class="muted">${esc(loc(doc?.spec || ''))}</small></div></div>
        <div class="list-row" style="margin:0">${icon(a.source === 'sophia' ? 'sparkles' : 'edit', 16)}<div class="flex-1"><b>${a.source === 'sophia' ? 'Sophia AI' : t('wa.filter.human')}</b><br><small class="muted">${isApiMode() ? t('app.sandbox') : t('app.demo')}</small></div></div>
      </div>`,
    footer: `
      ${can('appointments:delete') ? `<button type="button" class="btn btn-danger btn-sm" id="ev-del">${icon('trash', 13)} ${t('c.delete')}</button>` : ''}
      ${a.status !== 'cancelled' && can('appointments:write') ? `<button type="button" class="btn btn-outline btn-sm" id="ev-cancel">${icon('xCircle', 13)} ${t('sched.status.cancelled')}</button>` : ''}
      ${a.status === 'pending' && can('appointments:write') ? `<button type="button" class="btn btn-primary btn-sm" id="ev-confirm">${icon('check', 13)} ${t('c.confirm')}</button>` : ''}`,
    onMount: root => {
      const run = async (btn, action, successMsg) => {
        if (btn) btn.disabled = true;
        try {
          await action();
          closeModal(); toast(successMsg, 'success'); refreshPage();
        } catch (e) {
          toast(e.message || t('api.syncError'), 'error');
          if (btn) btn.disabled = false;
        }
      };
      root.querySelector('#ev-del')?.addEventListener('click', e => run(e.currentTarget, async () => {
        if (isApiMode()) await deleteAppointmentApi(id); else deleteAppointment(id);
      }, t('sched.cancelled')));
      root.querySelector('#ev-cancel')?.addEventListener('click', e => run(e.currentTarget, async () => {
        if (isApiMode()) await updateAppointmentApi(id, { status: 'cancelled' }); else updateAppointment(id, { status: 'cancelled' });
      }, t('sched.cancelled')));
      root.querySelector('#ev-confirm')?.addEventListener('click', e => run(e.currentTarget, async () => {
        if (isApiMode()) await updateAppointmentApi(id, { status: 'confirmed' }); else updateAppointment(id, { status: 'confirmed' });
      }, t('c.saved')));
    }
  });
}

function openTypeModal() {
  if (!can('catalog:write')) { toast(t('c.readOnly'), 'warn'); return; }
  const colors = ['#0E9F6E', '#C9A227', '#0f766e', '#111827', '#4d7c0f', '#a16207', '#065f46', '#2563eb'];
  openModal({
    title: t('sched.addType'), size: 'sm',
    body: `
      <div class="field"><label for="ty-name">${t('c.name')} *</label><input class="input" id="ty-name" placeholder="${esc(t('sched.typeNamePh'))}"></div>
      <div class="field-row">
        <div class="field"><label for="ty-dur">${t('c.duration')} (${t('c.min')})</label><input class="input" type="number" id="ty-dur" value="45" min="5" max="480" step="5"></div>
        <div class="field"><label for="ty-price">${t('c.price')} (R$)</label><input class="input" type="number" id="ty-price" value="200" min="0" step="1"></div>
      </div>
      <div class="field"><span class="field-label" id="ty-color-label">${t('c.color')}</span>
        <div style="display:flex;gap:8px;flex-wrap:wrap" id="ty-colors" role="group" aria-labelledby="ty-color-label">
          ${colors.map((c, i) => `<button type="button" class="type-color-btn" data-color="${c}" aria-label="${esc(t('c.color'))} ${c}" aria-pressed="${i === 0}" style="width:30px;height:30px;border-radius:9px;background:${c};border:3px solid ${i === 0 ? '#10201a' : 'transparent'};cursor:pointer"></button>`).join('')}
        </div></div>`,
    footer: `<button type="button" class="btn btn-ghost" id="ty-cancel">${t('c.cancel')}</button><button type="button" class="btn btn-primary" id="ty-save">${t('c.save')}</button>`,
    onMount: root => {
      let color = colors[0];
      root.querySelectorAll('[data-color]').forEach(b => b.onclick = () => {
        color = b.dataset.color;
        root.querySelectorAll('[data-color]').forEach(x => {
          x.style.borderColor = x === b ? '#10201a' : 'transparent';
          x.setAttribute('aria-pressed', String(x === b));
        });
      });
      root.querySelector('#ty-cancel').onclick = closeModal;
      root.querySelector('#ty-save').onclick = async () => {
        const btn = root.querySelector('#ty-save');
        const name = root.querySelector('#ty-name').value.trim();
        const duration = Math.round(Number(root.querySelector('#ty-dur').value));
        const price = Math.round(Number(root.querySelector('#ty-price').value));
        if (!name || name.length < 2 || !(duration >= 5 && duration <= 480) || !(price >= 0)) { toast(t('c.required'), 'warn'); return; }
        btn.disabled = true;
        try {
          if (isApiMode()) await createApptTypeApi({ name, duration, price, color });
          else { state.apptTypes.push({ id: 't' + uid(), name, duration, price, color }); commit('appointments'); }
          closeModal(); toast(t('sched.typeSaved'), 'success'); refreshPage();
        } catch (e) {
          toast(e.message || t('api.syncError'), 'error');
          btn.disabled = false;
        }
      };
    }
  });
}

let refreshFn = null;
function refreshPage() { refreshFn?.(); }

export default {
  render() {
    return `
      ${sectionHead(t('sched.title'), t('sched.sub'), `<button type="button" class="btn btn-primary" id="new-appt">${icon('plus', 16)} ${t('sched.new')}</button>`)}
      <div class="sched-layout">
        <div>
          <div class="sched-toolbar">
            <div class="sched-nav">
              <button type="button" class="icon-btn" id="sch-prev" aria-label="${esc(t('c.previous'))}">${icon('chevronLeft', 17)}</button>
              <button type="button" class="btn btn-outline btn-sm" id="sch-today">${t('c.today')}</button>
              <button type="button" class="icon-btn" id="sch-next" aria-label="${esc(t('c.next'))}">${icon('chevronRight', 17)}</button>
              <span class="sched-range" id="sch-range">${rangeLabel()}</span>
              ${dateStripHTML()}
              <input type="date" class="input sch-jump" id="sch-jump" value="${view === 'day' ? dayDate : dateKey(new Date())}" title="${esc(t('c.date'))}" aria-label="${esc(t('c.date'))}">
            </div>
            <div class="tabs" style="flex-shrink:0">
              <button type="button" class="tab ${view === 'week' ? 'active' : ''}" data-view="week" aria-pressed="${view === 'week'}">${icon('calendarDays', 14)} ${t('sched.weekView')}</button>
              <button type="button" class="tab ${view === 'day' ? 'active' : ''}" data-view="day" aria-pressed="${view === 'day'}">${icon('calendar', 14)} ${t('sched.listView')}</button>
            </div>
          </div>
          <div id="sch-grid">${view === 'week' ? weekHTML() : dayHTML()}</div>
          <p class="field-hint mt-2">${icon('info', 12)} ${t('sched.clickSlot')} · <span style="color:#dc2626">—</span> ${t('c.today')}</p>
        </div>
        <div class="dash-col" id="sch-side">${sidePanelHTML()}</div>
      </div>`;
  },
  mount(root) {
    const rerenderGrid = () => {
      $('#sch-grid').innerHTML = view === 'week' ? weekHTML() : dayHTML();
      $('#sch-range').textContent = rangeLabel();
      $('#sch-side').innerHTML = sidePanelHTML();
      const ds = $('#date-strip');
      if (ds) {
        const track = ds.querySelector('#ds-track');
        const prev = track?.scrollLeft || 0;
        ds.outerHTML = dateStripHTML();
        const newTrack = $('#ds-track');
        if (newTrack) newTrack.scrollLeft = prev;
        /* Centraliza o chip do dia ativo na faixa rolável */
        centerActiveChip();
        /* Religa setas após substituir a faixa */
        $('#ds-prev')?.addEventListener('click', () => {
          if (view === 'week') { weekOffset--; } else { dayDate = dateKey(addDays(parseKey(dayDate), -7)); view = 'day'; }
          rerenderGrid();
        });
        $('#ds-next')?.addEventListener('click', () => {
          if (view === 'week') { weekOffset++; } else { dayDate = dateKey(addDays(parseKey(dayDate), 7)); view = 'day'; }
          rerenderGrid();
        });
      }
      wireGrid(); wireSide();
    };
    refreshFn = rerenderGrid;
    const wireGrid = () => {
      $$('.week-slot:not(.closed)', root).forEach(s => s.onclick = () => openApptModal({ date: s.dataset.slotDate, time: s.dataset.slotTime }));
      $$('.week-event, .overflow-event', root).forEach(ev => ev.onclick = e => { e.stopPropagation(); openEventModal(ev.dataset.event); });
      $$('[data-day]', root).forEach(h => h.onclick = () => {
        dayDate = h.dataset.day; view = 'day';
        $$('[data-view]', root).forEach(x => x.classList.toggle('active', x.dataset.view === 'day'));
        rerenderGrid();
      });
    };
    const wireSide = () => {
      $('#add-type')?.addEventListener('click', openTypeModal);
      $$('[data-del-type]', root).forEach(b => b.onclick = () => {
        if (!can('catalog:write')) { toast(t('c.readOnly'), 'warn'); return; }
        confirmModal({
          title: t('c.delete'), message: t('sched.typeConfirmDelete'), danger: true, confirmLabel: t('c.delete'),
          onConfirm: async () => {
            try {
              if (isApiMode()) await deleteApptTypeApi(b.dataset.delType);
              else { state.apptTypes = state.apptTypes.filter(x => x.id !== b.dataset.delType); commit('appointments'); }
              toast(t('sched.typeDeleted'), 'success'); rerenderGrid();
            } catch (e) { toast(e.message || t('api.syncError'), 'error'); }
          }
        });
      });
    };
    wireGrid(); wireSide();
    $('#new-appt')?.addEventListener('click', () => openApptModal());
    $('#sch-prev')?.addEventListener('click', () => { if (view === 'week') weekOffset--; else dayDate = dateKey(addDays(parseKey(dayDate), -1)); rerenderGrid(); });
    $('#sch-next')?.addEventListener('click', () => { if (view === 'week') weekOffset++; else dayDate = dateKey(addDays(parseKey(dayDate), 1)); rerenderGrid(); });
    $('#sch-today')?.addEventListener('click', () => { weekOffset = 0; dayDate = dateKey(new Date()); rerenderGrid(); });
    /* Faixa de datas rolável: setas avançam/voltam uma semana */
    $('#ds-prev')?.addEventListener('click', () => {
      if (view === 'week') { weekOffset--; } else { dayDate = dateKey(addDays(parseKey(dayDate), -7)); view = 'day'; }
      rerenderGrid();
    });
    $('#ds-next')?.addEventListener('click', () => {
      if (view === 'week') { weekOffset++; } else { dayDate = dateKey(addDays(parseKey(dayDate), 7)); view = 'day'; }
      rerenderGrid();
    });
    /* Clique em uma data da faixa → pula para aquele dia */
    $$('[data-day]', root).forEach(h => h.onclick = () => {
      dayDate = h.dataset.day; view = 'day';
      $$('[data-view]', root).forEach(x => x.classList.toggle('active', x.dataset.view === 'day'));
      rerenderGrid();
    });
    $$('[data-view]', root).forEach(b => b.onclick = () => {
      view = b.dataset.view;
      $$('[data-view]', root).forEach(x => x.classList.toggle('active', x === b));
      rerenderGrid();
    });
    /* Salto direto para uma data */
    $('#sch-jump')?.addEventListener('change', e => {
      if (!e.target.value) return;
      dayDate = e.target.value; view = 'day';
      $$('[data-view]', root).forEach(x => x.classList.toggle('active', x.dataset.view === 'day'));
      rerenderGrid();
    });
    /* Deslizar (swipe) para navegar entre datas — toque e arrastar */
    const grid = $('#sch-grid');
    if (grid) {
      let sx = 0, sy = 0, swiping = false;
      grid.addEventListener('touchstart', e => { sx = e.touches[0].clientX; sy = e.touches[0].clientY; swiping = true; }, { passive: true });
      grid.addEventListener('touchend', e => {
        if (!swiping) return; swiping = false;
        const dx = e.changedTouches[0].clientX - sx, dy = e.changedTouches[0].clientY - sy;
        if (Math.abs(dx) > 60 && Math.abs(dx) > Math.abs(dy) * 1.4) {
          if (dx < 0) { if (view === 'week') weekOffset++; else dayDate = dateKey(addDays(parseKey(dayDate), 1)); }
          else { if (view === 'week') weekOffset--; else dayDate = dateKey(addDays(parseKey(dayDate), -1)); }
          rerenderGrid();
        }
      }, { passive: true });
      /* Roda do mouse horizontal / trackpad também navega */
      let wheelLock = 0;
      grid.addEventListener('wheel', e => {
        if (Math.abs(e.deltaX) < 25 || Math.abs(e.deltaX) < Math.abs(e.deltaY)) return;
        const now = Date.now(); if (now - wheelLock < 500) return; wheelLock = now;
        if (e.deltaX > 0) { if (view === 'week') weekOffset++; else dayDate = dateKey(addDays(parseKey(dayDate), 1)); }
        else { if (view === 'week') weekOffset--; else dayDate = dateKey(addDays(parseKey(dayDate), -1)); }
        rerenderGrid();
      }, { passive: true });
    }
    return () => { refreshFn = null; };
  }
};
