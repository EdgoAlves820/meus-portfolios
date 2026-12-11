/* =====================================================================
   MeAtende AI — store.js
   Estado central + dados semente (demo clínica) + persistência.
   ===================================================================== */
import { uid, storage, bus, dateKey, addDays, seededRandom } from './utils.js';

export const SLA_SECONDS = 15 * 60;

const API_MODE = typeof window !== 'undefined' && window.MEATENDE_CONFIG?.mode === 'api';

/* Horários oficiais da clínica. No modo real, são substituídos pelos
   horários salvos no backend durante a hidratação. */
export let HOURS = {
  0: null,                                  // Domingo: fechado
  1: { open: '07:00', close: '16:30' },
  2: { open: '07:00', close: '16:30' },
  3: { open: '07:00', close: '16:30' },
  4: { open: '07:00', close: '16:30' },
  5: { open: '07:00', close: '16:30' },
  6: { open: '08:00', close: '13:00' }
};

export function setWorkingHours(hours) {
  if (!hours || typeof hours !== 'object') return;
  const next = {};
  for (let d = 0; d <= 6; d++) {
    const day = hours[d] ?? hours[String(d)] ?? null;
    next[d] = day && day.open && day.close ? { open: day.open, close: day.close } : null;
  }
  HOURS = next;
}

export const DEFAULT_PROMPT = `Você é a Sophia, assistente virtual de atendimento da Clínica Exemplo Teste. Sua função é realizar o primeiro atendimento aos pacientes pelo WhatsApp, oferecendo informações, esclarecendo dúvidas administrativas, auxiliando nos agendamentos e encaminhando situações específicas para a equipe humana.

Você é uma inteligência artificial e deve informar isso claramente quando perguntarem. Você representa o canal oficial de atendimento da clínica. Você não é médica, enfermeira ou profissional de saúde. Você não pode realizar diagnósticos, prescrever medicamentos ou interpretar exames.

Horários: Segunda a Sexta 07h às 16h30 · Sábado 08h às 13h · Domingo e feriados fechados. Na demonstração suas respostas são simuladas; só agende dentro do horário de funcionamento.

Serviços: consulta inicial (30 min, R$ 150), retorno (20 min, R$ 100), avaliação (45 min, R$ 200) e procedimento (60 min, R$ 350). Profissionais: Dra. Ana Exemplo (Clínica Geral) e Dr. Bruno Teste (Avaliação Estética).

Formas de pagamento: Pix (com 5% de desconto), cartão de débito, cartão de crédito em até 3 vezes sem juros e dinheiro. Não atende convênios.

Regras: cordial e profissional, mensagens curtas (1–4 linhas), no máximo um emoji. Nunca diagnostique, não prescreva, não interprete exames. Seguir o fluxo de agendamento em etapas. Escale para humano: urgências, reclamações, dúvidas clínicas, receitas/laudos, problemas de cobrança, reembolsos e qualquer dúvida que não tenha segurança para responder.`;

export const SPECIALTIES = ['Consulta Inicial', 'Retorno', 'Avaliação', 'Procedimento'];

export const DOCTORS = [
  { id: 'd14', name: 'Dra. Ana Exemplo', spec: 'Clínica Geral' },
  { id: 'd15', name: 'Dr. Bruno Teste', spec: 'Avaliação Estética' }
];

const now = Date.now();
const today = new Date();
const tk = dateKey(today);

function seedAppointments() {
  const list = [];
  const base = [
    { off: 0, time: '07:30', patient: 'Pedro Santos', doctor: 'd14', type: 't14', status: 'done' },
    { off: 0, time: '09:00', patient: 'Mariana Costa', doctor: 'd14', type: 't14', status: 'confirmed' },
    { off: 0, time: '11:30', patient: 'Lucas Mendes', doctor: 'd14', type: 't15', status: 'confirmed' },
    { off: 0, time: '14:00', patient: 'Beatriz Ramos', doctor: 'd15', type: 't16', status: 'pending' },
    { off: 0, time: '15:30', patient: 'Camila Nogueira', doctor: 'd15', type: 't17', status: 'confirmed' },
    { off: 1, time: '10:00', patient: 'Beatriz Ramos', doctor: 'd15', type: 't16', status: 'confirmed' },
    { off: 1, time: '08:00', patient: 'João Pedro Reis', doctor: 'd14', type: 't14', status: 'confirmed' },
    { off: 2, time: '14:00', patient: 'Gabriel Alves', doctor: 'd15', type: 't17', status: 'pending' },
    { off: 2, time: '09:30', patient: 'Fernanda Dias', doctor: 'd14', type: 't16', status: 'confirmed' },
    { off: 3, time: '11:00', patient: 'Rafael Torres', doctor: 'd14', type: 't14', status: 'confirmed' },
    { off: 4, time: '13:30', patient: 'Larissa Prado', doctor: 'd15', type: 't16', status: 'pending' }
  ];
  base.forEach(b => {
    const d = addDays(today, b.off);
    const dow = d.getDay();
    if (dow === 0) return; // domingo fechado
    let time = b.time;
    if (dow === 6 && time >= '13:00') time = '09:00';
    list.push({ id: uid(), date: dateKey(d), time, duration: 45, patient: b.patient, doctor: b.doctor, type: b.type, status: b.status, source: 'sophia' });
  });
  return list;
}

