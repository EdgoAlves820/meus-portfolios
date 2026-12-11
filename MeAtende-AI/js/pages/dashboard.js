/* MeAtende AI — pages/dashboard.js
   Demo: métricas fictícias com selo DEMO. Real: só dados do banco;
   sem metrics:read, nenhum valor de receita; não medido = —. */
import { t } from '../i18n.js';
import { loc, tt } from '../content.js';
import { icon } from '../icons.js';
import { $, $$, esc, bus, money, num, avatar, fmtDate, fmtWeekday, dateKey, addDays, relTime, greetingKey } from '../utils.js';
import { state, todayAppointments, isOpenNow, DOCTORS } from '../store.js';
import { kpiCard, badge, emptyState } from '../ui.js';
import { lineChart, barChart, donut, hBarChart } from '../charts.js';
import { navigate } from '../app.js';
import { isApiMode, can } from '../api.js';

const STAGE_COLORS = { lead: '#34c98a', qualified: '#0f766e', scheduled: '#C9A227', confirmed: '#0E9F6E', done: '#10201a', lost: '#9aa8a2' };
const demo = () => !isApiMode();
const canMetrics = () => can('metrics:read');
const metricsDays = () => (Array.isArray(state.metrics?.days) ? state.metrics.days : []);
const finite = v => v !== null && v !== undefined && Number.isFinite(Number(v));

function heroHTML() {
  const d = new Date();
  const name = state.settings.profile.name.replace(/^Clínica\s+/i, '');
  return `<div class="dash-hero">
    <div>
      <h1>${t(greetingKey())}, ${esc(name)}! <span class="wave" aria-hidden="true">👋</span></h1>
      <p>${demo() ? t('dash.subtitle') : t('dash.subtitleReal')}</p>
      <span class="dash-hero-date">${icon('calendarDays', 13)} ${fmtWeekday(d)}, ${fmtDate(d, { day: '2-digit', month: 'long', year: 'numeric' })} · ${isOpenNow() ? '🟢 ' + t('hours.openNow') : '🌙 ' + t('hours.closedNow')}</span>
    </div>
    <div class="dash-hero-actions">
      <button type="button" class="btn hero-btn gold" data-go="whatsapp">${icon('whatsapp', 16)} ${t('dash.openWhats')}</button>
      ${canMetrics() ? `<button type="button" class="btn hero-btn" data-go="internal">${icon('cpu', 16)} ${t('dash.askManager')}</button>` : ''}
      ${can('settings:write') ? `<button type="button" class="btn hero-btn" data-go="ai">${icon('bot', 16)} ${t('dash.trainAi')}</button>` : ''}
      <button type="button" class="btn hero-btn" data-go="schedule">${icon('calendar', 16)} ${t('nav.schedule')}</button>
    </div>
  </div>`;
}

function weekAppointments() {
  const today = new Date(); today.setHours(0, 0, 0, 0);
  const keys = Array.from({ length: 7 }, (_, i) => dateKey(addDays(today, i)));
  return state.appointments.filter(a => keys.includes(a.date) && a.status !== 'cancelled');
}
function deltaPct(current, previous) {
  if (!finite(current) || !finite(previous) || Number(previous) === 0) return '';
  const pct = Math.round((current - previous) / Math.abs(previous) * 100);
  return `${pct > 0 ? '+' : ''}${pct}%`;
}

