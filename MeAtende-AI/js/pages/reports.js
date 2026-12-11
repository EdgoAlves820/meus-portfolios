/* MeAtende AI — pages/reports.js
   Demo: números fictícios com selo. Real: receita só de concluídas;
   chats/SLA/IA/CSAT não medidos aparecem como —, nunca 0 medido. */
import { t } from '../i18n.js';
import { loc } from '../content.js';
import { icon } from '../icons.js';
import { $, $$, money, num, fmtDate, downloadCSV, esc } from '../utils.js';
import { state } from '../store.js';
import { toast, sectionHead, kpiCard, badge, emptyState } from '../ui.js';
import { lineChart, barChart, hBarChart, funnelChart, donut } from '../charts.js';
import { isApiMode } from '../api.js';

let period = 7;
const demo = () => !isApiMode();
const finite = v => v !== null && v !== undefined && Number.isFinite(Number(v));
function allDays() { return Array.isArray(state.metrics?.days) ? state.metrics.days : []; }
function data() { return allDays().slice(-period); }
function prevData() { return allDays().slice(-period * 2, -period); }
function sum(days, field) {
  const vals = days.map(d => finite(d[field]) ? Number(d[field]) : null).filter(v => v !== null);
  return vals.length ? vals.reduce((s, v) => s + v, 0) : null;
}
function avg(days, field) {
  const vals = days.map(d => finite(d[field]) ? Number(d[field]) : null).filter(v => v !== null);
  return vals.length ? Math.round(vals.reduce((s, v) => s + v, 0) / vals.length) : null;
}
function delta(current, previous) {
  if (!finite(current) || !finite(previous) || Number(previous) === 0) return '';
  const pct = Math.round((current - previous) / Math.abs(previous) * 100);
  return `${pct > 0 ? '+' : ''}${pct}%`;
}

function kpisHTML() {
  const d = data(), p = prevData();
  const revenue = sum(d, 'revenue'), bookings = sum(d, 'bookings'), chats = sum(d, 'chats');
  const conv = finite(chats) && chats > 0 && finite(bookings) ? Math.round(bookings / chats * 100) : null;
  return `
    ${kpiCard({ label: demo() ? t('rep.sales') : t('dash.revenueDone'), countTo: revenue, value: '—', money: true, ic: 'dollar', delta: demo() ? '+21%' : delta(revenue, sum(p, 'revenue')), sub: demo() ? t('app.demo') : t('rep.vsPrev') })}
    ${kpiCard({ label: t('dash.kpi.appts'), countTo: bookings, value: '—', ic: 'calendar', delta: demo() ? '+14%' : delta(bookings, sum(p, 'bookings')), sub: demo() ? t('app.demo') : t('rep.vsPrev') })}
    ${kpiCard({ label: t('rep.funnelConv'), value: conv === null ? '—' : conv + '%', ic: 'target', tone: 'gold', sub: conv === null ? t('c.notMeasured') : `${num(bookings)} / ${num(chats)}` })}
    ${demo()
      ? kpiCard({ label: t('rep.satisfaction'), value: '4.8/5', ic: 'star', tone: 'dark', sub: 'CSAT · ' + t('app.demo') })
      : kpiCard({ label: t('rep.satisfaction'), value: '—', ic: 'star', tone: 'dark', sub: t('rep.noCsat') })}`;
}

function insightHTML(specSorted, totalSpecRevenue) {
  if (demo()) {
    return `<div class="rep-insight">${icon('sparkles', 22)}<div><b>${t('rep.insight')} · ${t('app.demo')}</b><p>${t('rep.insightText')}</p></div></div>`;
  }
  if (!specSorted.length || !totalSpecRevenue) {
    return `<div class="rep-insight">${icon('info', 22)}<div><b>${t('rep.insight')}</b><p>${t('rep.insightNone')}</p></div></div>`;
  }
  const top2 = specSorted.slice(0, 2);
  const share = Math.round(top2.reduce((s, x) => s + x[1], 0) / totalSpecRevenue * 100);
  const names = top2.map(x => loc(x[0])).join(' + ');
  return `<div class="rep-insight">${icon('sparkles', 22)}<div><b>${t('rep.insight')}</b><p>${esc(names)}: ${share}% · ${t('rep.insightReal')}</p></div></div>`;
}