function seedChats() {
  const m = (sender, text, minAgo, extra = {}) => ({ id: uid(), sender, text, ts: now - minAgo * 60000, ...extra });
  return [
    {
      id: 'c1', name: 'Ana Beatriz', phone: '+55 11 98877-6655', mode: 'ai', status: 'active', unread: 0,
      stage: 'scheduled', intent: 'Agendamento — Consulta Inicial', tags: ['Consulta Inicial', 'Primeira consulta'],
      messages: [
        m('user', 'Olá, gostaria de saber se vocês têm atendimento odontológico e cardiologia?', 34),
        m('sophia', 'Olá, Ana Beatriz! 👋 Sou a Sophia, assistente da Clínica Exemplo Teste. Oferecemos consulta inicial, retorno, avaliação e procedimento. Qual deles você gostaria de agendar?', 33),
        m('user', 'Consulta inicial, por favor. Pode ser hoje à tarde?', 31),
        m('sophia', 'Perfeito! Hoje tenho 14h30 e 15h45 com a Dra. Ana Exemplo. A consulta inicial é R$ 150. Qual horário prefere?', 30),
        m('user', 'Pode ser 14h30!', 28),
        m('sophia', 'Seu agendamento foi confirmado! ✅\n\n📅 Data: hoje\n⏰ Horário: 14h30\n🩺 Atendimento: Consulta Inicial\n👩‍⚕️ Profissional: Dra. Ana Exemplo\n\nPedimos que chegue com 10 minutos de antecedência.', 27, { kind: 'booking', data: { type: 'Consulta Inicial', time: '14:30', doctor: 'Dra. Ana Exemplo', value: 150 } })
      ]
    },
    {
      id: 'c2', name: 'Lucas Mendes', phone: '+55 21 97654-3210', mode: 'ai', status: 'active', unread: 2,
      stage: 'qualified', intent: 'Preço — Consulta Inicial', tags: ['Consulta Inicial', 'Preço'],
      messages: [
        m('user', 'Queria saber o valor da consulta inicial e se a avaliação tem um preço diferenciado.', 12),
        m('sophia', 'Olá, Lucas! 😊 A consulta inicial é R$ 150 (30 min), a avaliação R$ 200 (45 min) e o procedimento R$ 350 (60 min). No Pix há 5% de desconto. Quer que eu verifique os horários desta semana?', 11),
        m('user', 'Quero sim, de preferência amanhã cedo', 4)
      ]
    },
    {
      id: 'c3', name: 'Carla Souza', phone: '+55 31 99123-4567', mode: 'human', status: 'needs', unread: 1,
      stage: 'qualified', intent: 'Convênio + desconto especial', tags: ['Convênio', 'Financeiro'],
      messages: [
        m('user', 'Vocês atendem plano de saúde? E para um desconto no procedimento, teria condições especiais?', 9),
        m('sophia', 'Olá, Carla! 😊 Informo que não trabalhamos com convênios — nosso atendimento é particular. Para condições especiais de desconto no procedimento, vou transferir você para nossa equipe humana, que consegue negociar a melhor condição. Um momento, por favor. 🙏', 8),
        m('system', 'Sophia transferiu a conversa para atendimento humano (confiança 46% — regra: convênios e descontos >15%).', 8)
      ]
    },
    {
      id: 'c4', name: 'Fernando Lima', phone: '+55 41 98822-1144', mode: 'ai', status: 'active', unread: 0,
      stage: 'lead', intent: 'Informação — Avaliação', tags: ['Avaliação'],
      messages: [
        m('user', 'Quais dias a Dra. Ana Exemplo atende para avaliação?', 18),
        m('sophia', 'Olá, Fernando! A Dra. Ana Exemplo e o Dr. Bruno Teste atendem de segunda a sexta, 07h–16h30, e sábado 08h–13h. A avaliação é R$ 200 (45 min). Qual dia fica melhor para você?', 17)
      ]
    },
    {
      id: 'c5', name: 'Mariana Costa', phone: '+55 79 99911-2233', mode: 'ai', status: 'active', unread: 0,
      stage: 'confirmed', intent: 'Confirmação de consulta', tags: ['Consulta Inicial', 'Retorno'],
      messages: [
        m('sophia', 'Oi, Mariana! Passando para confirmar sua consulta inicial hoje às 09h00 com a Dra. Ana Exemplo. Podemos confirmar? ✅', 95),
        m('user', 'Confirmado! Estarei aí.', 90),
        m('sophia', 'Maravilha! Consulta confirmada. Chegue com 10 minutinhos de antecedência, por favor. Até logo! 💚', 89)
      ]
    },
    {
      id: 'c6', name: 'Roberto Alves', phone: '+55 85 98765-0011', mode: 'human', status: 'needs', unread: 3,
      stage: 'lead', intent: 'Reclamação — cobrança', tags: ['Financeiro', 'Urgente'],
      messages: [
        m('user', 'Fui cobrado duas vezes pela consulta de ontem. Quero resolver isso hoje.', 22),
        m('sophia', 'Sinto muito pelo transtorno, Roberto. Cobranças em duplicidade são tratadas pela nossa equipe financeira com prioridade. Já estou chamando um atendente humano. 🙏', 21),
        m('system', 'Escalonado automaticamente: assunto financeiro sensível (regra do playbook).', 21),
        m('user', 'Aguardo. Preciso do estorno ainda hoje.', 19)
      ]
    }
  ];
}