function kpisHTML() {
  const appts = todayAppointments();
  if (demo() && canMetrics()) {
    return `<div class="kpi-grid">
      ${kpiCard({ label: t('dash.kpi.appts'), countTo: appts.length, sub: '+25% ' + t('c.vsYesterday'), ic: 'calendar', delta: '+25%' })}
      ${kpiCard({ label: t('dash.kpi.chats'), countTo: state.counters.chatsToday, sub: t('dash.sophiaHandled', { n: state.counters.solvedPct }), ic: 'message', delta: '+18%' })}
      ${kpiCard({ label: t('dash.kpi.sla'), value: finite(state.counters.avgResponse) ? state.counters.avgResponse + 's' : '—', sub: t('dash.slaMax'), ic: 'clock', tone: 'gold', delta: '-32%' })}
      ${kpiCard({ label: t('dash.kpi.revenue'), countTo: state.counters.revenueMonth, money: true, sub: t('dash.byAi'), ic: 'dollar', tone: 'dark', delta: '+21%' })}
    </div>`;
  }
  const week = weekAppointments();
  const pending = week.filter(a => a.status === 'pending').length;
  const confirmed = week.filter(a => a.status === 'confirmed').length;
  const yesterdayKey = dateKey(addDays(new Date(), -1));
  const yesterday = state.appointments.filter(a => a.date === yesterdayKey && a.status !== 'cancelled').length;
  if (!canMetrics() || !state.metricsAvailable) {
    return `<div class="kpi-grid">
      ${kpiCard({ label: t('dash.kpi.appts'), countTo: appts.length, sub: t('c.vsYesterday') + ': ' + num(yesterday), ic: 'calendar', delta: deltaPct(appts.length, yesterday) })}
      ${kpiCard({ label: t('dash.pendingWeek'), countTo: pending, ic: 'clock', tone: 'gold' })}
      ${kpiCard({ label: t('dash.confirmedWeek'), countTo: confirmed, ic: 'checkCircle' })}
      ${kpiCard({ label: t('sched.perWeek'), countTo: week.length, ic: 'calendarDays', tone: 'dark' })}
    </div>
    ${!canMetrics() ? `<p class="field-hint mb-3">${icon('shield', 12)} ${t('dash.noRevenuePerm')}</p>` : ''}`;
  }
  const days = metricsDays();
  const last30 = days.slice(-30), prev30 = days.slice(-60, -30);
  const revenue = last30.reduce((s, d) => s + (finite(d.revenue) ? Number(d.revenue) : 0), 0);
  const prevRevenue = prev30.reduce((s, d) => s + (finite(d.revenue) ? Number(d.revenue) : 0), 0);
  const bookings = last30.reduce((s, d) => s + (finite(d.bookings) ? Number(d.bookings) : 0), 0);
  const prevBookings = prev30.reduce((s, d) => s + (finite(d.bookings) ? Number(d.bookings) : 0), 0);
  return `<div class="kpi-grid">
    ${kpiCard({ label: t('dash.kpi.appts'), countTo: appts.length, sub: t('c.vsYesterday') + ': ' + num(yesterday), ic: 'calendar', delta: deltaPct(appts.length, yesterday) })}
    ${kpiCard({ label: t('dash.bookingsPeriod'), countTo: bookings, sub: t('rep.vsPrev'), ic: 'calendarDays', delta: deltaPct(bookings, prevBookings) })}
    ${kpiCard({ label: t('dash.pendingWeek'), countTo: pending, ic: 'clock', tone: 'gold' })}
    ${kpiCard({ label: t('dash.revenueDone'), countTo: revenue, money: true, sub: t('rep.vsPrev'), ic: 'dollar', tone: 'dark', delta: deltaPct(revenue, prevRevenue) })}
  </div>`;
}