function chartsHTML() {
  const d = data();
  const labels = d.map(x => fmtDate(new Date(x.date + 'T12:00:00'), period > 10 ? { day: '2-digit', month: '2-digit' } : { weekday: 'short' }));
  const stages = ['lead', 'qualified', 'scheduled', 'confirmed', 'done'];
  const funnelVals = stages.map(s => (state.funnel.find(c => c.id === s)?.items.length) ?? 0);
  const specRevenue = {};
  state.appointments
    .filter(a => demo() || a.status === 'done')
    .forEach(a => {
      const ty = state.apptTypes.find(x => x.id === a.type);
      if (ty) specRevenue[ty.name.split(' — ')[0]] = (specRevenue[ty.name.split(' — ')[0]] || 0) + (Number(ty.price) || 0);
    });
  const specSorted = Object.entries(specRevenue).sort((a, b) => b[1] - a[1]).slice(0, 6);
  const totalSpecRevenue = specSorted.reduce((s, x) => s + x[1], 0);
  const avgSla = avg(d, 'slaOk');
  const aiShare = avg(d, 'aiShare');
  const chatsTotal = sum(d, 'chats');
  const revenueTotal = sum(d, 'revenue');

  return `
    ${insightHTML(specSorted, totalSpecRevenue)}
    <div class="rep-grid">
      <div class="card">
        <div class="card-head"><div class="card-title">${icon('trendUp', 16)} ${t('rep.revenueByDay')}</div>${badge(revenueTotal === null ? '—' : money(revenueTotal, true), 'green')}</div>
        ${lineChart({ data: d.map(x => finite(x.revenue) ? Number(x.revenue) : null), labels, id: 'rep-rev' })}
      </div>
      <div class="card">
        <div class="card-head"><div class="card-title">${icon('message', 16)} ${t('rep.chatsByDay')}</div>${badge(chatsTotal === null ? '—' : num(chatsTotal), 'gold')}</div>
        ${chatsTotal === null ? emptyState('message', t('c.notMeasured'), t('rep.chatsNotMeasured')) : barChart({ data: d.map(x => finite(x.chats) ? Number(x.chats) : null), labels, color: '#C9A227', id: 'rep-chats' })}
      </div>
      <div class="card">
        <div class="card-head"><div class="card-title">${icon('kanban', 16)} ${t('rep.funnelConv')}</div>${demo() ? badge(t('app.demo'), 'gold', 'flask') : ''}</div>
        ${funnelChart({ stages: stages.map(s => t('funnel.' + s)), values: funnelVals })}
      </div>
      <div class="card">
        <div class="card-head"><div class="card-title">${icon('pie', 16)} ${t('rep.bySpecialty')}</div></div>
        ${hBarChart({ labels: specSorted.map(s => loc(s[0])), data: specSorted.map(s => s[1]), format: v => money(v, true) })}
      </div>
      <div class="card">
        <div class="card-head"><div class="card-title">${icon('clock', 16)} ${t('rep.slaPerf')}</div>${badge(avgSla === null ? '—' : avgSla + '% ' + t('queue.within'), avgSla !== null && avgSla > 90 ? 'green' : 'gold')}</div>
        ${avgSla === null ? emptyState('clock', t('c.notMeasured'), t('rep.slaNotMeasured')) : `
          ${lineChart({ data: d.map(x => finite(x.slaOk) ? Number(x.slaOk) : null), labels, color: '#0f766e', id: 'rep-sla', height: 160 })}
          <div class="legend mt-2"><span><i style="background:#0f766e"></i> ${t('queue.within')}</span><span><i style="background:#C9A227"></i> ${t('dash.slaMax')}</span></div>`}
      </div>
      <div class="card">
        <div class="card-head"><div class="card-title">${icon('bot', 16)} ${t('rep.aiVsHuman')}</div></div>
        <div style="display:flex;align-items:center;gap:20px;flex-wrap:wrap">
          ${donut({ value: aiShare, label: aiShare === null ? '—' : aiShare + '%', sub: aiShare === null ? t('c.notMeasured') : 'Sophia AI', size: 120 })}
          <div style="display:grid;gap:10px;flex:1;min-width:160px">
            <div class="sla-status-row ok" style="margin:0"><span class="left">${icon('sparkles', 14)} Sophia</span><b>${aiShare === null ? '—' : aiShare + '%'}</b></div>
            <div class="sla-status-row" style="margin:0"><span class="left">${icon('user', 14)} ${t('wa.filter.human')}</span><b>${aiShare === null ? '—' : (100 - aiShare) + '%'}</b></div>
            <div class="sla-status-row" style="margin:0"><span class="left">${icon('zap', 14)} ${t('rep.avgFirst')}</span><b>${finite(state.counters.avgResponse) ? state.counters.avgResponse + 's' : '—'}</b></div>
            ${aiShare === null ? `<p class="field-hint">${t('rep.aiNotMeasured')}</p>` : ''}
          </div>
        </div>
      </div>
    </div>
    <div class="card mt-4">
      <div class="card-head"><div class="card-title">${icon('table', 16)} ${t('c.details')}</div></div>
      <div class="table-wrap"><table class="table">
        <thead><tr><th>${t('c.date')}</th><th>${demo() ? t('rep.sales') : t('dash.revenueDone')}</th><th>${t('nav.whatsapp')}</th><th>${t('dash.kpi.appts')}</th><th>${t('rep.slaPerf')}</th><th>${t('rep.aiVsHuman')}</th></tr></thead>
        <tbody>${d.length ? [...d].reverse().slice(0, 10).map(x => `
          <tr><td>${fmtDate(new Date(x.date + 'T12:00:00'), { day: '2-digit', month: 'short' })}</td>
          <td><b>${finite(x.revenue) ? money(x.revenue, true) : '—'}</b></td><td>${finite(x.chats) ? num(x.chats) : '—'}</td><td>${finite(x.bookings) ? num(x.bookings) : '—'}</td>
          <td>${finite(x.slaOk) ? badge(x.slaOk + '%', x.slaOk > 92 ? 'green' : 'gold') : '—'}</td><td>${finite(x.aiShare) ? x.aiShare + '% Sophia' : '—'}</td></tr>`).join('')
          : `<tr><td colspan="6">${t('c.noData')}</td></tr>`}
        </tbody>
      </table></div>
    </div>`;
}