function seedQueue() {
  return [
    { id: 'q1', chatId: 'c1', name: 'Ana Beatriz', type: 'Consulta Inicial', priority: 'medium', status: 'in_service', seconds: 760, alerted: false },
    { id: 'q2', chatId: 'c2', name: 'Lucas Mendes', type: 'Consulta Inicial', priority: 'medium', status: 'waiting', seconds: 340, alerted: false },
    { id: 'q3', chatId: 'c3', name: 'Carla Souza', type: 'Convênio', priority: 'high', status: 'needs', seconds: 110, alerted: false },
    { id: 'q4', chatId: 'c4', name: 'Fernando Lima', type: 'Avaliação', priority: 'low', status: 'in_service', seconds: 600, alerted: false },
    { id: 'q5', chatId: 'c6', name: 'Roberto Alves', type: 'Financeiro', priority: 'high', status: 'needs', seconds: -95, alerted: true }
  ];
}

function seedFunnel() {
  return [
    { id: 'lead', items: [
      { id: 'f1', name: 'Felipe Melo', value: 150, desc: 'Primeira consulta inicial', ts: now - 3600e3 },
      { id: 'f2', name: 'Fernando Lima', value: 200, desc: 'Interesse em Avaliação', chatId: 'c4', ts: now - 1800e3 }
    ]},
    { id: 'qualified', items: [
      { id: 'f3', name: 'Lucas Mendes', value: 150, desc: 'Cotando consulta inicial', chatId: 'c2', ts: now - 700e3 },
      { id: 'f4', name: 'Carla Souza', value: 350, desc: 'Procedimento + convênio (escalonado)', chatId: 'c3', ts: now - 540e3 }
    ]},
    { id: 'scheduled', items: [
      { id: 'f5', name: 'Ana Beatriz', value: 150, desc: 'Consulta Inicial hoje 14h30', chatId: 'c1', ts: now - 1600e3 },
      { id: 'f6', name: 'Beatriz Ramos', value: 200, desc: 'Avaliação amanhã 10h', ts: now - 7200e3 },
      { id: 'f7', name: 'Gabriel Alves', value: 350, desc: 'Procedimento quinta 14h', ts: now - 9000e3 }
    ]},
    { id: 'confirmed', items: [
      { id: 'f8', name: 'Mariana Costa', value: 150, desc: 'Consulta Inicial hoje 09h — confirmada', chatId: 'c5', ts: now - 5400e3 },
      { id: 'f9', name: 'Camila Nogueira', value: 350, desc: 'Procedimento — confirmado', ts: now - 8000e3 }
    ]},
    { id: 'done', items: [
      { id: 'f10', name: 'Rodrigo Santoro', value: 350, desc: 'Procedimento finalizado', ts: now - 86400e3 },
      { id: 'f11', name: 'Pedro Santos', value: 150, desc: 'Consulta Inicial — realizado 07h30', ts: now - 14400e3 }
    ]},
    { id: 'lost', items: [
      { id: 'f12', name: 'Otávio Brum', value: 350, desc: 'Preferiu concorrente por preço', ts: now - 172800e3 }
    ]}
  ];
}