let revPeriod = 7;
const REV_PERIODS = [3, 7, 15, 30, 90, 180, 365, 1825];
function aggregate(days, field) {
  const n = days.length;
  const maxPts = n > 730 ? 20 : 30;
  const dateOf = d => new Date(d.date + 'T12:00:00');
  if (n <= maxPts) {
    return {
      data: days.map(d => finite(d[field]) ? Number(d[field]) : null),
      labels: days.map(d => fmtDate(dateOf(d), n > 15 ? { day: '2-digit', month: '2-digit' } : { weekday: 'short' }))
    };
  }
  const size = Math.ceil(n / maxPts);
  const data = [], labels = [];
  for (let i = 0; i < n; i += size) {
    const chunk = days.slice(i, i + size);
    const vals = chunk.map(d => finite(d[field]) ? Number(d[field]) : null).filter(v => v !== null);
    data.push(vals.length ? vals.reduce((s, v) => s + v, 0) : null);
    const first = dateOf(chunk[0]);
    labels.push(n > 365 ? fmtDate(first, { month: 'short', year: '2-digit' }) : fmtDate(first, { day: '2-digit', month: '2-digit' }));
  }
  return { data, labels };
}
function revenueCardHTML() {
  if (!canMetrics()) {
    // Recepcionista: agendamentos reais por dia, sem receita.
    const today = new Date(); today.setHours(0, 0, 0, 0);
    const days = Array.from({ length: 7 }, (_, i) => {
      const d = addDays(today, i - 3), key = dateKey(d);
      return { date: key, bookings: state.appointments.filter(a => a.date === key && a.status !== 'cancelled').length };
    });
    const { data, labels } = aggregate(days, 'bookings');
    return `<div class="card" id="rev-card">
      <div class="card-head"><div><div class="card-title">${icon('calendarDays', 17)} ${t('dash.apptsByDay')}</div>
      <div class="card-sub">${num(days.reduce((s, d) => s + d.bookings, 0))} ${t('rev.bookings')}</div></div></div>
      ${barChart({ data, labels, id: 'dash-appts' })}
    </div>`;
  }
  const days = metricsDays().slice(-revPeriod);
  const { data, labels } = aggregate(days, 'revenue');
  const opts = REV_PERIODS.map(p => `<option value="${p}" ${p === revPeriod ? 'selected' : ''}>${t('rev.period.' + p)}</option>`).join('');
  const totalRevenue = days.reduce((s, d) => s + (finite(d.revenue) ? Number(d.revenue) : 0), 0);
  const totalBookings = days.reduce((s, d) => s + (finite(d.bookings) ? Number(d.bookings) : 0), 0);
  return `<div class="card" id="rev-card">
    <div class="card-head">
      <div><div class="card-title">${icon('trendUp', 17)} ${demo() ? t('dash.revenue') : t('dash.revenueDone')}</div>
      <div class="card-sub">${days.length ? `${money(totalRevenue)} · ${num(totalBookings)} ${t('rev.bookings')}` : t('c.noData')}</div></div>
      <div class="flex items-center gap-2">
        <select class="input" id="rev-period" style="width:auto;padding:6px 10px;font-size:12px" aria-label="${esc(t('dash.revenue'))}">${opts}</select>
        
      </div>
    </div>
    ${lineChart({ data, labels, id: 'dash-rev' })}
  </div>`;
}
function wireRev(root) {
  const sel = $('#rev-period', root);
  if (!sel) return;
  sel.addEventListener('change', () => {
    revPeriod = parseInt(sel.value, 10) || 7;
    const card = $('#rev-card', root);
    if (card) card.outerHTML = revenueCardHTML();
    wireRev(root);
  });
}

function todayCardHTML() {
  const appts = todayAppointments();
  return `<div class="card">
    <div class="card-head">
      <div><div class="card-title">${icon('calendarDays', 17)} ${t('dash.next')}</div>
      <div class="card-sub">${appts.length} ${t('sched.todayCount')}</div></div>
      <button type="button" class="btn btn-soft btn-sm" data-go="schedule">${t('c.viewAll')} ${icon('arrowRight', 13)}</button>
    </div>
    ${appts.length ? appts.slice(0, 6).map(a => {
      const type = state.apptTypes.find(x => x.id === a.type);
      const doc = (DOCTORS.find(d => d.id === a.doctor)?.name || '');
      return `<div class="appt-row">
        <span class="appt-time">${esc(a.time)}</span>
        <span class="appt-type-dot" style="background:${/^#[0-9a-fA-F]{6}$/.test(type?.color || '') ? type.color : '#0E9F6E'}"></span>
        <div class="appt-info"><b>${esc(a.patient)}</b><small>${esc(loc(type?.name || ''))} · ${esc(doc)}</small></div>
        ${badge(t(`sched.status.${a.status}`), a.status === 'confirmed' ? 'green' : a.status === 'pending' ? 'gold' : 'dark')}
      </div>`;
    }).join('') : emptyState('calendar', t('dash.noAppts'))}
  </div>`;
}

