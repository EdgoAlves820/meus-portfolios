/* =====================================================================
   MeAtende AI — sophia.js
   Motor de respostas da Sophia (simulação de IA contextual) +\n   Agente Interno (gerente que lê os dados reais do estado).
   Base de conhecimento: versão 2.0 (01/12/2026) — Clínica Exemplo Teste.
   ===================================================================== */
import { t, getLang, L } from './i18n.js';
import { loc } from './content.js';
import { state, HOURS, SPECIALTIES, DOCTORS, addAppointment, moveLead, addLead, addNotification, addActivity, addIssue, addMessage, getChat, setChatMode, todayAppointments, funnelTotal, SLA_SECONDS } from './store.js';
import { money, dateKey, addDays, fmtDate, fmtDateNum, uid } from './utils.js';

/* ---------- Saudações humanizadas (tempo do dia) ---------- */
export function greetingKind(text) {
  const s = (text || '').toLowerCase();
  if (/\b(bom dia|good morning|buenos d[íi]as|bonjour|salut)\b/.test(s)) return 'goodMorning';
  if (/\b(boa tarde|good afternoon|buenas tardes|bon après|après-midi)\b/.test(s)) return 'goodAfternoon';
  if (/\b(boa noite|good night|buenas noches|bonne nuit|bonsoir|bon soir)\b/.test(s)) return 'goodEvening';
  return null;
}

/* Traduz uma resposta do catálogo R no idioma ativo (retraduz ao trocar idioma) */
export function sophiaText(key, params) {
  let s = R[key]?.[getLang()] || R[key]?.pt || key;
  if (params) for (const k in params) s = s.replaceAll('{' + k + '}', typeof params[k] === 'object' ? L(params[k]) : loc(params[k]));
  return s;
}
/* Texto de uma mensagem da Sophia guardada (retraduzível) */
export function sophiaMessageText(m) {
  if (m.ssrc === 'T') return t(m.skey, m.sparams);
  if (m.ssrc === 'R') return sophiaText(m.skey, m.sparams);
  return loc(m.text);
}