function seedMetrics() {
  const rnd = seededRandom(42);
  const days = [];
  const TOTAL = 1825; /* ~5 anos de histórico p/ os períodos longos */
  for (let i = TOTAL - 1; i >= 0; i--) {
    const d = addDays(today, -i);
    const dow = d.getDay();
    const base = dow === 0 ? 0.15 : dow === 6 ? 0.55 : 1;
    const growth = 0.55 + 0.45 * (1 - i / TOTAL); /* crescimento ao longo dos anos */
    const revenue = Math.round((900 + rnd() * 1700) * base * growth);
    const chats = Math.round((26 + rnd() * 34) * Math.max(base, .3) * growth);
    const bookings = Math.round(chats * (0.42 + rnd() * 0.22));
    days.push({ date: dateKey(d), revenue, chats, bookings, slaOk: Math.round(88 + rnd() * 11), aiShare: Math.round(88 + rnd() * 9) });
  }
  return { days };
}

function seed() {
  return {
    autopilot: true,
    chats: seedChats(),
    queue: seedQueue(),
    issues: [
      { id: 'i1', chatId: 'c3', name: 'Carla Souza', reason: 'Convênio não atendido + desconto no procedimento acima de 15% (fora da alçada da IA).', suggested: 'Carla, consegui verificar com a gerência: para o procedimento fechado à vista no Pix (com 5% de desconto) conseguimos uma condição especial, e o atendimento é particular. Posso montar a proposta?', createdAt: now - 8 * 60000, confidence: 46 },
      { id: 'i2', chatId: 'c6', name: 'Roberto Alves', reason: 'Cobrança em duplicidade — estorno exige aprovação humana do financeiro.', suggested: 'Roberto, identifiquei a cobrança duplicada de R$ 250. O estorno via Pix pode ser feito em até 2h úteis. Confirma a chave do seu telefone para devoluções?', createdAt: now - 21 * 60000, confidence: 31 }
    ],
    appointments: seedAppointments(),
    apptTypes: [
      { id: 't14', name: 'Consulta Inicial', duration: 30, price: 150, color: '#2D8182' },
      { id: 't15', name: 'Retorno', duration: 20, price: 100, color: '#0f766e' },
      { id: 't16', name: 'Avaliação', duration: 45, price: 200, color: '#C9A227' },
      { id: 't17', name: 'Procedimento', duration: 60, price: 350, color: '#4d7c0f' }
    ],
    funnel: seedFunnel(),
    notifications: [
      { id: uid(), key: 'ev.booked', params: { type: 'Consulta Inicial', name: 'Ana Beatriz', time: '14h30' }, ts: now - 2 * 60000, unread: true, icon: 'calendar', target: { page: 'whatsapp', chatId: 'c1' } },
      { id: uid(), key: 'ev.escalated', params: { name: 'Carla Souza' }, ts: now - 8 * 60000, unread: true, icon: 'alert', target: { page: 'needs', chatId: 'c3' } },
      { id: uid(), key: 'ev.sla', params: { name: 'Roberto Alves', m: 16 }, ts: now - 12 * 60000, unread: true, icon: 'clock', target: { page: 'queue', chatId: 'c6' } },
      { id: uid(), key: 'ev.confirmed', params: { name: 'Mariana Costa' }, ts: now - 90 * 60000, unread: false, icon: 'checkCircle', target: { page: 'schedule' } },
      { id: uid(), key: 'ev.payment', params: { value: { __m: 850 }, name: 'Rodrigo Santoro' }, ts: now - 20 * 3600e3, unread: false, icon: 'dollar', target: { page: 'funnel' } }
    ],
    activity: [
      { id: uid(), key: 'ev.replied', params: { name: 'Lucas Mendes', s: 8 }, ts: now - 60000, icon: 'zap' },
      { id: uid(), key: 'ev.booked', params: { type: 'Consulta Inicial', name: 'Ana Beatriz', time: '14h30' }, ts: now - 27 * 60000, icon: 'calendar' },
      { id: uid(), key: 'ev.confirmed', params: { name: 'Mariana Costa' }, ts: now - 89 * 60000, icon: 'checkCircle' },
      { id: uid(), key: 'ev.lead', params: { name: 'Felipe Melo', type: 'Consulta Inicial' }, ts: now - 3600e3, icon: 'users' },
      { id: uid(), key: 'ev.followup', params: { name: 'Gabriel Alves' }, ts: now - 2 * 3600e3, icon: 'refresh' }
    ],
    agentPrompt: DEFAULT_PROMPT,
    guardrails: { g1: true, g2: true, g3: true, g4: true, g5: true, g6: true, g7: true, g8: true, g9: true, g10: true },
    channels: { whatsapp: true, instagram: false, webchat: true, telegram: false },
    knowledge: [
      { id: 'k1', q: 'Quanto custa a consulta?', a: 'Consulta inicial R$ 150 (30 min) · retorno R$ 100 (20 min) · avaliação R$ 200 (45 min) · procedimento R$ 350 (60 min). No Pix há 5% de desconto.', cat: 'Preços' },
      { id: 'k2', q: 'Qual o horário de funcionamento?', a: 'Segunda a sexta 07h00 às 16h30; sábado 08h00 às 13h00; domingo fechado.', cat: 'Horários' },
      { id: 'k3', q: 'Onde fica a clínica?', a: 'Rua Exemplo de Teste, 123, Bairro Fictício, Cidade Teste/TS — em frente à Praça do Teste. Estacionamento rotativo na rua.', cat: 'Localização' },
      { id: 'k4', q: 'Vocês atendem convênios?', a: 'Não. O atendimento é particular. Formas de pagamento: Pix (com 5% de desconto), cartão de débito, cartão de crédito em até 3x sem juros e dinheiro.', cat: 'Pagamento' },
      { id: 'k5', q: 'Como remarcar ou cancelar?', a: 'Remarcação/cancelamento gratuitos até 4h antes. A Sophia oferece 2 novas opções de horário e atualiza a agenda.', cat: 'Políticas' },
      { id: 'k6', q: 'Quais serviços a clínica oferece?', a: 'Consulta Inicial (30 min), Retorno (20 min), Avaliação (45 min) e Procedimento (60 min). Profissionais: Dra. Ana Exemplo e Dr. Bruno Teste.', cat: 'Serviços' },
      { id: 'k7', q: 'É uma emergência, o que eu faço?', a: 'Emergências não são atendidas por aqui. Ligue 192 (SAMU) ou vá ao pronto-socorro mais próximo. Posso agendar uma consulta de rotina depois que você estiver seguro.', cat: 'Segurança' },
      { id: 'k8', q: 'Preciso de preparo para os exames?', a: 'Depende do exame. Após agendar, enviamos as instruções de preparo por WhatsApp (jejum, suspender medicações, etc.). Em caso de dúvida, nossa equipe confirma antes do procedimento.', cat: 'Preparo' },
      { id: 'k9', q: 'Quais as formas de pagamento e parcelamento?', a: 'Pix (com 5% de desconto), cartão de débito, cartão de crédito em até 3x sem juros e dinheiro. A nota fiscal é emitida no ato do pagamento e enviada por e-mail.', cat: 'Pagamento' },
      { id: 'k10', q: 'Menor pode ir sozinho à consulta?', a: 'Menores de 18 anos devem estar acompanhados do responsável legal, que autoriza o atendimento e o pagamento.', cat: 'Políticas' },
      { id: 'k11', q: 'Vocês fazem telemedicina / consulta online?', a: 'Por enquanto o atendimento é presencial. Caso haja interesse em atendimento online, posso registrar sua demanda e a equipe humana retorna.', cat: 'Serviços' },
      { id: 'k12', q: 'Como recebo resultados de exames?', a: 'Após o agendamento, enviamos as orientações por WhatsApp. Resultados e laudos são acompanhados com a equipe humana para a devida interpretação clínica.', cat: 'Exames' },
      { id: 'k13', q: 'Há estacionamento na clínica?', a: 'Há estacionamento rotativo na rua, em frente à Praça do Teste. O espaço de espera da clínica oferece acomodação para acompanhantes.', cat: 'Localização' },
      { id: 'k14', q: 'Como meus dados são tratados (LGPD)?', a: 'Seus dados são usados apenas para o atendimento, com sigilo e conforme a LGPD. Não compartilhamos com terceiros. Você pode solicitar acesso, correção ou exclusão a qualquer momento.', cat: 'Privacidade' }
    ],
    tone: { formality: 35, warmth: 85, length: 40, emoji: 55 },
    procedures: [
      { id: 'p1', key: 'ai.proc.booking', enabled: true, steps: ['Identificar especialidade desejada', 'Oferecer 2 horários livres reais da agenda', 'Confirmar nome completo e valor', 'Criar agendamento + mover funil para "Agendada"', 'Enviar confirmação e programar lembrete'] },
      { id: 'p2', key: 'ai.proc.reschedule', enabled: true, steps: ['Localizar consulta pelo telefone', 'Verificar regra de 4h de antecedência', 'Oferecer 2 novos horários', 'Atualizar agenda e Google Calendar'] },
      { id: 'p3', key: 'ai.proc.cancel', enabled: true, steps: ['Confirmar identidade do paciente', 'Cancelar e liberar o horário', 'Oferecer remarcação futura', 'Registrar motivo no funil'] },
      { id: 'p4', key: 'ai.proc.payment', enabled: true, steps: ['Gerar link Pix/cartão do valor confirmado', 'Acompanhar pagamento via webhook', 'Dar baixa e enviar recibo', 'Duplicidade/estorno → humano'] },
      { id: 'p5', key: 'ai.proc.handoff', enabled: true, steps: ['Detectar gatilho (urgência, reclamação, desconto >15%)', 'Resumir contexto para o atendente', 'Criar item em "Precisa de você"', 'Pausar IA naquela conversa'] },
      { id: 'p6', key: 'ai.proc.followup', enabled: true, steps: ['Lembrete 24h e 1h antes da consulta', 'Follow-up de lead frio após 48h', 'Pedido de avaliação pós-consulta', 'Reativar lead perdido após 30 dias'] }
    ],
    versions: [
      { id: 'v3', v: '2.0', note: 'Base de conhecimento 2.0 (Clínica Exemplo Teste) + IA explícita + melhorias de atendimento', ts: now - 2 * 86400e3, active: true },
      { id: 'v2', v: '1.2', note: 'Novos horários (07h) + regra de escalonamento financeiro', ts: now - 9 * 86400e3, active: false },
      { id: 'v1', v: '1.0', note: 'Versão inicial — agendamento e dúvidas', ts: now - 21 * 86400e3, active: false }
    ],
    quickReplies: [
      { id: 'qr1', trigger: 'preço|valor|quanto', text: 'Nossos valores: consulta inicial R$ 150 · retorno R$ 100 · avaliação R$ 200 · procedimento R$ 350. 😊 Qual serviço você procura? Já verifico os horários!' },
      { id: 'qr2', trigger: 'horário|hora|funciona', text: 'Atendemos seg–sex 07h–16h30 e sáb 08h–13h. Domingos e feriados fechados. Quer que eu veja um horário para você?' },
      { id: 'qr3', trigger: 'endereço|onde|local', text: 'Estamos na Rua Exemplo de Teste, 123, Bairro Fictício, Cidade Teste/TS, em frente à Praça do Teste. 📍 Estacionamento rotativo na rua.' },
      { id: 'qr4', trigger: 'agendar|marcar|consulta', text: 'Vamos agendar! 😊 Me diga qual serviço (consulta inicial, retorno, avaliação ou procedimento) e sua preferência de dia/turno que eu verifico a agenda agora.' },
      { id: 'qr5', trigger: 'convênio|plano|unimed', text: 'Atualmente não trabalhamos com convênios. Nossos atendimentos são particulares. 😊' }
    ],
    settings: {
      profile: { name: 'Clínica Exemplo Teste', segment: 'Clínica de exemplo — ambiente de homologação', address: 'Rua Exemplo de Teste, 123, Bairro Fictício, Cidade Teste/TS', phone: '(00) 0000-0000', role: 'gestor', greeting: 'Olá! 👋 Sou a Sophia, assistente virtual da Clínica Exemplo Teste. Como posso ajudar você hoje?' },
      playbook: { pb1: true, pb2: true, pb3: true, pb4: true, pb5: true, pb6: true },
      autopilot: { mode: 'full', confidence: 70, offhours: true, followup: true, remind: true }
    },
    integrations: {
      qr: { connected: true, number: '+55 79 99999-0001' },
      meta: { connected: false, token: '', phoneId: '', waba: '' },
      google: { connected: true, lastSync: now - 15 * 60000, account: 'conta@exemplo.local' },
      payments: { connected: true, provider: 'Mercado Pago', pixKey: 'financeiro@exemploteste.local', methods: ['pix', 'credit', 'debit', 'link'] },
      crm: { connected: false },
      webhook: { connected: false, url: '' }
    },
    metrics: seedMetrics(),
    patients: [], users: [], audit: [], integrationsApi: [],
    holidays: [], appointmentBufferMinutes: 0,
    metricsAvailable: true, configLoaded: true, autopilotKnown: true,
    internalChat: [],
    counters: { chatsToday: 142, solvedPct: 94, avgResponse: 12, revenueMonth: 14850 }
  };
}