function sophiaCardHTML() {
  if (demo()) {
    return `<div class="card sophia-card">
      <div class="card-head"><div class="card-title">${icon('bot', 17)} Sophia</div></div>
      ${donut({ value: state.counters.solvedPct, label: finite(state.counters.solvedPct) ? state.counters.solvedPct + '%' : '—', sub: t('dash.kpi.solved'), size: 128 })}
      <div class="sophia-stats">
        <div class="sophia-stat"><b>${finite(state.counters.avgResponse) ? state.counters.avgResponse + 's' : '—'}</b><small>${t('rep.avgFirst')}</small></div>
        <div class="sophia-stat"><b>${state.issues.length}</b><small>${t('nav.needs')}</small></div>
        <div class="sophia-stat"><b>${num(state.counters.chatsToday)}</b><small>${t('dash.kpi.chats')}</small></div>
        <div class="sophia-stat"><b>${state.autopilot ? t('c.active') : t('c.inactive')}</b><small>${t('set.tab.autopilot')}</small></div>
      </div>
    </div>`;
  }
  const week = weekAppointments();
  return `<div class="card sophia-card">
    <div class="card-head"><div class="card-title">${icon('bot', 17)} Sophia</div>${badge(t('app.sandbox'), 'gold', 'shield')}</div>
    ${donut({ value: null, label: '—', sub: t('c.notMeasured'), size: 128 })}
    <p class="field-hint" style="text-align:center">${t('dash.sophiaSandbox')}</p>
    <div class="sophia-stats">
      <div class="sophia-stat"><b>—</b><small>${t('rep.avgFirst')}</small></div>
      <div class="sophia-stat"><b>${week.filter(a => a.status === 'pending').length}</b><small>${t('dash.pendingWeek')}</small></div>
      <div class="sophia-stat"><b>—</b><small>${t('dash.kpi.chats')}</small></div>
      <div class="sophia-stat"><b>${state.autopilotKnown ? (state.autopilot ? t('c.active') : t('c.inactive')) : '—'}</b><small>${t('set.tab.autopilot')}</small></div>
    </div>
  </div>`;
}

function queueHealthHTML() {
  if (!demo()) {
    const pending = weekAppointments().filter(a => a.status === 'pending').length;
    return `<div class="card">
      <div class="card-head"><div><div class="card-title">${icon('clock', 17)} ${t('dash.queueHealth')}</div><div class="card-sub">${t('dash.queueRealSub')}</div></div>${badge(t('c.notSynced'), 'gold', 'shield')}</div>
      <div class="sla-status-row ${pending ? 'warn' : 'ok'}"><span class="left">${icon('calendar', 15)} ${t('dash.pendingWeek')}</span><b>${pending}</b></div>
      <div class="sla-status-row"><span class="left">${icon('message', 15)} ${t('nav.queue')}</span><b>—</b></div>
      <button type="button" class="btn btn-primary w-full mt-2" data-go="schedule">${icon('calendar', 15)} ${t('nav.schedule')}</button>
    </div>`;
  }
  return `<div class="card">
    <div class="card-head"><div><div class="card-title">${icon('clock', 17)} ${t('dash.queueHealth')}</div><div class="card-sub">${t('dash.queueSub')}</div></div>${badge(t('app.demo'), 'gold', 'flask')}</div>
    <div id="dash-sla-rows">${slaRowsHTML()}</div>
    <button type="button" class="btn btn-primary w-full mt-2" data-go="whatsapp">${icon('message', 15)} ${t('dash.openWhats')}</button>
  </div>`;
}
function slaRowsHTML() {
  const breached = state.queue.filter(q => q.seconds < 0).length;
  const risk = state.queue.filter(q => q.seconds >= 0 && q.seconds < 300).length;
  return `
    <div class="sla-status-row ${breached ? 'bad' : 'ok'}"><span class="left">${icon(breached ? 'alertCircle' : 'checkCircle', 15)} ${t('dash.underControl')}</span><b data-sla-breach>${breached} ${t('dash.breached')}</b></div>
    <div class="sla-status-row ${risk ? 'warn' : ''}"><span class="left">${icon('clock', 15)} ${t('queue.warning')}</span><b data-sla-risk>${risk}</b></div>
    <div class="sla-status-row ${state.issues.length ? 'warn' : 'ok'}"><span class="left">${icon('alert', 15)} ${t('dash.attention')}</span><b>${state.issues.length} ${t('dash.contacts')}</b></div>`;
}