/* ---------- Respostas por idioma (base de conhecimento v2.0) ---------- */
const R = {
  greeting: {
    pt: 'Olá! Seja bem-vindo(a) à Clínica Exemplo Teste! 😊\nSou a Sophia, assistente virtual da nossa equipe. Como posso ajudar você hoje?',
    en: 'Hello! Welcome to Clínica Exemplo Teste! 😊\nI\'m Sophia, the virtual assistant of our team. How can I help you today?',
    es: '¡Hola! ¡Bienvenido(a) a la Clínica Exemplo Teste! 😊\nSoy Sophia, la asistente virtual de nuestro equipo. ¿Cómo puedo ayudarte hoy?',
    fr: 'Bonjour ! Bienvenue à la Clinique Exemplo Teste ! 😊\nJe suis Sophia, l\'assistante virtuelle de notre équipe. Comment puis-je vous aider aujourd\'hui ?'
  },
  goodMorning: {
    pt: 'Bom dia! 😊 Sou a Sophia, da Clínica Exemplo Teste. Posso te ajudar com informações, valores ou agendamento. Como começamos?',
    en: 'Good morning! 😊 I\'m Sophia, from Clínica Exemplo Teste. I can help with information, prices or booking. Where shall we start?',
    es: '¡Buenos días! 😊 Soy Sophia, de la Clínica Exemplo Teste. Puedo ayudarte con información, precios o agendamiento. ¿Por dónde empezamos?',
    fr: 'Bonjour ! 😊 Je suis Sophia, de la Clinique Exemplo Teste. Je peux vous aider sur les informations, les tarifs ou la réservation. On commence par où ?'
  },
  goodAfternoon: {
    pt: 'Boa tarde! 😊 Sou a Sophia, da Clínica Exemplo Teste. Posso te ajudar com informações, valores ou agendamento. Em que posso ajudar?',
    en: 'Good afternoon! 😊 I\'m Sophia, from Clínica Exemplo Teste. I can help with information, prices or booking. How can I help?',
    es: '¡Buenas tardes! 😊 Soy Sophia, de la Clínica Exemplo Teste. Puedo ayudarte con información, precios o agendamiento. ¿En qué te ayudo?',
    fr: 'Bon après-midi ! 😊 Je suis Sophia, de la Clinique Exemplo Teste. Je peux vous aider sur les informations, les tarifs ou la réservation. Comment puis-je aider ?'
  },
  goodEvening: {
    pt: 'Boa noite! 😊 Ainda estou aqui na Clínica Exemplo Teste. Posso te ajudar com informações ou deixar uma solicitação registrada para amanhã. Como posso ajudar?',
    en: 'Good evening! 😊 I\'m still here at Clínica Exemplo Teste. I can help with information or leave a request registered for tomorrow. How can I help?',
    es: '¡Buenas noches! 😊 Todavía estoy aquí en la Clínica Exemplo Teste. Puedo ayudarte con información o dejar una solicitud registrada para mañana. ¿En qué te ayudo?',
    fr: 'Bonsoir ! 😊 Je suis encore là à la Clinique Exemplo Teste. Je peux vous aider ou laisser une demande enregistrée pour demain. Comment puis-je aider ?'
  },
  isAI: {
    pt: 'Sim! Sou a Sophia, uma assistente virtual de inteligência artificial da clínica. Estou aqui para ajudar com informações, agendamentos e dúvidas administrativas.',
    en: 'Yes! I\'m Sophia, an artificial intelligence virtual assistant of the clinic. I\'m here to help with information, bookings and administrative questions.',
    es: '¡Sí! Soy Sophia, una asistente virtual de inteligencia artificial de la clínica. Estoy aquí para ayudarte con información, agendamientos y dudas administrativas.',
    fr: 'Oui ! Je suis Sophia, une assistante virtuelle d\'intelligence artificielle de la clinique. Je suis là pour vous aider sur les informations, les réservations et les questions administratives.'
  },
  hours: {
    pt: 'Atendemos de segunda a sexta das 07h às 16h30 e aos sábados das 08h às 13h. Domingos e feriados ficamos fechados. ⏰ Quer agendar dentro desses horários?',
    en: 'We\'re open Monday to Friday 7:00–16:30 and Saturdays 8:00–13:00. Sundays and holidays are closed. ⏰ Want to book within these hours?',
    es: 'Atendemos de lunes a viernes de 07:00 a 16:30 y los sábados de 08:00 a 13:00. Domingos y festivos cerrados. ⏰ ¿Agendamos dentro de esos horarios?',
    fr: 'Nous sommes ouverts du lundi au vendredi 7h00–16h30 et le samedi 8h00–13h00. Dimanches et jours fériés fermés. ⏰ On réserve sur ces horaires ?'
  },
  location: {
    pt: 'Estamos na Rua Exemplo de Teste, 123, Bairro Fictício, Cidade Teste/TS, em frente à Praça do Teste. 📍 Temos estacionamento rotativo na rua. Quer combinar sua visita?',
    en: 'We\'re at Rua Exemplo de Teste, 123, Bairro Fictício, Cidade Teste/TS, in front of Praça do Teste. 📍 Street parking available. Shall we schedule your visit?',
    es: 'Estamos en la Rua Exemplo de Teste, 123, Bairro Fictício, Cidade Teste/TS, frente a la Praça do Teste. 📍 Estacionamiento rotativo en la calle. ¿Coordinamos tu visita?',
    fr: 'Nous sommes au 123 Rua Exemplo de Teste, Bairro Fictício, Cidade Teste/TS, en face de la Praça do Teste. 📍 Parking rotatif dans la rue. On planifie votre visite ?'
  },
  services: {
    pt: 'Oferecemos: consulta inicial (30 min), retorno (20 min), avaliação (45 min) e procedimento (60 min). Qual deles você deseja? 😊',
    en: 'We offer: initial consultation (30 min), follow-up (20 min), evaluation (45 min) and procedure (60 min). Which one do you need? 😊',
    es: 'Ofrecemos: consulta inicial (30 min), retorno (20 min), evaluación (45 min) y procedimiento (60 min). ¿Cuál necesitas? 😊',
    fr: 'Nous proposons : consultation initiale (30 min), suivi (20 min), évaluation (45 min) et acte (60 min). Laquelle vous faut-il ? 😊'
  },
  values: {
    pt: 'Nossos valores: consulta inicial R$ 150 · retorno R$ 100 · avaliação R$ 200 · procedimento R$ 350. Qual serviço te interessa? 😊',
    en: 'Our prices: initial consultation R$ 150 · follow-up R$ 100 · evaluation R$ 200 · procedure R$ 350. Which service interests you? 😊',
    es: 'Nuestros precios: consulta inicial R$ 150 · retorno R$ 100 · evaluación R$ 200 · procedimiento R$ 350. ¿Qué servicio te interesa? 😊',
    fr: 'Nos tarifs : consultation initiale 150 R$ · suivi 100 R$ · évaluation 200 R$ · acte 350 R$. Quel service vous intéresse ? 😊'
  },
  payment: {
    pt: 'Aceitamos Pix (com 5% de desconto), cartão de débito, cartão de crédito em até 3 vezes sem juros e dinheiro. 💳 A nota fiscal é emitida no ato do pagamento, com envio por e-mail. Quer seguir?',
    en: 'We accept Pix (with 5% discount), debit card, credit card in up to 3 interest-free installments and cash. 💳 The invoice is issued at payment, sent by e-mail. Shall we proceed?',
    es: 'Aceptamos Pix (con 5% de descuento), tarjeta de débito, tarjeta de crédito hasta 3 cuotas sin intereses y dinero. 💳 La nota se emite al pago, por e-mail. ¿Seguimos?',
    fr: 'Nous acceptons Pix (avec 5% de remise), carte de débit, carte de crédit en 3 fois sans frais et espèces. 💳 La facture est émise au paiement, par e-mail. On continue ?'
  },
  insurance: {
    pt: 'Atualmente não trabalhamos com convênios. Nossos atendimentos são particulares. 😊',
    en: 'We currently do not work with health insurance plans. Our appointments are private. 😊',
    es: 'Actualmente no trabajamos con convénios. Nuestras citas son particulares. 😊',
    fr: 'Nous ne travaillons pas avec les mutuelles actuellement. Nos rendez-vous sont privés. 😊'
  },
  safety: {
    pt: 'Entendo sua preocupação! 😊\nPor aqui, não consigo avaliar sintomas ou orientar tratamentos. O ideal é que um profissional faça uma avaliação adequada.\nSe desejar, posso ajudar você a agendar uma consulta.',
    en: 'I understand your concern! 😊\nHere, I can\'t assess symptoms or guide treatments. The best is for a professional to do a proper evaluation.\nIf you\'d like, I can help you book a consultation.',
    es: '¡Entiendo tu preocupación! 😊\nPor aquí no puedo evaluar síntomas ni orientar tratamientos. Lo ideal es que un profesional haga una evaluación adecuada.\nSi quieres, puedo ayudarte a agendar una cita.',
    fr: 'Je comprends votre inquiétude ! 😊\nIci, je ne peux pas évaluer les symptômes ni guider les traitements. Le mieux est qu\'un professionnel fasse une évaluation adaptée.\nSi vous le souhaitez, je peux vous aider à réserver une consultation.'
  },
  emergency: {
    pt: '🚨 Pelo que você descreveu, isso pode ser uma emergência.\nProcure imediatamente um pronto-socorro ou ligue para o SAMU pelo 192. Se houver risco imediato, ligue 192 agora — não espere uma resposta pelo WhatsApp. 💚',
    en: '🚨 From what you described, this could be an emergency.\nGo to an emergency room immediately or call SAMU at 192. If there is immediate risk, call 192 now — do not wait for a WhatsApp reply. 💚',
    es: '🚨 Por lo que describes, esto puede ser una emergencia.\nBusca urgentemente un servicio de urgencias o llama al SAMU al 192. Si hay riesgo inmediato, llama al 192 ahora — no esperes respuesta por WhatsApp. 💚',
    fr: '🚨 D\'après votre description, cela peut être une urgence.\nRendez-vous immédiatement aux urgences ou appelez le SAMU au 192. En cas de risque immédiat, appelez le 192 maintenant — n\'attendez pas une réponse sur WhatsApp. 💚'
  },
  bookingAsk: {
    pt: 'Claro! Você gostaria de agendar uma consulta inicial, um retorno, uma avaliação ou um procedimento?',
    en: 'Sure! Would you like to book an initial consultation, a follow-up, an evaluation or a procedure?',
    es: '¡Claro! ¿Quieres agendar una consulta inicial, un retorno, una evaluación o un procedimiento?',
    fr: 'Bien sûr ! Souhaitez-vous réserver une consultation initiale, un suivi, une évaluation ou un acte ?'
  },
  slots: {
    pt: 'Encontrei estes horários livres: {slots}. O atendimento fica em {price}. É só me dizer qual prefere! ✅',
    en: 'I found these free slots: {slots}. The appointment is {price}. Just tell me which one you prefer! ✅',
    es: 'Encontré estos horarios libres: {slots}. La cita queda en {price}. ¡Dime cuál prefieres! ✅',
    fr: 'J\'ai trouvé ces créneaux libres : {slots}. La consultation est à {price}. Dites-moi lequel vous préférez ! ✅'
  },
  booked: {
    pt: 'Seu agendamento foi confirmado! 😊\n\n📅 Data: {date}\n⏰ Horário: {time}\n🩺 Atendimento: {type}\n👩‍⚕️ Profissional: {doctor}\n📍 Endereço: Rua Exemplo de Teste, 123, Bairro Fictício, Cidade Teste/TS\n\nPedimos que chegue com 10 minutos de antecedência.',
    en: 'Your appointment is confirmed! 😊\n\n📅 Date: {date}\n⏰ Time: {time}\n🩺 Service: {type}\n👩‍⚕️ Professional: {doctor}\n📍 Address: Rua Exemplo de Teste, 123, Bairro Fictício, Cidade Teste/TS\n\nPlease arrive 10 minutes early.',
    es: '¡Tu cita está confirmada! 😊\n\n📅 Fecha: {date}\n⏰ Horario: {time}\n🩺 Servicio: {type}\n👩‍⚕️ Profesional: {doctor}\n📍 Dirección: Rua Exemplo de Teste, 123, Bairro Fictício, Cidade Teste/TS\n\nTe pedimos que llegues 10 minutos antes.',
    fr: 'Votre rendez-vous est confirmé ! 😊\n\n📅 Date : {date}\n⏰ Heure : {time}\n🩺 Service : {type}\n👩‍⚕️ Professionnel : {doctor}\n📍 Adresse : 123 Rua Exemplo de Teste, Bairro Fictício, Cidade Teste/TS\n\nVeuillez arriver 10 minutes en avance.'
  },
  pending: {
    pt: 'Recebi sua solicitação de agendamento! 😊\nVou encaminhar para confirmação da disponibilidade com nossa equipe. Assim que houver confirmação, você recebe o retorno.',
    en: 'I received your booking request! 😊\nI\'ll forward it to our team to confirm availability. As soon as it\'s confirmed, you\'ll get a reply.',
    es: '¡Recibí tu solicitud de agendamiento! 😊\nLa enviaré a nuestro equipo para confirmar la disponibilidad. En cuanto se confirme, recibirás la respuesta.',
    fr: 'J\'ai reçu votre demande de réservation ! 😊\nJe l\'envoie à notre équipe pour confirmer la disponibilité. Dès la confirmation, vous recevrez une réponse.'
  },
  outOfHours: {
    pt: 'No momento, estamos fora do horário de atendimento.\nSua mensagem foi recebida e será encaminhada à nossa equipe no próximo expediente. 😊',
    en: 'We\'re currently outside business hours.\nYour message was received and will be forwarded to our team at the next opening. 😊',
    es: 'En este momento estamos fuera del horario de atención.\nTu mensaje fue recibido y será enviado a nuestro equipo en el próximo horario. 😊',
    fr: 'Nous sommes actuellement hors horaires d\'ouverture.\nVotre message a été reçu et sera transmis à notre équipe lors de la prochaine ouverture. 😊'
  },
  dontKnow: {
    pt: 'Para não passar uma informação incorreta, prefiro confirmar esse detalhe com nossa equipe. Vou encaminhar sua dúvida para o atendimento humano. 😊',
    en: 'To avoid giving incorrect information, I prefer to confirm this detail with our team. I\'ll forward your question to the human support. 😊',
    es: 'Para no dar una información incorrecta, prefiero confirmar este detalle con nuestro equipo. Enviaré tu duda al atención humana. 😊',
    fr: 'Pour ne pas donner une information incorrecte, je préfère confirmer ce détail avec notre équipe. Je transmets votre question au support humain. 😊'
  },
  closing: {
    pt: 'Foi um prazer ajudar você! 😊\nAgradecemos o contato com a Clínica Exemplo Teste. Estamos à disposição!',
    en: 'It was a pleasure helping you! 😊\nThank you for contacting Clínica Exemplo Teste. We\'re here for you!',
    es: '¡Fue un placer ayudarte! 😊\nGracias por contactar a la Clínica Exemplo Teste. ¡Estamos a tu disposición!',
    fr: 'C\'était un plaisir de vous aider ! 😊\nMerci d\'avoir contacté la Clinique Exemplo Teste. Nous sommes à votre écoute !'
  },
  transferInHours: {
    pt: 'Vou encaminhar seu atendimento para nossa equipe. 😊\nO prazo previsto de retorno é de até 15 minutos durante o horário de funcionamento.',
    en: 'I\'ll forward your support to our team. 😊\nThe expected reply time is up to 15 minutes during business hours.',
    es: 'Enviaré tu atención a nuestro equipo. 😊\nEl plazo previsto de respuesta es de hasta 15 minutos durante el horario de atención.',
    fr: 'Je transmets votre demande à notre équipe. 😊\nLe délai de réponse prévu est de 15 minutes maximum pendant les heures d\'ouverture.'
  },
  transferOffHours: {
    pt: 'Vou deixar sua solicitação registrada para nossa equipe.\nNosso atendimento humano retorna no próximo horário de funcionamento. 😊',
    en: 'I\'ll leave your request registered for our team.\nOur human support returns at the next business hours. 😊',
    es: 'Dejaré tu solicitud registrada para nuestro equipo.\nNuestro atención humana regresa en el próximo horario de atención. 😊',
    fr: 'Je laisse votre demande enregistrée pour notre équipe.\nNotre support humain reprend lors de la prochaine ouverture. 😊'
  },
  reschedule: {
    pt: 'Sim! Você pode solicitar a remarcação pelo WhatsApp com pelo menos 4 horas de antecedência, sujeita à disponibilidade de horários. 😊\nMe diga a nova data e horário que você prefere.',
    en: 'Yes! You can request a reschedule via WhatsApp with at least 4 hours in advance, subject to slot availability. 😊\nTell me the new date and time you prefer.',
    es: '¡Sí! Puedes solicitar la remarcación por WhatsApp con al menos 4 horas de anticipación, sujeto a disponibilidad. 😊\nDime la nueva fecha y horario que prefieres.',
    fr: 'Oui ! Vous pouvez demander une réorganisation par WhatsApp avec au moins 4 heures d\'anticipation, sous réserve de disponibilité. 😊\nDites-moi la nouvelle date et l\'heure que vous préférez.'
  },
  cancel: {
    pt: 'Claro, posso ajudar com o cancelamento. 😊\nMe informe seu nome completo e a data do atendimento para localizar o agendamento.',
    en: 'Of course, I can help with the cancellation. 😊\nTell me your full name and the appointment date so I can locate the booking.',
    es: 'Claro, puedo ayudarte con el cancelamiento. 😊\nDime tu nombre completo y la fecha de la cita para localizarla.',
    fr: 'Bien sûr, je peux vous aider pour le cancellation. 😊\nIndiquez-moi votre nom complet et la date du rendez-vous pour le localiser.'
  },
  faqParking: {
    pt: 'Temos estacionamento rotativo na rua. 🚗',
    en: 'We have street parking (rotative). 🚗',
    es: 'Tenemos estacionamiento rotativo en la calle. 🚗',
    fr: 'Nous avons un parking rotatif dans la rue. 🚗'
  },
  faqNote: {
    pt: 'Sim! A emissão da nota fiscal é realizada no ato do pagamento, com envio por e-mail. 📄',
    en: 'Yes! The invoice is issued at the time of payment, sent by e-mail. 📄',
    es: '¡Sí! La emisión de la nota se realiza al momento del pago, por e-mail. 📄',
    fr: 'Oui ! La facture est émise au moment du paiement, envoyée par e-mail. 📄'
  },
  faqAccompaniant: {
    pt: 'Sim. O acompanhante poderá aguardar na sala de espera. 👥',
    en: 'Yes. The companion can wait in the waiting room. 👥',
    es: 'Sí. El acompañante podrá esperar en la sala de espera. 👥',
    fr: 'Oui. L\'accompagnant peut attendre dans la salle d\'attente. 👥'
  },
  escalate: {
    pt: 'Entendi. Vou transferir você agora para nossa equipe humana com todo o histórico da conversa. Em instantes alguém assume — o prazo máximo é de 15 minutos durante o expediente. 🙏',
    en: 'Understood. I\'m transferring you now to our human team with the full chat history. Someone will take over shortly — within 15 minutes during business hours. 🙏',
    es: 'Entendido. Te transfiero ahora a nuestro equipo humano con todo el historial. Alguien asumirá en breve — máximo 15 minutos durante el horario. 🙏',
    fr: 'Compris. Je vous transfère à notre équipe humaine avec tout l\'historique. Quelqu\'un prend le relais sous 15 minutes maximum pendant les horaires d\'ouverture. 🙏'
  },
  thanks: {
    pt: 'Eu que agradeço! 😊 Agradecemos o contato com a Clínica Exemplo Teste. Conte comigo sempre que precisar!',
    en: 'Thank YOU! 😊 Thank you for contacting Clínica Exemplo Teste. Count on me anytime!',
    es: '¡Gracias a ti! 😊 Gracias por contactar a la Clínica Exemplo Teste. ¡Cuenta conmigo siempre!',
    fr: 'C\'est moi qui vous remercie ! 😊 Merci d\'avoir contacté la Clinique Exemplo Teste. Comptez sur moi à tout moment !'
  },
  fallback: {
    pt: 'Entendi! Para eu te ajudar da melhor forma: você quer agendar, saber valores ou tirar uma dúvida sobre a clínica? Posso resolver por aqui mesmo. 😊',
    en: 'Got it! To help you best: do you want to book, know prices or ask about the clinic? I can handle it right here. 😊',
    es: '¡Entendido! Para ayudarte mejor: ¿quieres agendar, saber precios o resolver una duda? Puedo con ello por aquí. 😊',
    fr: 'Compris ! Pour mieux vous aider : souhaitez-vous réserver, connaître les tarifs ou poser une question ? Je gère ici même. 😊'
  }
};