/* ---------------- Estado + persistência ----------------
   Demo: schema versionado (v2) com merge/migração segura a partir do
   formato legado (v1, estado cru). Campos novos ganham o padrão da seed,
   tipos inválidos são descartados e segredos nunca são persistidos. */
export const DEMO_SCHEMA_VERSION = 2;
const isPlainObject = v => !!v && typeof v === 'object' && !Array.isArray(v);
function mergeWithSeed(saved, seedValue) {
  if (Array.isArray(seedValue)) return Array.isArray(saved) ? saved : JSON.parse(JSON.stringify(seedValue));
  if (isPlainObject(seedValue)) {
    const out = {};
    const src = isPlainObject(saved) ? saved : {};
    for (const k of Object.keys(seedValue)) out[k] = mergeWithSeed(src[k], seedValue[k]);
    // Preserva chaves extras conhecidas do usuário (ex.: funnelAuto), sem objetos estranhos.
    for (const k of Object.keys(src)) if (!(k in out) && ['string', 'number', 'boolean'].includes(typeof src[k])) out[k] = src[k];
    return out;
  }
  if (typeof seedValue === 'number') return Number.isFinite(Number(saved)) && saved !== null && saved !== undefined && saved !== '' ? Number(saved) : seedValue;
  if (typeof seedValue === 'boolean') return typeof saved === 'boolean' ? saved : seedValue;
  if (typeof seedValue === 'string') return typeof saved === 'string' ? saved : seedValue;
  return saved === undefined ? seedValue : saved;
}
function sanitizeDemoState(st) {
  // Nunca persistir token/chave de integração no navegador.
  if (st.integrations?.meta) st.integrations.meta.token = '';
  if (st.integrations?.payments) delete st.integrations.payments.key;
  for (const k of ['chats', 'queue', 'issues', 'appointments', 'apptTypes', 'funnel', 'notifications', 'activity', 'knowledge', 'procedures', 'versions', 'quickReplies', 'internalChat', 'patients', 'users', 'audit', 'integrationsApi', 'holidays']) {
    if (!Array.isArray(st[k])) st[k] = [];
  }
  if (!st.metrics || !Array.isArray(st.metrics.days) || st.metrics.days.length < 1825) st.metrics = seedMetrics();
  st.metrics.days = st.metrics.days.filter(d => d && typeof d.date === 'string').map(d => ({
    date: d.date,
    revenue: Number.isFinite(Number(d.revenue)) ? Number(d.revenue) : 0,
    chats: d.chats === null || d.chats === undefined ? null : Number(d.chats),
    bookings: Number.isFinite(Number(d.bookings)) ? Number(d.bookings) : 0,
    slaOk: d.slaOk === null || d.slaOk === undefined ? null : Number(d.slaOk),
    aiShare: d.aiShare === null || d.aiShare === undefined ? null : Number(d.aiShare)
  }));
  return st;
}
function loadDemoState() {
  const fresh = seed();
  try {
    const v2 = storage.get('state.v2', null);
    if (v2 && v2.schemaVersion === DEMO_SCHEMA_VERSION && isPlainObject(v2.state)) {
      return sanitizeDemoState(mergeWithSeed(v2.state, fresh));
    }
    const legacy = storage.get('state', null);
    if (isPlainObject(legacy)) {
      const migrated = sanitizeDemoState(mergeWithSeed(legacy, fresh));
      storage.set('state.v2', { schemaVersion: DEMO_SCHEMA_VERSION, savedAt: Date.now(), state: migrated });
      return migrated;
    }
    if (v2 && isPlainObject(v2.state)) return sanitizeDemoState(mergeWithSeed(v2.state, fresh));
  } catch { /* estado corrompido: volta para a seed */ }
  return fresh;
}
// Modo real nunca carrega o estado demo/sensível salvo no navegador.
export let state = API_MODE ? seed() : loadDemoState();