function needsPreviewHTML() {
  if (!demo()) {
    const pending = weekAppointments().filter(a => a.status === 'pending').slice(0, 2);
    return `<div class="card">
      <div class="card-head"><div class="card-title">${icon('alert', 17)} ${t('dash.needsYou')}</div>
        <button type="button" class="btn btn-soft btn-sm" data-go="schedule">${t('c.viewAll')}</button></div>
      ${pending.length ? pending.map(a => `
        <div class="list-row" data-go="schedule" style="cursor:pointer">
          ${avatar(a.patient, 36)}
          <div class="flex-1"><b style="font-size:12.5px">${esc(a.patient)}</b><p style="font-size:11px" class="truncate">${esc(a.date)} · ${esc(a.time)} · ${esc(t('sched.status.pending'))}</p></div>
          ${icon('chevronRight', 15)}
        </div>`).join('') : emptyState('checkCircle', t('dash.noAppts'))}
    </div>`;
  }
  return `<div class="card">
    <div class="card-head"><div class="card-title">${icon('alert', 17)} ${t('dash.needsYou')}</div>
      <button type="button" class="btn btn-soft btn-sm" data-go="needs">${t('c.viewAll')}</button></div>
    ${state.issues.length ? state.issues.slice(0, 2).map(i => `
      <div class="list-row" data-go="needs" style="cursor:pointer">
        ${avatar(i.name, 36)}
        <div class="flex-1"><b style="font-size:12.5px">${esc(i.name)}</b><p style="font-size:11px" class="truncate">${esc(loc(i.reason))}</p></div>
        ${icon('chevronRight', 15)}
      </div>`).join('') : emptyState('checkCircle', t('dash.allClear'))}
  </div>`;
}

function activityHTML() {
  if (!demo()) {
    return `<div class="card">
      <div class="card-head"><div><div class="card-title">${icon('activity', 17)} ${t('dash.activityReal')}</div><div class="card-sub">${t('dash.activityRealSub')}</div></div>${badge(t('app.sandbox'), 'gold', 'shield')}</div>
      ${emptyState('activity', t('c.noData'))}
    </div>`;
  }
  return `<div class="card">
    <div class="card-head"><div><div class="card-title">${icon('activity', 17)} ${t('dash.live')}</div><div class="card-sub">${t('dash.liveSub')}</div></div><span class="pulse-live">${t('app.demo')}</span></div>
    <div class="activity-feed" id="activity-feed">${activityItemsHTML()}</div>
  </div>`;
}
function activityItemsHTML() {
  return state.activity.slice(0, 10).map((a, i) => {
    const rt = relTime(a.ts);
    return `<div class="activity-item list-in" style="animation-delay:${i * 40}ms">
      <span class="activity-ic">${icon(a.icon || 'zap', 14)}</span>
      <div class="flex-1"><p>${esc(tt(a.key, a.params))}</p><small>${t(rt.key, rt.params)}</small></div>
    </div>`;
  }).join('');
}