/* ---------- Detecção de intenção (base v2.0) ---------- */
const INTENT_RULES = [
  { intent: 'emergency', re: /emerg[eê]nc|dor no peito|desmai|sangram|infarto|avc|derrame|n[ãa]o consigo respirar|falta de ar|suic[ií]d|emergency|heart attack|stroke|can'?t breathe|chest pain|emergencia|infarto|no puedo respirar|urgence|crise cardiaque|je ne peux pas respirer/i },
  { intent: 'isAI', re: /voc[êe] (é|eh) (um|uma) (ia|inteligência artificial|bot|rob[oô])|você é humano|you (are|an?) (ai|bot|robot)|eres (un|una) (ia|bot|robot)|êtes-vous (un|une) (ia|bot|robot)|sou (ia|bot)/i },
  { intent: 'escalate', re: /urgent|dor (muito |muito )?forte|reclama|estorno|cobran|duplicad|humano|atendente|pessoa real|complaint|refund|overcharg|human|agent|queja|reembolso|plainte|remboursement|humain/i },
  { intent: 'reschedule', re: /remarcar|remarca|mudar (de |o )?(hor|data|dia)|alterar (o )?(hor|data|dia)|reschedule|change (the )?(time|date|appointment)|reagend|cambiar (de |la )?(hora|fecha)/i },
  { intent: 'cancel', re: /cancelar|cancelamento|cancelo|desmarcar|cancel|cancellation|anular|anular/i },
  { intent: 'insurance', re: /conv[êe]nio|plano de sa[úu]de|unimed|amil|bradesco|seguro|insurance|seguro m[ée]dico|assurance|mutuelle/i },
  { intent: 'payment', re: /pagar|pagamento|pix|cart[ãa]o|link de pag|pay|payment|card|pago|tarjeta|paiement|carte/i },
  { intent: 'price', re: /pre[çc]o|valor|quanto custa|quanto [ée]|custo|price|cost|how much|precio|cu[áa]nto|tarif|prix|combien/i },
  { intent: 'hours', re: /hor[áa]rio de func|que horas|abre|fecha(m|do)|funciona|atende (aos )?s[áa]b|domingo|open|clos(e|ing)|hours|atiende|cierra|ouvre|ferme|horaires/i },
  { intent: 'location', re: /endereço|onde fica|localiza|address|where|direcci[óo]n|d[óo]nde|adresse|o[ùu] (est|se)/i },
  { intent: 'faq', re: /estacionamento|nota fiscal|recibo|acompanhante|acompanhar/i },
  { intent: 'health', re: /dor|sintoma|rem[ée]dio|medicament|diagn[óo]st|doente|pain|symptom|medicine|diagnos|sick|dolor|s[íi]ntoma|medicamento|enfermo|douleur|sympt[ôo]me|m[ée]dicament|malade/i },
  /* Agendar: só palavras de ação — "consulta"/"horário" soltos não são agendamento */
  { intent: 'book', re: /agendar|marcar|marca(r|ção)|reservar|vaga|book|appoint|schedul|slot|cita|reserv|rendez|cr[eé]neau|agendamento/i },
  { intent: 'services', re: /especialidad|servi[çc]o|quais|que (atendimentos|servi[çc]os)|tem atendimento|specialt|service|which|servicio|qu[ée]|sp[ée]cialit|services|procedimento|avaliação|retorno|consulta inicial/i },
  { intent: 'greeting', re: /^(ol[áa]|oi|bom dia|boa tarde|boa noite|hey|hi|hello|good (morning|afternoon|evening)|hola|buenos|buenas|bonjour|bonsoir|salut)\b/i },
  { intent: 'thanks', re: /obrigad|valeu|thanks|thank you|gracias|merci/i }
];

export function detectIntent(text) {
  for (const r of INTENT_RULES) if (r.re.test(text)) return r.intent;
  return 'fallback';
}

/* ---------- Serviços da base de conhecimento v2.0 ---------- */
const SPEC_MAP = [
  { re: /consulta inicial|primeira consulta|novo atendimento|consulta nova/i, type: 't14', name: 'Consulta Inicial', doctor: 'd14', doctorName: 'Dra. Ana Exemplo', price: 150 },
  { re: /retorno|retomar|seguimento|consulta de retorno|follow-?up/i, type: 't15', name: 'Retorno', doctor: 'd14', doctorName: 'Dra. Ana Exemplo', price: 100 },
  { re: /avaliação|avaliar|estético|estética|avaliação estética/i, type: 't16', name: 'Avaliação', doctor: 'd15', doctorName: 'Dr. Bruno Teste', price: 200 },
  { re: /procedimento|proceder|intervenção|acte/i, type: 't17', name: 'Procedimento', doctor: 'd15', doctorName: 'Dr. Bruno Teste', price: 350 }
];

export function detectSpecialty(text) {
  for (const s of SPEC_MAP) if (s.re.test(text)) return s;
  return null;
}

/* ---------- Slots reais baseados na agenda ---------- */
export function availableSlots(dayOffset = 0, count = 3) {
  const slots = [];
  const now = new Date();
  const nowMin = now.getHours() * 60 + now.getMinutes();
  const todayKey = dateKey(now);
  const LEAD = 30; /* antecedência mínima (min) para agendar ainda hoje */
  for (let off = dayOffset; off < dayOffset + 14 && slots.length < count; off++) {
    const d = addDays(now, off);
    const dow = d.getDay();
    const h = HOURS[dow];
    if (!h) continue;
    const key = dateKey(d);
    const busy = new Set(state.appointments.filter(a => a.date === key && a.status !== 'cancelled').map(a => a.time));
    const start = parseInt(h.open) * 60 + parseInt(h.open.split(':')[1]);
    const end = parseInt(h.close) * 60 + parseInt(h.close.split(':')[1]);
    for (let m = start; m + 45 <= end && slots.length < count; m += 60) {
      /* Em tempo real: nunca oferecer horário que já passou (hoje) */
      if (key === todayKey && m < nowMin + LEAD) continue;
      const time = `${String(Math.floor(m / 60)).padStart(2, '0')}:${String(m % 60).padStart(2, '0')}`;
      if (!busy.has(time)) slots.push({ date: key, time, label: `${fmtDate(d, { day: '2-digit', month: '2-digit' })} ${time}` });
    }
  }
  return slots;
}

export function findChosenSlot(text) {
  const slots = availableSlots(0, 6);
  const byLabel = slots.find(s => text.includes(s.label));
  if (byLabel) return byLabel;
  const m = text.match(/(\d{1,2}):(\d{2})/) || text.match(/(\d{1,2})h(\d{2})?/i);
  if (m) {
    const time = `${String(m[1]).padStart(2, '0')}:${String(m[2] || '00')}`;
    const found = slots.find(s => s.time === time);
    if (found) return found;
  }
  if (/primeir|first|primer|premier/i.test(text)) return slots[0];
  if (/segund|second|deuxi/i.test(text)) return slots[1];
  return null;
}

/* ---------- Appointment do paciente no dia (para a saudação lembrar) ---------- */
function patientAppointmentToday(chat) {
  if (!chat) return null;
  return todayAppointments().find(a => a.patient === chat.name) || null;
}

/* =====================================================================
   FLUXO PRINCIPAL — responde como a Sophia e executa ações reais
   ===================================================================== */
export function sophiaRespond(chat, userText, opts = {}) {
  const intent = detectIntent(userText);
  chat.intent = intentLabel(intent);
  const result = { text: '', intent, actions: [] };

  /* Memória de contexto: evita repetir informação já dada */
  chat.bookingFlow ||= {};
  chat.memory ||= { topics: {}, fallback: 0, greeted: false, greetedAt: 0 };
  const flow = chat.bookingFlow, mem = chat.memory;
  const detected = detectSpecialty(userText);
  if (detected) flow.spec = detected;
  const spec = detected || flow.spec || SPEC_MAP[0];

  const sayR = (key, params) => { result.ssrc = 'R'; result.skey = key; result.sparams = params; result.text = sophiaText(key, params); return result.text; };
  const sayT = (key, params) => { result.ssrc = 'T'; result.skey = key; result.sparams = params; result.text = t(key, params); return result.text; };
  const fmtH = h => h ? `${h.open}–${h.close}` : t('hours.closed');
  const hoursStr = `${t('hours.weekdays')} ${fmtH(HOURS[1])} · ${t('hours.sat')} ${fmtH(HOURS[6])} · ${t('hours.sun')} ${fmtH(HOURS[0])}`;

  /* Escolha de horário → cria agendamento de verdade */
  const chosen = findChosenSlot(userText);
  if (flow.step === 'await_slot' && chosen) {
    const s = flow.spec || spec;
    sayR('booked', { type: s.name, doctor: s.doctorName, date: fmtDateNum(new Date(chosen.date + 'T12:00:00')), time: chosen.time, price: { __m: s.price } });
    result.actions.push('booking');
    result.booking = { type: s.name, time: chosen.time, doctor: s.doctorName, value: s.price, date: chosen.date };
    flow.step = null; mem.fallback = 0;
    if (!opts.noSideEffects) {
      addAppointment({ date: chosen.date, time: chosen.time, patient: chat.name, doctor: s.doctor, type: s.type, duration: 45, source: 'sophia' });
      let lead = state.funnel.flatMap(c => c.items).find(i => i.chatId === chat.id);
      if (lead) moveLead(lead.id, 'scheduled', true);
      else addLead('scheduled', { name: chat.name, value: s.price, desc: `${s.name} — ${chosen.time}`, chatId: chat.id });
      addNotification('ev.booked', { type: s.name, name: chat.name, time: chosen.time }, 'calendar', { page: 'whatsapp', chatId: chat.id });
      addActivity('ev.booked', { type: s.name, name: chat.name, time: chosen.time }, 'calendar');
      chat.stage = 'scheduled';
    }
    return result;
  }

  const handoff = (reason, keepText) => {
    if (!keepText) sayT('sophia.wait');
    result.actions.push('escalate');
    if (!opts.noSideEffects) {
      setChatMode(chat.id, 'human');
      chat.status = 'needs';
      const q = state.queue.find(q => q.chatId === chat.id);
      if (q) { q.status = 'needs'; q.priority = 'high'; }
      if (!state.issues.find(i => i.chatId === chat.id)) {
        addIssue({ chatId: chat.id, name: chat.name, reason, suggested: t('sophia.wait'), confidence: 35 });
        addNotification('ev.escalated', { name: chat.name }, 'alert', { page: 'needs', chatId: chat.id });
        addActivity('ev.escalated', { name: chat.name }, 'alert');
      }
    }
  };

  if (intent !== 'fallback') mem.fallback = 0;

  switch (intent) {
    case 'emergency':
      handoff('Emergência detectada — paciente orientado a ligar 192 (SAMU).', true);
      sayR('emergency');
      break;
    case 'greeting': {
      /* Humanizado: responde à saudação do momento, como uma pessoa */
      const greeting = greetingKind(userText);
      /* Re-cumprimenta se a última saudação foi há mais de 4h */
      const RE_GREET_MS = 4 * 3600 * 1000;
      const canReGreet = !mem.greeted || (Date.now() - mem.greetedAt) > RE_GREET_MS;
      if (!canReGreet) {
        sayT('sophia.already.greeting');
      } else {
        const appt = patientAppointmentToday(chat);
        if (appt) {
          /* Lembra o paciente da consulta do dia de forma natural */
          const type = state.apptTypes.find(x => x.id === appt.type);
          const prof = DOCTOR_NAME(appt.doctor);
          sayR(greeting || 'greeting');
          mem.greeted = true; mem.greetedAt = Date.now();
          result.text += `\n\nAproveito para lembrar: você tem consulta hoje às ${appt.time}${type ? ' (' + loc(type.name) + ')' : ''}${prof ? ' com ' + prof : ''}. Quer confirmar ou remarcar?`;
        } else {
          sayR(greeting || 'greeting');
          mem.greeted = true; mem.greetedAt = Date.now();
        }
      }
      break;
    }
    case 'isAI':
      sayR('isAI');
      break;
    case 'services':
      if (mem.topics.services) sayT('sophia.already.specialties');
      else { sayR('services'); mem.topics.services = true; }
      break;
    case 'health':
      sayR('safety'); flow.step = 'await_slot'; flow.spec = spec; result.slots = availableSlots(0, 3); break;
    case 'price':
      if (mem.topics.price) sayT('sophia.already.price', { min: { __m: 150 } });
      else { sayR('values'); mem.topics.price = true; }
      if (state.settings.playbook.pb2) { flow.step = 'await_slot'; flow.spec = spec; result.slots = availableSlots(0, 3); }
      break;
    case 'hours':
      if (mem.topics.hours) sayT('sophia.already.hours', { hours: hoursStr }); else { sayR('hours'); mem.topics.hours = true; }
      break;
    case 'location':
      if (mem.topics.location) sayT('sophia.already.location', { addr: loc(state.settings.profile.address) }); else { sayR('location'); mem.topics.location = true; }
      break;
    case 'faq': {
      if (/estacionamento|parking/i.test(userText)) sayR('faqParking');
      else if (/nota fiscal|recibo|invoice|factura/i.test(userText)) sayR('faqNote');
      else if (/acompanhante|companion|accompagnant/i.test(userText)) sayR('faqAccompaniant');
      else sayR('dontKnow');
      break;
    }
    case 'insurance': sayR('insurance'); break;
    case 'payment': sayR('payment'); break;
    case 'reschedule': sayR('reschedule'); flow.step = 'await_slot'; flow.spec = spec; result.slots = availableSlots(0, 3); break;
    case 'cancel': sayR('cancel'); break;
    case 'thanks': sayR('thanks'); break;
    case 'escalate':
      /* Sophia permanece trabalhando mesmo fora do horário normal quando ativa */
      sayR('transferInHours');
      handoff(`Pedido/assunto sensível detectado: "${userText.slice(0, 90)}"`);
      break;
    case 'book': {
      flow.step = 'await_slot'; flow.spec = spec;
      const slots = availableSlots(0, 3);
      result.slots = slots;
      if (slots.length) sayR('slots', { slots: slots.map(s => s.label).join(' · '), price: { __m: spec.price } });
      else sayR('pending');
      result.actions.push('offer_slots');
      if (!opts.noSideEffects && !state.funnel.flatMap(c => c.items).find(i => i.chatId === chat.id)) {
        addLead('lead', { name: chat.name, value: spec.price, desc: `Interesse em ${spec.name}`, chatId: chat.id });
        addActivity('ev.lead', { name: chat.name, type: spec.name }, 'users');
      }
      break;
    }
    default:
      mem.fallback += 1;
      if (mem.fallback >= 2) handoff(`IA não compreendeu após ${mem.fallback} tentativas: "${userText.slice(0, 90)}"`);
      else sayT('sophia.clarify');
  }
  return result;
}

/* Nome do profissional por ID (para mensagens) */
function DOCTOR_NAME(id) {
  const d = DOCTORS.find(x => x.id === id);
  return d ? d.name : null;
}

function intentLabel(intent) {
  const map = {
    greeting: 'Saudação', isAI: 'Identificação', services: 'Serviços', health: 'Sintomas (sem diagnóstico)',
    price: 'Valores', hours: 'Horários', location: 'Localização', insurance: 'Convênios',
    payment: 'Pagamento', faq: 'Dúvidas frequentes', reschedule: 'Remarcação', cancel: 'Cancelamento',
    escalate: 'Escalonamento', book: 'Agendamento', thanks: 'Agradecimento', emergency: 'Emergência', fallback: 'Geral'
  };
  return map[intent] || 'Geral';
}

/* Envia resposta com efeito de digitação; retorna Promise */
export function sophiaReplyToChat(chatId, userText, delay = 1100) {
  return new Promise(resolve => {
    const chat = getChat(chatId);
    if (!chat) return resolve(null);
    setTimeout(() => {
      const res = sophiaRespond(chat, userText);
      addMessage(chatId, { sender: 'sophia', text: res.text, ssrc: res.ssrc, skey: res.skey, sparams: res.sparams, kind: res.booking ? 'booking' : undefined, data: res.booking });
      resolve(res);
    }, delay);
  });
}

/* =====================================================================
   AGENTE INTERNO — o "gerente" que responde com dados do estado
   ===================================================================== */
export function internalAgentAnswer(query) {
  const q = String(query || '').toLowerCase();
  const lang = getLang();
  const demo = !(typeof window !== 'undefined' && window.MEATENDE_CONFIG?.mode === 'api');
  const L = (pt, en, es, fr) => ({ pt, en, es, fr }[lang]);
  const finite = v => v !== null && v !== undefined && Number.isFinite(Number(v));
  const days = Array.isArray(state.metrics?.days) ? state.metrics.days : [];
  const today = todayAppointments();
  const typePrice = a => Number(state.apptTypes.find(x => x.id === a.type)?.price) || 0;
  const revenueToday = today.reduce((s, a) => s + typePrice(a), 0);
  const last30 = days.slice(-30), last7 = days.slice(-7);
  const monthRevenue = last30.reduce((s, d) => s + (finite(d.revenue) ? Number(d.revenue) : 0), 0);
  const chats7Vals = last7.map(d => finite(d.chats) ? Number(d.chats) : null).filter(v => v !== null);
  const chats7 = chats7Vals.length ? chats7Vals.reduce((s, v) => s + v, 0) : null;
  const books7 = last7.reduce((s, d) => s + (finite(d.bookings) ? Number(d.bookings) : 0), 0);
  const conv = chats7 ? Math.round(books7 / chats7 * 100) : null;
  // Ticket médio real: receita concluída / agendamentos concluídos (30d).
  const cutoff = dateKey(addDays(new Date(), -29));
  const done30 = state.appointments.filter(a => a.status === 'done' && a.date >= cutoff);
  const doneRevenue = demo ? monthRevenue : done30.reduce((s, a) => s + typePrice(a), 0);
  const ticket = done30.length ? Math.round(doneRevenue / done30.length) : null;
  const waiting = state.queue.filter(x => x.status === 'waiting').length;
  const breached = state.queue.filter(x => x.seconds < 0).length;
  const needs = state.issues.length;
  const pipeline = funnelTotal(['lead', 'qualified', 'scheduled', 'confirmed']);
  const won = funnelTotal(['done']);
  const pending = state.appointments.filter(a => a.status === 'pending').length;
  const notMeasured = L('não medido', 'not measured', 'no medido', 'non mesuré');
  const notSynced = L('não sincroniza no modo real', 'not synced in real mode', 'no se sincroniza en modo real', 'non synchronisé en mode réel');

  if (/faturamento|receita|vendas|revenue|sales|ingresos|revenu|ventes|dinheiro|ticket/.test(q)) {
    if (!demo && !days.length) return L(
      `📊 Receita: ${notMeasured} para o seu perfil ou sem dados no período. Hoje há ${today.length} agendamento(s) na agenda.`,
      `📊 Revenue: ${notMeasured} for your role or no data in the period. Today there are ${today.length} appointment(s).`,
      `📊 Ingresos: ${notMeasured} para tu perfil o sin datos. Hoy hay ${today.length} cita(s).`,
      `📊 Revenus : ${notMeasured} pour votre profil ou aucune donnée. Aujourd’hui : ${today.length} RDV.`);
    return L(
      `📊 ${demo ? 'Faturamento estimado (demo)' : 'Receita realizada (concluídas, 30 dias)'}: ${money(demo ? monthRevenue : doneRevenue)}. Hoje: ${today.length} consulta(s), ${money(revenueToday)} previstos. Pipeline aberto: ${money(pipeline)}; ganho: ${money(won)}; pendentes de confirmação: ${pending}. Ticket médio: ${ticket === null ? '— (' + notMeasured + ')' : money(ticket)}.`,
      `📊 ${demo ? 'Estimated revenue (demo)' : 'Realized revenue (completed, 30 days)'}: ${money(demo ? monthRevenue : doneRevenue)}. Today: ${today.length} appointment(s), ${money(revenueToday)} expected. Open pipeline: ${money(pipeline)}; won: ${money(won)}; pending confirmation: ${pending}. Average ticket: ${ticket === null ? '— (' + notMeasured + ')' : money(ticket)}.`,
      `📊 ${demo ? 'Ingresos estimados (demo)' : 'Ingresos realizados (completadas, 30 días)'}: ${money(demo ? monthRevenue : doneRevenue)}. Hoy: ${today.length} cita(s), ${money(revenueToday)} previstos. Pipeline abierto: ${money(pipeline)}; ganado: ${money(won)}; pendientes: ${pending}. Ticket medio: ${ticket === null ? '— (' + notMeasured + ')' : money(ticket)}.`,
      `📊 ${demo ? 'Revenu estimé (démo)' : 'Revenus réalisés (terminés, 30 jours)'} : ${money(demo ? monthRevenue : doneRevenue)}. Aujourd’hui : ${today.length} RDV, ${money(revenueToday)} prévus. Pipeline ouvert : ${money(pipeline)} ; gagné : ${money(won)} ; en attente : ${pending}. Panier moyen : ${ticket === null ? '— (' + notMeasured + ')' : money(ticket)}.`);
  }
  if (/convers|taxa|desempenho|conversion|rate|performance|conversi|taux/.test(q)) {
    if (conv === null) return L(
      `🎯 Conversão: ${notMeasured} sem integração de mensagens (conversas não são contadas). Agendamentos nos últimos 7 dias: ${books7}. Resolvido sem humano e tempo de resposta: ${notMeasured}.`,
      `🎯 Conversion: ${notMeasured} without a messaging integration (chats are not counted). Bookings in the last 7 days: ${books7}. Solved-without-human and response time: ${notMeasured}.`,
      `🎯 Conversión: ${notMeasured} sin integración de mensajes. Citas en 7 días: ${books7}. Resuelto sin humano y respuesta: ${notMeasured}.`,
      `🎯 Conversion : ${notMeasured} sans intégration de messagerie. RDV sur 7 jours : ${books7}. Résolu sans humain et délai : ${notMeasured}.`);
    return L(
      `🎯 Conversão de leads em agendamentos nos últimos 7 dias: ${conv}% (${books7} de ${chats7} conversas)${demo ? ' (demo)' : ''}. ${demo ? `Sophia resolveu ${state.counters.solvedPct}% sozinha, 1ª resposta média de ${state.counters.avgResponse}s.` : `Resolvido sem humano: ${notMeasured}.`} Pendências: ${needs}.`,
      `🎯 Lead-to-booking conversion (last 7 days): ${conv}% (${books7} of ${chats7} chats)${demo ? ' (demo)' : ''}. ${demo ? `Sophia handled ${state.counters.solvedPct}% alone, avg first response ${state.counters.avgResponse}s.` : `Solved without human: ${notMeasured}.`} Pending: ${needs}.`,
      `🎯 Conversión (7 días): ${conv}% (${books7} de ${chats7} chats)${demo ? ' (demo)' : ''}. ${demo ? `Sophia resolvió ${state.counters.solvedPct}% sola, respuesta media ${state.counters.avgResponse}s.` : `Resuelto sin humano: ${notMeasured}.`} Pendientes: ${needs}.`,
      `🎯 Conversion (7 jours) : ${conv}% (${books7} sur ${chats7})${demo ? ' (démo)' : ''}. ${demo ? `Sophia a géré ${state.counters.solvedPct}% seule, réponse moyenne ${state.counters.avgResponse}s.` : `Résolu sans humain : ${notMeasured}.`} En attente : ${needs}.`);
  }
  if (/fila|espera|queue|waiting|cola|file|attente|sla/.test(q)) {
    if (!demo) return L(
      `⏱️ Fila/SLA: ${notSynced} (sem integração de mensagens), então não há espera medida. O que dá para ver na agenda: ${pending} agendamento(s) pendente(s) de confirmação.`,
      `⏱️ Queue/SLA: ${notSynced} (no messaging integration), so no wait is measured. From the schedule: ${pending} appointment(s) pending confirmation.`,
      `⏱️ Cola/SLA: ${notSynced} (sin integración de mensajes); no hay espera medida. En agenda: ${pending} cita(s) pendiente(s).`,
      `⏱️ File/SLA : ${notSynced} (sans messagerie), aucune attente mesurée. Planning : ${pending} RDV en attente.`);
    const worst = [...state.queue].sort((a, b) => a.seconds - b.seconds)[0];
    return L(
      `⏱️ Fila agora (demo): ${state.queue.length} contatos, ${waiting} aguardando primeira resposta e ${breached} com SLA estourado (>15 min). Caso mais crítico: ${worst ? worst.name + ' (' + Math.max(0, Math.round((SLA_SECONDS - worst.seconds) / 60)) + ' min de espera)' : '—'}. ${needs} item(ns) em "Precisa de você".`,
      `⏱️ Queue now (demo): ${state.queue.length} contacts, ${waiting} awaiting first reply, ${breached} breached (>15 min). Most critical: ${worst ? worst.name : '—'}. ${needs} item(s) in "Needs you".`,
      `⏱️ Cola ahora (demo): ${state.queue.length} contactos, ${waiting} esperando respuesta, ${breached} fuera de SLA. Más crítico: ${worst ? worst.name : '—'}. ${needs} elemento(s) en "Requiere de ti".`,
      `⏱️ File (démo) : ${state.queue.length} contacts, ${waiting} en attente, ${breached} hors SLA. Plus critique : ${worst ? worst.name : '—'}. ${needs} point(s) en attente.`);
  }
  if (/m[ée]dico|doutor|profissional|agenda|hor[áa]rio|livre|doctor|schedule|free|dispo/.test(q)) {
    const perDoctor = DOCTORS.filter(d => d.active !== false).map(d => {
      const n = today.filter(a => a.doctor === d.id).length;
      return `${d.name}: ${n}`;
    }).join(' · ');
    const slots = availableSlots(1, 5).length;
    return L(
      `🗓️ Hoje: ${today.length} consulta(s) (${today.filter(a => a.status === 'confirmed').length} confirmadas, ${today.filter(a => a.status === 'pending').length} pendentes). ${perDoctor || 'Sem profissionais ativos cadastrados.'} Amanhã há ${slots}+ horário(s) livre(s) na grade configurada.`,
      `🗓️ Today: ${today.length} appointment(s) (${today.filter(a => a.status === 'confirmed').length} confirmed, ${today.filter(a => a.status === 'pending').length} pending). ${perDoctor || 'No active professionals registered.'} Tomorrow has ${slots}+ free slot(s) in the configured grid.`,
      `🗓️ Hoy: ${today.length} cita(s) (${today.filter(a => a.status === 'confirmed').length} confirmadas, ${today.filter(a => a.status === 'pending').length} pendientes). ${perDoctor || 'Sin profesionales activos.'} Mañana hay ${slots}+ hueco(s) libre(s).`,
      `🗓️ Aujourd’hui : ${today.length} RDV (${today.filter(a => a.status === 'confirmed').length} confirmés, ${today.filter(a => a.status === 'pending').length} en attente). ${perDoctor || 'Aucun praticien actif.'} Demain : ${slots}+ créneau(x) libre(s).`);
  }
  if (/perd|perda|lost|gargalo|pierdo|perds|probl|problem/.test(q)) {
    if (!demo) {
      const lostCol = state.funnel.find(c => c.id === 'lost') || { items: [] };
      const lostVal = lostCol.items.reduce((sum, i) => sum + (Number(i.value) || 0), 0);
      return L(
        `🔎 Leads perdidos registrados: ${lostCol.items.length} (${money(lostVal)}). Agenda: ${pending} pendente(s) de confirmação e ${state.appointments.filter(a => a.status === 'cancelled').length} cancelado(s) no total carregado.`,
        `🔎 Recorded lost leads: ${lostCol.items.length} (${money(lostVal)}). Schedule: ${pending} pending confirmation and ${state.appointments.filter(a => a.status === 'cancelled').length} cancelled in the loaded data.`,
        `🔎 Leads perdidos registrados: ${lostCol.items.length} (${money(lostVal)}). Agenda: ${pending} pendiente(s) y ${state.appointments.filter(a => a.status === 'cancelled').length} cancelada(s).`,
        `🔎 Leads perdus enregistrés : ${lostCol.items.length} (${money(lostVal)}). Planning : ${pending} en attente et ${state.appointments.filter(a => a.status === 'cancelled').length} annulé(s).`);
    }
    const lost = state.funnel.find(c => c.id === 'lost') || { items: [] };
    const lostValue = lost.items.reduce((s, i) => s + (i.value || 0), 0);
    return L(
      `🔎 Na demo: ${lost.items.length} lead(s) perdido(s) (${money(lostValue)}), ${needs} escalonamento(s) sem resposta e leads sem follow-up após 48h são os gargalos simulados.`,
      `🔎 In the demo: ${lost.items.length} lost lead(s) (${money(lostValue)}), ${needs} unanswered escalation(s) and leads without 48h follow-up are the simulated bottlenecks.`,
      `🔎 En la demo: ${lost.items.length} lead(s) perdido(s) (${money(lostValue)}), ${needs} escalado(s) sin respuesta y leads sin seguimiento son los cuellos simulados.`,
      `🔎 Dans la démo : ${lost.items.length} lead(s) perdu(s) (${money(lostValue)}), ${needs} escalade(s) sans réponse et leads sans relance sont les goulots simulés.`);
  }
  if (/resumo|hoje|today|summary|resumen|r[ée]sum[ée]|dia/.test(q)) {
    return L(
      `☀️ Resumo${demo ? ' (demo)' : ''}: ${today.length} consulta(s) hoje (${money(revenueToday)} previstos), ${pending} pendente(s) de confirmação no total, conversão semanal ${conv === null ? '— (' + notMeasured + ')' : conv + '%'}. Piloto automático: ${state.autopilotKnown === false ? '—' : state.autopilot ? 'ligado' : 'desligado'}${demo ? '' : ' (mensagens em sandbox)'}.`,
      `☀️ Summary${demo ? ' (demo)' : ''}: ${today.length} appointment(s) today (${money(revenueToday)} expected), ${pending} pending confirmation overall, weekly conversion ${conv === null ? '— (' + notMeasured + ')' : conv + '%'}. Autopilot: ${state.autopilotKnown === false ? '—' : state.autopilot ? 'on' : 'off'}${demo ? '' : ' (messaging in sandbox)'}.`,
      `☀️ Resumen${demo ? ' (demo)' : ''}: ${today.length} cita(s) hoy (${money(revenueToday)} previstos), ${pending} pendiente(s), conversión semanal ${conv === null ? '— (' + notMeasured + ')' : conv + '%'}. Piloto automático: ${state.autopilotKnown === false ? '—' : state.autopilot ? 'activado' : 'desactivado'}${demo ? '' : ' (mensajes en sandbox)'}.`,
      `☀️ Résumé${demo ? ' (démo)' : ''} : ${today.length} RDV aujourd’hui (${money(revenueToday)} prévus), ${pending} en attente, conversion hebdo ${conv === null ? '— (' + notMeasured + ')' : conv + '%'}. Pilote auto : ${state.autopilotKnown === false ? '—' : state.autopilot ? 'activé' : 'désactivé'}${demo ? '' : ' (messagerie en sandbox)'}.`);
  }
  return L(
    `Posso resumir apenas os dados disponíveis${demo ? ' da demo' : ''}: hoje ${today.length} consulta(s) (${money(revenueToday)} previstos), ${pending} pendente(s), conversão semanal ${conv === null ? '— (' + notMeasured + ')' : conv + '%'}, pipeline ${money(pipeline)}. Pergunte por faturamento, conversão, fila, agenda ou perdas.`,
    `I can only summarize available data${demo ? ' from the demo' : ''}: today ${today.length} appointment(s) (${money(revenueToday)} expected), ${pending} pending, weekly conversion ${conv === null ? '— (' + notMeasured + ')' : conv + '%'}, pipeline ${money(pipeline)}. Ask about revenue, conversion, queue, schedule or losses.`,
    `Solo resumo los datos disponibles${demo ? ' de la demo' : ''}: hoy ${today.length} cita(s) (${money(revenueToday)} previstos), ${pending} pendiente(s), conversión ${conv === null ? '— (' + notMeasured + ')' : conv + '%'}, pipeline ${money(pipeline)}. Pregunta por ingresos, conversión, cola, agenda o pérdidas.`,
    `Je résume uniquement les données disponibles${demo ? ' de la démo' : ''} : aujourd’hui ${today.length} RDV (${money(revenueToday)} prévus), ${pending} en attente, conversion ${conv === null ? '— (' + notMeasured + ')' : conv + '%'}, pipeline ${money(pipeline)}. Demandez revenus, conversion, file, planning ou pertes.`);
}