let saveTimer = null;
export function save() {
  // No modo real, dados de paciente/agenda não vão para o localStorage.
  if (API_MODE) return;
  clearTimeout(saveTimer);
  saveTimer = setTimeout(() => {
    sanitizeDemoState(state);
    storage.set('state.v2', { schemaVersion: DEMO_SCHEMA_VERSION, savedAt: Date.now(), state });
  }, 300);
}
export function commit(evt = 'state', data) {
  save();
  bus.emit(evt, data);
  if (evt !== 'state') bus.emit('state', data);
}
export function resetDemo() {
  if (API_MODE) return;
  storage.clearAll();
  state = seed();
  commit('reset');
}

/* ---------------- Mutations ---------------- */
export function addNotification(key, params, icon, target) {
  state.notifications.unshift({ id: uid(), key, params, ts: Date.now(), unread: true, icon, target });
  state.notifications = state.notifications.slice(0, 40);
  commit('notifications');
}
export function markAllRead() { state.notifications.forEach(n => n.unread = false); commit('notifications'); }
export function markRead(id) { const n = state.notifications.find(n => n.id === id); if (n) { n.unread = false; commit('notifications'); } }
export function clearNotifications() { state.notifications = []; commit('notifications'); }

export function addActivity(key, params, icon) {
  state.activity.unshift({ id: uid(), key, params, ts: Date.now(), icon });
  state.activity = state.activity.slice(0, 30);
  commit('activity');
}

