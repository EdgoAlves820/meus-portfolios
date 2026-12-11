/* MeAtende AI — charts.js: SVG sem dependências; vazio/nulo/NaN = estado vazio. */
import { esc } from './utils.js';
import { t } from './i18n.js';
const GREEN = '#2D8182', GOLD = '#C9A227', DARK = '#111827', TEAL = '#21575A';
function finiteSeries(data){ if(!Array.isArray(data)) return []; return data.map(v=>v===null||v===undefined||v==='' ? null : Number(v)).map(v=>Number.isFinite(v)?v:null); }
function emptyChart(height=190){ return `<div class="chart-empty" style="min-height:${Math.max(72,height)}px" role="img" aria-label="${esc(t('c.noData'))}"><span>${esc(t('c.noData'))}</span></div>`; }
const safeColor=c=>/^#[0-9a-fA-F]{3,8}$/.test(String(c||''))?c:GREEN;

export function lineChart({data,labels=[],height=190,color=GREEN,id='lc'}={}){
  const values=finiteSeries(data); if(!values.some(v=>v!==null)) return emptyChart(height);
  color=safeColor(color); const w=640,h=height,pad={l:8,r:8,t:16,b:24};
  const max=Math.max(...values.filter(v=>v!==null),1)*1.15, iw=w-pad.l-pad.r, ih=h-pad.t-pad.b;
  const pts=values.map((v,i)=>v===null?null:[values.length===1?pad.l+iw/2:pad.l+(i/Math.max(1,values.length-1))*iw, pad.t+ih-(Math.max(0,v)/max)*ih]);
  const segments=[]; let cur=[]; pts.forEach(p=>{ if(p)cur.push(p); else if(cur.length){segments.push(cur);cur=[];} }); if(cur.length)segments.push(cur);
  const paths=segments.map(seg=>{ const path=seg.map((p,i)=>(i?'L':'M')+p[0].toFixed(1)+' '+p[1].toFixed(1)).join(' ');
    const area=seg.length>1?`<path d="${path} L ${seg[seg.length-1][0].toFixed(1)} ${pad.t+ih} L ${seg[0][0].toFixed(1)} ${pad.t+ih} Z" fill="url(#g-${esc(id)})" class="chart-area"/>`:'';
    return `${area}<path d="${path}" fill="none" stroke="${color}" stroke-width="2.6" stroke-linecap="round" class="chart-line"/>`; }).join('');
  const grid=[0.25,0.5,0.75].map(f=>`<line x1="${pad.l}" x2="${w-pad.r}" y1="${pad.t+ih*f}" y2="${pad.t+ih*f}" class="chart-grid"/>`).join('');
  const dots=pts.map((p,i)=>p?`<circle cx="${p[0]}" cy="${p[1]}" r="3.4" fill="#fff" stroke="${color}" stroke-width="2" class="chart-dot"><title>${esc(labels[i]||'')}: ${esc(values[i])}</title></circle>`:'').join('');
  const lbls=(Array.isArray(labels)?labels:[]).map((l,i)=>{ if(!pts[i])return ''; if(labels.length>10&&i%Math.ceil(labels.length/7)!==0)return ''; return `<text x="${pts[i][0]}" y="${h-6}" text-anchor="middle" class="chart-lbl">${esc(l)}</text>`; }).join('');
  return `<svg viewBox="0 0 ${w} ${h}" class="chart" preserveAspectRatio="none" role="img" aria-label="${esc(t('c.details'))}"><defs><linearGradient id="g-${esc(id)}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="${color}" stop-opacity=".28"/><stop offset="1" stop-color="${color}" stop-opacity="0"/></linearGradient></defs>${grid}${paths}${dots}${lbls}</svg>`;
}
export function barChart({data,labels=[],height=190,color=GREEN,id='bc'}={}){
  const values=finiteSeries(data); if(!values.some(v=>v!==null)) return emptyChart(height);
  color=safeColor(color); const w=640,h=height,pad={l:8,r:8,t:14,b:24};
  const max=Math.max(...values.filter(v=>v!==null),1)*1.15, iw=w-pad.l-pad.r, ih=h-pad.t-pad.b, slot=iw/Math.max(1,values.length), bw=Math.max(2,slot*0.58);
  const bars=values.map((v,i)=>{ if(v===null)return ''; const x=pad.l+(i+0.5)*slot-bw/2, bh=(Math.max(0,v)/max)*ih;
    return `<rect x="${x}" y="${pad.t+ih-bh}" width="${bw}" height="${bh}" rx="5" fill="${color}" opacity="${0.55+0.45*(Math.max(0,v)/max)}" class="chart-bar" style="animation-delay:${i*50}ms"><title>${esc(labels[i]||'')}: ${esc(v)}</title></rect>`; }).join('');
  const lbls=(Array.isArray(labels)?labels:[]).map((l,i)=>{ if(labels.length>10&&i%Math.ceil(labels.length/7)!==0)return ''; return `<text x="${pad.l+(i+0.5)*slot}" y="${h-6}" text-anchor="middle" class="chart-lbl">${esc(l)}</text>`; }).join('');
  return `<svg viewBox="0 0 ${w} ${h}" class="chart" preserveAspectRatio="none" role="img" aria-label="${esc(t('c.details'))}">${[0.25,0.5,0.75].map(f=>`<line x1="${pad.l}" x2="${w-pad.r}" y1="${pad.t+ih*f}" y2="${pad.t+ih*f}" class="chart-grid"/>`).join('')}${bars}${lbls}</svg>`;
}
export function hBarChart({data,labels=[],color=GREEN,format=v=>v}={}){
  const values=finiteSeries(data); const rows=values.map((v,i)=>({v,label:labels?.[i]})).filter(r=>r.v!==null&&r.label!==undefined&&r.label!=='');
  if(!rows.length) return emptyChart(96); color=safeColor(color); const max=Math.max(...rows.map(r=>Math.max(0,r.v)),1);
  return `<div class="hbars">${rows.map((r,i)=>`<div class="hbar-row"><span class="hbar-label">${esc(r.label)}</span><div class="hbar-track"><div class="hbar-fill" style="width:${(Math.max(0,r.v)/max*100).toFixed(1)}%;background:${color};animation-delay:${i*70}ms"></div></div><span class="hbar-val">${esc(format(r.v))}</span></div>`).join('')}</div>`;
}
export function donut({value,size=120,stroke=12,color=GREEN,track='#e8f3ee',label='',sub=''}={}){
  const numeric=value===null||value===undefined||value==='' ? null : Number(value); const measured=Number.isFinite(numeric);
  const pct=measured?Math.min(100,Math.max(0,numeric)):0, shownLabel=measured?label:'—', shownSub=measured?sub:(sub||t('c.notMeasured'));
  const r=(size-stroke)/2,c=2*Math.PI*r,off=c*(1-pct/100);
  return `<div class="donut-wrap" style="width:${size}px" role="img" aria-label="${esc(shownLabel)} ${esc(shownSub)}"><svg width="${size}" height="${size}" viewBox="0 0 ${size} ${size}" class="donut" aria-hidden="true"><circle cx="${size/2}" cy="${size/2}" r="${r}" fill="none" stroke="${safeColor(track)}" stroke-width="${stroke}"/><circle cx="${size/2}" cy="${size/2}" r="${r}" fill="none" stroke="${safeColor(color)}" stroke-width="${stroke}" stroke-linecap="round" stroke-dasharray="${c}" stroke-dashoffset="${off}" transform="rotate(-90 ${size/2} ${size/2})" class="donut-fill"/></svg><div class="donut-center"><strong>${esc(shownLabel)}</strong>${shownSub?`<span>${esc(shownSub)}</span>`:''}</div></div>`;
}
export function funnelChart({stages=[],values=[],colors=[GREEN,TEAL,GOLD,'#4d7c0f',DARK]}={}){
  const vals=finiteSeries(values); const rows=(Array.isArray(stages)?stages:[]).map((s,i)=>({s,v:vals[i]})).filter(r=>r.v!==null);
  if(!rows.length) return emptyChart(120); const max=Math.max(...rows.map(r=>Math.max(0,r.v)),1);
  return `<div class="funnel-viz">${rows.map((r,i)=>{ const wPct=30+(Math.max(0,r.v)/max)*70, next=rows[i+1];
    return `<div class="funnel-row"><div class="funnel-bar" style="width:${wPct}%;background:${safeColor(colors[i%colors.length])};animation-delay:${i*80}ms"><span>${esc(r.s)}</span><strong>${esc(r.v)}</strong></div>${next&&r.v>0?`<span class="funnel-rate">${Math.round(next.v/r.v*100)}% →</span>`:''}</div>`; }).join('')}</div>`;
}
export function sparkline(data,color=GREEN,w=120,h=36){
  const values=finiteSeries(data).filter(v=>v!==null);
  if(!values.length) return `<span class="chart-empty-inline" role="img" aria-label="${esc(t('c.noData'))}">—</span>`;
  const max=Math.max(...values,1),min=Math.min(...values,0);
  const pts=values.map((v,i)=>[values.length===1?w/2:i/(values.length-1)*w, h-4-((v-min)/Math.max(1,max-min))*(h-8)]);
  const path=pts.map((p,i)=>(i?'L':'M')+p[0].toFixed(1)+' '+p[1].toFixed(1)).join(' ');
  const dot=values.length===1?`<circle cx="${pts[0][0]}" cy="${pts[0][1]}" r="3" fill="${safeColor(color)}"/>`:'';
  return `<svg viewBox="0 0 ${w} ${h}" class="sparkline" preserveAspectRatio="none" role="img" aria-label="${esc(t('c.details'))}"><path d="${path}" fill="none" stroke="${safeColor(color)}" stroke-width="2.2" stroke-linecap="round"/>${dot}</svg>`;
}
export function qrSVG(seedNum=7,size=210){
  let s=seedNum>>>0; const rnd=()=>{s=(s*1664525+1013904223)>>>0;return s/4294967296;};
  const n=25,cell=size/n; let cells='';
  const finder=(x,y)=>`<rect x="${x*cell}" y="${y*cell}" width="${7*cell}" height="${7*cell}" fill="#111"/><rect x="${(x+1)*cell}" y="${(y+1)*cell}" width="${5*cell}" height="${5*cell}" fill="#fff"/><rect x="${(x+2)*cell}" y="${(y+2)*cell}" width="${3*cell}" height="${3*cell}" fill="#111"/>`;
  const inFinder=(x,y)=>(x<8&&y<8)||(x>=n-8&&y<8)||(x<8&&y>=n-8);
  for(let y=0;y<n;y++)for(let x=0;x<n;x++){ if(inFinder(x,y))continue; if(rnd()>0.52)cells+=`<rect x="${(x*cell).toFixed(1)}" y="${(y*cell).toFixed(1)}" width="${(cell*.92).toFixed(1)}" height="${(cell*.92).toFixed(1)}" rx="1" fill="#111"/>`; }
  return `<svg viewBox="0 0 ${size} ${size}" width="${size}" height="${size}" class="qr-svg" role="img" aria-label="QR Code demo"><rect width="${size}" height="${size}" fill="#fff"/>${cells}${finder(0,0)}${finder(n-7,0)}${finder(0,n-7)}<rect x="${size/2-22}" y="${size/2-22}" width="44" height="44" rx="10" fill="#2D8182"/><path d="M${size/2-10} ${size/2-4} a10 10 0 1 1 4 8 l-6 2 1.6-5.4 a10 10 0 0 1 6.4-4.6z" fill="#fff"/></svg>`;
}