export default {
  render() {
    return `
      ${sectionHead(t('rep.title'), t('rep.sub'), `
        <div class="tabs" role="tablist" aria-label="${esc(t('rep.title'))}">
          ${[7, 15, 30, 90].map(p => `<button type="button" class="tab ${period === p ? 'active' : ''}" data-period="${p}" aria-pressed="${period === p}">${t('rep.' + p)}</button>`).join('')}
        </div>
        ${demo() ? badge(t('app.demo'), 'gold', 'flask') : ''}
        <button type="button" class="btn btn-outline" id="rep-export">${icon('download', 15)} ${t('c.export')}</button>`)}
      <div class="rep-kpis" id="rep-kpis">${kpisHTML()}</div>
      <div id="rep-charts">${chartsHTML()}</div>`;
  },
  mount(root) {
    $$('[data-period]', root).forEach(b => b.onclick = () => {
      period = Number(b.dataset.period);
      $$('[data-period]', root).forEach(x => { x.classList.toggle('active', x === b); x.setAttribute('aria-pressed', String(x === b)); });
      $('#rep-kpis').innerHTML = kpisHTML();
      $('#rep-charts').innerHTML = chartsHTML();
      import('../utils.js').then(({ animateCounters }) => animateCounters($('#rep-kpis')));
    });
    $('#rep-export')?.addEventListener('click', () => {
      const rows = [[t('c.date'), t('rep.sales'), t('nav.whatsapp'), t('dash.kpi.appts'), t('rep.slaPerf'), 'AI %']];
      data().forEach(x => rows.push([
        x.date,
        finite(x.revenue) ? x.revenue : '',
        finite(x.chats) ? x.chats : '',
        finite(x.bookings) ? x.bookings : '',
        finite(x.slaOk) ? x.slaOk + '%' : '',
        finite(x.aiShare) ? x.aiShare + '%' : ''
      ]));
      downloadCSV(`meatende-relatorio-${period}d.csv`, rows);
      toast(t('rep.exported'), 'success');
    });
  }
};