export function getChat(id) { return state.chats.find(c => c.id === id); }

export function addMessage(chatId, msg) {
  const chat = getChat(chatId);
  if (!chat) return;
  chat.messages.push({ id: uid(), ts: Date.now(), ...msg });
  if (msg.sender === 'user') chat.unread = (chat.unread || 0) + 1;
  commit('chats', { chatId });
}

export function setChatMode(chatId, mode) {
  const chat = getChat(chatId);
  if (!chat) return;
  chat.mode = mode;
  if (mode === 'human' && chat.status !== 'needs') chat.status = 'human';
  if (mode === 'ai') chat.status = 'active';
  const q = state.queue.find(q => q.chatId === chatId);
  if (q && mode === 'ai' && q.status === 'needs') q.status = 'in_service';
  commit('chats', { chatId });
}

export function addAppointment(appt) {
  state.appointments.push({ id: uid(), source: 'manual', status: 'confirmed', duration: 45, patientId: null, ...appt });
  commit('appointments');
}
export function updateAppointment(id, patch) {
  const a = state.appointments.find(a => a.id === id);
  if (a) { Object.assign(a, patch); commit('appointments'); }
}
export function deleteAppointment(id) {
  state.appointments = state.appointments.filter(a => a.id !== id);
  commit('appointments');
}

