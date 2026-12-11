/* =====================================================================
   MeAtende AI — cinematic.js
   Design system cinematográfico: barra de progresso, letreiros,
   vigneta e parallax vinculados à rolagem. Reveal na rolagem via
   IntersectionObserver. Respeita prefers-reduced-motion.
   ===================================================================== */
import { $, $$ } from './utils.js';

const reducedMotion = () => window.matchMedia('(prefers-reduced-motion: reduce)').matches;

let els = null;
let observer = null;
let initialized = false;
let ticking = false;
let scrollRaf = null;

export function initCinematic() {
  if (initialized) { refreshCinematic(document.body); return; }
  initialized = true;
  document.documentElement.classList.add('cine-ready');
  if (reducedMotion()) {
    /* Sem animação: só marca os elementos como visíveis */
    document.querySelectorAll('[data-cine]').forEach(el => el.classList.add('is-visible'));
    return;
  }

  /* Sobreposições fixas */
  const progress = document.createElement('div');
  progress.className = 'cine-progress';
  const vignette = document.createElement('div');
  vignette.className = 'cine-vignette';
  const grain = document.createElement('div');
  grain.className = 'cine-grain';
  document.body.append(progress, vignette, grain);
  els = { progress, vignette };

  autoTag(document.body);
  revealIn(document.body);

  /* Evento de rolagem — atualiza progresso, letreiros e parallax */
  const onScroll = () => {
    if (ticking) return;
    ticking = true;
    requestAnimationFrame(() => {
      ticking = false;
      updateScroll();
    });
  };
  window.addEventListener('scroll', onScroll, { passive: true });
  window.addEventListener('resize', onScroll, { passive: true });
  /* Atualiza inicial deferida para depois da primeira pintura — evita reflows
     síncronos (scrollHeight) bloqueando o LCP no DOMContentLoaded */
  requestAnimationFrame(() => requestAnimationFrame(() => updateScroll()));
}

/* Marca elementos comuns automaticamente e inicia o observer */
function revealIn(root) {
  // Observer único e persistente: NÃO desconectar a cada refresh.
  // Desconectar aqui cancelava a revelação de elementos fora de `root`
  // (ex.: itens do menu lateral marcados no boot) antes de o observer
  // disparar, deixando-os invisíveis para sempre (bug v1.2.0).
  if (!observer) observer = new IntersectionObserver(entries => {
    entries.forEach(en => {
      if (en.isIntersecting) {
        en.target.classList.add('is-visible');
        observer?.unobserve(en.target);
      }
    });
  }, { rootMargin: '0px 0px -8% 0px', threshold: 0.08 });
  $$('[data-cine]', root).forEach((el, i) => {
    if (!el.classList.contains('is-visible') && el.isConnected) {
      el.style.setProperty('--cine-delay', `${(i % 4) * 0.07}s`);
      observer.observe(el);
    }
  });
}
export function disconnectCinematic() {
  if (observer) { observer.disconnect(); observer = null; }
}

/* Marca elementos comuns do layout para revelação cinematográfica.
   O menu lateral (.nav-item) NUNCA entra: navegação não pode depender
   de animação para ficar visível. */
function autoTag(root) {
  $$('.card, .section-head, .sched-toolbar, .dash-col, .stat-row', root).forEach(el => {
    if (!el.hasAttribute('data-cine')) el.setAttribute('data-cine', '');
  });
}

/* Recalcula o estado vinculado à rolagem.
   Agrupa todas as leituras de layout antes de qualquer escrita, evitando
   reflow forçado síncrono entre leitura/escrita. */
function updateScroll() {
  if (!els) return;
  const doc = document.documentElement;
  const parallaxEls = $$('[data-cine-parallax]');

  /* --- Fase de leitura (sem escrever nada entre as medições) --- */
  const max = doc.scrollHeight - doc.clientHeight;
  const scrollY = window.scrollY;
  const vh = window.innerHeight;
  const transforms = parallaxEls.map(el => {
    const speed = parseFloat(el.dataset.cineParallax) || 0.15;
    const rect = el.getBoundingClientRect();
    const center = rect.top + rect.height / 2 - vh / 2;
    return { el, y: -center * speed * 0.12 };
  });

  /* --- Fase de escrita (batch) --- */
  const ratio = max > 0 ? Math.min(1, Math.max(0, scrollY / max)) : 0;
  els.progress.style.width = (ratio * 100) + '%';
  for (const { el, y } of transforms) el.style.transform = `translateY(${y.toFixed(2)}px)`;
}

/* Re-dispara a revelação após re-render de páginas (roteador hash) */
export function refreshCinematic(root = document.body) {
  if (reducedMotion()) {
    if (observer) { observer.disconnect(); observer = null; }
    root.querySelectorAll?.('[data-cine]').forEach(el => el.classList.add('is-visible'));
    return;
  }
  autoTag(root);
  revealIn(root);
  updateScroll();
}