function funnelSnapHTML() {
  const stages = ['lead', 'qualified', 'scheduled', 'confirmed', 'done'];
  const cols = stages.map(s => state.funnel.find(c => c.id === s) || { items: [] });
  const max = Math.max(...cols.map(c => c.items.length), 1);
  return `<div class="card">
    <div class="card-head"><div class="card-title">${icon('kanban', 17)} ${t('dash.funnelSnap')}</div>
      <button type="button" class="btn btn-soft btn-sm" data-go="funnel" aria-label="${esc(t('nav.funnel'))}">${icon('arrowRight', 13)}</button></div>
    <div class="mini-funnel">
      ${stages.map((s, i) => {
        const col = cols[i];
        return `<div class="mini-funnel-row">
          <div class="bar" style="width:${Math.max(18, col.items.length / max * 100)}%;background:${STAGE_COLORS[s]}">${col.items.length}</div>
          <span>${t('funnel.' + s)}</span>
          <span class="val">${demo() || canMetrics() ? money(col.items.reduce((a, it) => a + (Number(it.value) || 0), 0), true) : ''}</span>
        </div>`;
      }).join('')}
    </div>
  </div>`;
}

function topSpecHTML() {
  const counts = {};
  state.appointments.filter(a => a.status !== 'cancelled').forEach(a => {
    const name = loc(state.apptTypes.find(x => x.id === a.type)?.name.split(' — ')[0] || '') || t('c.other');
    counts[name] = (counts[name] || 0) + 1;
  });
  if (demo()) {
    const extra = { [loc('Consulta Inicial')]: 14, [loc('Retorno')]: 11, [loc('Avaliação')]: 6, [loc('Procedimento')]: 5 };
    Object.entries(extra).forEach(([k, v]) => counts[k] = (counts[k] || 0) + v);
  }
  const sorted = Object.entries(counts).sort((a, b) => b[1] - a[1]).slice(0, 5);
  return `<div class="card">
    <div class="card-head"><div class="card-title">${icon('star', 17)} ${t('dash.topSpec')}</div>${demo() ? badge(t('app.demo'), 'gold', 'flask') : ''}</div>
    ${hBarChart({ labels: sorted.map(s => s[0]), data: sorted.map(s => s[1]), color: '#C9A227' })}
  </div>`;
}

export default {
  render() {
    return `
      ${heroHTML()}
      ${kpisHTML()}
      <div class="dash-grid">
        <div class="dash-col">${revenueCardHTML()}${todayCardHTML()}</div>
        <div class="dash-col">${sophiaCardHTML()}${queueHealthHTML()}${needsPreviewHTML()}</div>
      </div>
      <div class="dash-grid-3">${activityHTML()}${funnelSnapHTML()}${topSpecHTML()}</div>`;
  },
  mount(root) {
    $$('[data-go]', root).forEach(n => n.addEventListener('click', () => navigate(n.dataset.go)));
    wireRev(root);
    const offActivity = bus.on('activity', () => { const f = $('#activity-feed'); if (f) f.innerHTML = activityItemsHTML(); });
    const offSla = bus.on('sla', () => { const r = $('#dash-sla-rows'); if (r) r.innerHTML = slaRowsHTML(); });
    const offIssues = bus.on('issues', () => { const r = $('#dash-sla-rows'); if (r) r.innerHTML = slaRowsHTML(); });
    const offChats = bus.on('chats', () => {
      const k = $('.kpi-grid');
      if (k) {
        k.outerHTML = kpisHTML();
        import('../utils.js').then(({ animateCounters }) => animateCounters($('.kpi-grid')));
      }
    });
    return () => { offActivity(); offSla(); offIssues(); offChats(); };
  }
};