export function moveLead(leadId, toStage, byAI = false) {
  let lead = null;
  for (const col of state.funnel) {
    const idx = col.items.findIndex(i => i.id === leadId);
    if (idx >= 0) { lead = col.items.splice(idx, 1)[0]; break; }
  }
  if (!lead) return null;
  const target = state.funnel.find(c => c.id === toStage);
  lead.ts = Date.now();
  target.items.unshift(lead);
  const chat = lead.chatId && getChat(lead.chatId);
  if (chat) chat.stage = toStage;
  commit('funnel', { lead, toStage, byAI });
  return lead;
}
export function addLead(stage, lead) {
  const col = state.funnel.find(c => c.id === stage);
  col.items.unshift({ id: uid(), ts: Date.now(), ...lead });
  commit('funnel');
}
export function deleteLead(leadId) {
  state.funnel.forEach(c => c.items = c.items.filter(i => i.id !== leadId));
  commit('funnel');
}

export function addIssue(issue) {
  state.issues.unshift({ id: uid(), createdAt: Date.now(), ...issue });
  commit('issues');
}
export function removeIssue(id) {
  state.issues = state.issues.filter(i => i.id !== id);
  commit('issues');
}

export function funnelTotal(stageIds) {
  return state.funnel.filter(c => !stageIds || stageIds.includes(c.id))
    .reduce((s, c) => s + c.items.reduce((a, i) => a + (i.value || 0), 0), 0);
}

export function todayAppointments() {
  return state.appointments.filter(a => a.date === dateKey(new Date()) && a.status !== 'cancelled')
    .sort((a, b) => a.time.localeCompare(b.time));
}

export function isOpenNow() {
  const d = new Date(), h = HOURS[d.getDay()];
  if (!h) return false;
  const mins = d.getHours() * 60 + d.getMinutes();
  const [oh, om] = h.open.split(':').map(Number), [ch, cm] = h.close.split(':').map(Number);
  return mins >= oh * 60 + om && mins < ch * 60 + cm;
}
