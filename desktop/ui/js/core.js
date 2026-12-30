// Cuota para PC · lógica compartida (fechas, cobros, estudio, ahorro).
// Mismo formato de datos que la app de iPhone para poder pasar respaldos en los dos sentidos.

export const DAY = 86_400_000;

// ---------- Fechas ----------
export function iso(d) {
  // iOS lee fechas ISO 8601 sin milisegundos.
  return new Date(d).toISOString().replace(/\.\d{3}Z$/, 'Z');
}
export function parse(v) {
  if (v instanceof Date) return v;
  if (v == null || v === '') return null;
  const d = new Date(v);
  return isNaN(d) ? null : d;
}
export function sod(d) { const x = new Date(d); x.setHours(0, 0, 0, 0); return x; }
export function addDays(d, n) { const x = new Date(d); x.setDate(x.getDate() + n); return x; }
export function daysInMonth(y, m) { return new Date(y, m + 1, 0).getDate(); }
export function addMonths(d, n) {
  const x = new Date(d);
  const day = x.getDate();
  const t = new Date(x.getFullYear(), x.getMonth() + n, 1, x.getHours(), x.getMinutes());
  t.setDate(Math.min(day, daysInMonth(t.getFullYear(), t.getMonth())));
  return t;
}
export function addYears(d, n) { return addMonths(d, n * 12); }
export function sameDay(a, b) { return sod(a).getTime() === sod(b).getTime(); }
export function daysUntil(date, from = new Date()) { return Math.round((sod(date) - sod(from)) / DAY); }
export function dayKey(d) {
  const x = new Date(d);
  return `${x.getFullYear()}-${String(x.getMonth() + 1).padStart(2, '0')}-${String(x.getDate()).padStart(2, '0')}`;
}
export function fromKey(k) { const [y, m, d] = k.split('-').map(Number); return new Date(y, m - 1, d); }
export function monthStart(d) { const x = new Date(d); return new Date(x.getFullYear(), x.getMonth(), 1); }
export function weekStart(d) { const x = sod(d); const wd = (x.getDay() + 6) % 7; return addDays(x, -wd); } // lunes
export function yearStart(d) { return new Date(new Date(d).getFullYear(), 0, 1); }
export function sameMonth(a, b) { a = new Date(a); b = new Date(b); return a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth(); }
export function uuid() {
  if (globalThis.crypto?.randomUUID) return crypto.randomUUID().toUpperCase();
  return 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replace(/[xy]/g, c => {
    const r = Math.random() * 16 | 0; return (c === 'x' ? r : (r & 3 | 8)).toString(16);
  }).toUpperCase();
}

// ---------- Catálogos (mismos valores que iOS) ----------
export const CATEGORIES = {
  streaming: ['Streaming', '#E5484D'], music: ['Música', '#30A46C'], gaming: ['Videojuegos', '#6E56CF'],
  software: ['Software', '#0091FF'], ai: ['Inteligencia artificial', '#D6409F'], cloud: ['Nube y almacenamiento', '#05A2C2'],
  news: ['Noticias y lectura', '#F76808'], fitness: ['Gimnasio y deporte', '#E54D2E'], education: ['Educación', '#3E63DD'],
  home: ['Hogar', '#AD7F58'], utilities: ['Servicios (luz, agua, gas)', '#F5D90A'], phone: ['Telefonía e internet', '#12A594'],
  transport: ['Transporte', '#5B5BD6'], food: ['Comida y delivery', '#FFB224'], shopping: ['Compras', '#E93D82'],
  finance: ['Finanzas', '#29A383'], insurance: ['Seguros', '#8E4EC6'], health: ['Salud', '#DC3E42'], other: ['Otros', '#8B8D98'],
};
export const KINDS = { subscription: 'Suscripción', bill: 'Recibo del hogar', oneTime: 'Gasto único' };
export const STATUS = { active: 'Activa', paused: 'En pausa', cancelled: 'Cancelada' };
export const USAGE = { unknown: 'Sin evaluar', high: 'La uso mucho', medium: 'A veces', low: 'Casi no la uso' };
export const METHODS = {
  credit: 'Tarjeta de crédito', debit: 'Tarjeta de débito', paypal: 'PayPal', applePay: 'Apple Pay',
  mercadoPago: 'Mercado Pago', transfer: 'Transferencia', cash: 'Efectivo', storeCredit: 'Saldo / tarjeta de regalo', other: 'Otro',
};
export const PRESETS = [
  ['weekly', 'Semanal', 'week', 1], ['biweekly', 'Cada 2 semanas', 'week', 2], ['monthly', 'Mensual', 'month', 1],
  ['bimonthly', 'Bimestral', 'month', 2], ['quarterly', 'Trimestral', 'month', 3], ['semiannual', 'Semestral', 'month', 6],
  ['yearly', 'Anual', 'year', 1],
];
const UNIT_LABEL = { day: ['día', 'días'], week: ['semana', 'semanas'], month: ['mes', 'meses'], year: ['año', 'años'] };
export const CHANNELS = { whatsapp: 'WhatsApp', messenger: 'Messenger', instagram: 'Instagram' };
export const TATTOO_SIZES = ['Chico 5 cm', 'Mediano 10 cm', 'Grande 20 cm']; // raw 0, 1, 2 como en iOS
export const TATTOO_STYLES = ['Línea fina', 'Lettering', 'Blackwork', 'Realismo', 'Tradicional', 'Neotradicional', 'Acuarela', 'Geométrico', 'Puntillismo', 'Otro'];
export const STAGES = [
  ['quote', 'Cotización'], ['deposit', 'Anticipo'], ['progress', 'En proceso'], ['ready', 'Listo'], ['delivered', 'Entregado'],
];
export const SUPPLY_TYPES = ['Tintas', 'Agujas', 'Papel', 'Dibujo', 'Higiene', 'Cuadros', 'Publicidad', 'Software', 'Otros'];
export const DEFAULT_PRICES = {
  faceBW: 350, faceColor: 500, faceExtra: 100, addSomething: 150, removeSomething: 100, improve: 100,
  rush1to3: 30, rush4to6: 15, small: 400, medium: 800, large: 1800, hour: 250, tattooColor: 30,
};

// ---------- Datos ----------
export function emptyData() {
  return {
    version: 1,
    subscriptions: [],
    settings: {
      homeCurrency: 'MXN', countryCode: 'MX', notificationsEnabled: true, reminderDays: [7, 3, 1], remindOnDay: true,
      reminderHour: 9, reminderMinute: 0, accentHex: '#7C5CFF', background: 'system', showCents: true,
      hideAmounts: false, countOnlyMyShare: false, sortMode: 'date', showCancelled: true, cardStyle: 'grid', monthlyBudget: 0,
    },
    rates: { rates: {} },
    savings: { entries: [], goals: [], weeklyWork: 0 },
    studio: { jobs: [], prices: { ...DEFAULT_PRICES }, frames: [] },
    pc: emptyPC(),
  };
}
export function emptyPC() {
  return {
    clients: [], consumables: [], purchases: [], products: [], sales: [], budgets: [],
    tutorials: [], practice: [], practiceGoalMin: 300, hiddenTutorials: [], notified: {}, portfolio: [],
    notifyStudio: true, notifyRestock: true, autoUpdates: true,
  };
}

/// Completa lo que falte (archivos viejos o de iPhone) sin borrar nada desconocido.
export function normalize(raw) {
  const base = emptyData();
  const d = raw && typeof raw === 'object' ? raw : {};
  d.version ??= 1;
  d.subscriptions = Array.isArray(d.subscriptions) ? d.subscriptions : [];
  d.settings = { ...base.settings, ...(d.settings || {}) };
  d.rates = { rates: {}, ...(d.rates || {}) };
  d.savings = { ...base.savings, ...(d.savings || {}) };
  d.studio = { ...base.studio, ...(d.studio || {}) };
  d.studio.prices = { ...DEFAULT_PRICES, ...(d.studio.prices || {}) };
  d.pc = { ...emptyPC(), ...(d.pc || {}) };
  for (const s of d.subscriptions) normSub(s);
  for (const j of d.studio.jobs) normJob(j);
  linkClients(d);
  return d;
}

export function normSub(s) {
  s.id ??= uuid(); s.name ??= ''; s.kind ??= 'subscription'; s.category ??= 'other';
  s.amount = Number(s.amount) || 0; s.currency ??= 'MXN'; s.isVariable ??= false;
  s.cycleUnit ??= 'month'; s.cycleCount = Math.max(1, parseInt(s.cycleCount) || 1);
  s.firstChargeDate ??= iso(new Date()); s.autoPay ??= true; s.isTrial ??= false; s.status ??= 'active';
  s.colorHex ??= '#7C5CFF'; s.iconEmoji ??= ''; s.iconSymbol ??= ''; s.model3D ??= 'auto';
  s.paymentMethod ??= 'credit'; s.paymentLabel ??= ''; s.notes ??= ''; s.url ??= ''; s.usage ??= 'unknown';
  s.remindersEnabled ??= true; s.isShared ??= false; s.members ??= []; s.payments ??= []; s.priceHistory ??= [];
  s.changes ??= []; s.pauses ??= []; s.sortIndex ??= 0; s.createdAt ??= iso(new Date());
  return s;
}

export function newSub() {
  return normSub({ name: '', amount: 0, firstChargeDate: iso(noon(new Date())) });
}

export function noon(d) { const x = new Date(d); x.setHours(12, 0, 0, 0); return x; }

export function normJob(j) {
  j.id ??= uuid(); j.created ??= iso(new Date()); j.kind ??= 'drawing'; j.client ??= ''; j.channel ??= 'whatsapp';
  j.handle ??= ''; j.name ??= ''; j.date ??= iso(new Date()); j.faces = Math.max(1, parseInt(j.faces) || 1);
  j.addSomething ??= false; j.removeSomething ??= false; j.improve ??= false; j.frameSize ??= '';
  j.size = [0, 1, 2].includes(j.size) ? j.size : 1; j.bodyPlace ??= ''; j.hours = Math.max(1, parseInt(j.hours) || 1);
  j.color ??= true; j.total = Number(j.total) || 0; j.lines ??= []; j.payments ??= []; j.delivered ??= false;
  j.notes ??= ''; j.photos ??= []; j.materials = Number(j.materials) || 0; j.style ??= '';
  if (!Array.isArray(j.pcPhotos)) j.pcPhotos = [];
  if (!j.stage) j.stage = j.delivered ? 'delivered' : (received(j) > 0 ? 'progress' : 'quote');
  if (j.delivered) j.stage = 'delivered';
  return j;
}

/// Lo que de un pedido solo existe en la PC: el iPhone no lo conoce y no lo devuelve,
/// así que al recibir el pedido del iPhone se conserva lo que ya tenía la PC.
export const PC_JOB_FIELDS = ['stage', 'style', 'materials', 'clientId', 'pcPhotos'];
export function keepPcFields(incoming, old) {
  if (!old) return incoming;
  for (const k of PC_JOB_FIELDS) if (incoming[k] == null && old[k] != null) incoming[k] = old[k];
  return incoming;
}

/// Color de texto legible sobre un color de fondo (como Palette.textColor del iPhone).
export function isLight(hex) {
  const m = /^#?([0-9a-f]{6})/i.exec(hex || ''); if (!m) return false;
  const n = parseInt(m[1], 16), r = n >> 16, g = n >> 8 & 255, b = n & 255;
  return (0.299 * r + 0.587 * g + 0.114 * b) / 255 > 0.68;
}
export const textOn = hex => isLight(hex) ? 'rgba(0,0,0,.85)' : '#fff';

/// Une los encargos con la base de clientes (los de iPhone solo traen nombre y contacto).
export function linkClients(d) {
  const clients = d.pc.clients;
  for (const j of d.studio.jobs) {
    if (j.clientId && clients.some(c => c.id === j.clientId)) continue;
    const name = (j.client || '').trim();
    if (!name) continue;
    let c = clients.find(c => c.name.trim().toLowerCase() === name.toLowerCase());
    if (!c) {
      c = { id: uuid(), name, channel: j.channel || 'whatsapp', handle: j.handle || '', phone: '', notes: '', created: j.created || iso(new Date()) };
      clients.push(c);
    }
    j.clientId = c.id;
  }
}

// ---------- Monedas ----------
export function convert(data, amount, from, to) {
  if (from === to) return amount;
  const r = data.rates?.rates || {};
  if (!(r[from] > 0) || !(r[to] > 0)) return amount;
  return amount / r[from] * r[to];
}
export function toHome(data, amount, cur) { return convert(data, amount, cur, data.settings.homeCurrency); }

// ---------- Cobros (port de Billing.swift) ----------
export function cycleText(s) {
  if (s.kind === 'oneTime') return 'Pago único';
  const p = PRESETS.find(p => p[2] === s.cycleUnit && p[3] === s.cycleCount);
  if (p) return p[1];
  return `Cada ${s.cycleCount} ${UNIT_LABEL[s.cycleUnit][s.cycleCount === 1 ? 0 : 1]}`;
}
export function approxDays(s) {
  const n = Math.max(1, s.cycleCount);
  return { day: n, week: 7 * n, month: 30.436875 * n, year: 365.2425 * n }[s.cycleUnit] ?? 30.436875;
}
export function monthlyFactor(s) {
  const n = Math.max(1, s.cycleCount);
  return { day: 30.436875 / n, week: 30.436875 / (7 * n), month: 1 / n, year: 1 / (12 * n) }[s.cycleUnit] ?? 1;
}
export function occurrence(s, n) {
  const a = sod(parse(s.firstChargeDate));
  const c = Math.max(1, s.cycleCount);
  switch (s.cycleUnit) {
    case 'day': return addDays(a, n * c);
    case 'week': return addDays(a, n * c * 7);
    case 'year': return addYears(a, n * c);
    default: return addMonths(a, n * c);
  }
}
export function cutoff(s, now = new Date()) {
  const lim = [];
  if (s.endDate) lim.push(sod(parse(s.endDate)));
  if (s.status === 'cancelled') lim.push(sod(parse(s.cancelledDate) || now));
  if (s.status === 'paused') lim.push(sod(parse(s.pausedDate) || now));
  return lim.length ? new Date(Math.min(...lim)) : null;
}
export function occurrences(s, start, end, now = new Date()) {
  const anchor = sod(parse(s.firstChargeDate));
  const limit = cutoff(s, now);
  if (s.kind === 'oneTime') {
    if (anchor < start || anchor >= end) return [];
    if (limit && anchor > limit) return [];
    return [anchor];
  }
  let n = 0;
  if (start > anchor) n = Math.max(0, Math.floor((start - anchor) / DAY / approxDays(s)) - 2);
  const out = [];
  for (let safety = 0; safety < 6000; safety++, n++) {
    const d = occurrence(s, n);
    if (d >= end) break;
    if (limit && d > limit) break;
    if (d >= start) out.push(d);
  }
  return out;
}
export function isPaid(s, date) { return s.payments.some(p => sameDay(parse(p.dueDate), date)); }
export function nextCharge(s, from = new Date()) {
  if (s.status !== 'active') return null;
  const today = sod(from);
  const anchor = sod(parse(s.firstChargeDate));
  if (s.kind === 'oneTime') {
    if (isPaid(s, anchor) || (s.autoPay && anchor < today)) return null;
    return anchor;
  }
  const base = anchor > today ? anchor : today;
  const far = addDays(base, Math.floor(approxDays(s) * 2) + 3);
  return occurrences(s, today, far, from)[0] || null;
}
export function previousCharge(s, before = new Date()) {
  const today = sod(before);
  const back = addDays(today, -(Math.floor(approxDays(s) * 2) + 3));
  const list = occurrences(s, back, today, before);
  return list[list.length - 1] || null;
}
export function upcoming(s, count, from = new Date()) {
  if (s.status !== 'active') return [];
  const today = sod(from);
  const anchor = sod(parse(s.firstChargeDate));
  const base = anchor > today ? anchor : today;
  const far = addDays(base, Math.floor(approxDays(s) * (count + 1)) + 3);
  return occurrences(s, today, far, from).slice(0, count);
}
/// paid · overdue · past · pending (los automáticos que ya pasaron cuentan como pagados)
export function chargeState(s, date, now = new Date()) {
  if (isPaid(s, date)) return 'paid';
  const today = sod(now);
  if (date >= today) return 'pending';
  if (s.autoPay) return 'paid';
  const counts = date >= sod(parse(s.createdAt) || now) || sameDay(date, parse(s.firstChargeDate));
  return counts ? 'overdue' : 'past';
}
export function due(s, now = new Date()) {
  if (s.status !== 'active') return null;
  const today = sod(now);
  if (s.kind === 'oneTime') {
    const a = sod(parse(s.firstChargeDate));
    if (isPaid(s, a) || (s.autoPay && a < today)) return null;
    return { date: a, overdue: a < today };
  }
  if (!s.autoPay) {
    const prev = previousCharge(s, now);
    if (prev) {
      const created = sod(parse(s.createdAt) || now);
      const anchor = sod(parse(s.firstChargeDate));
      if ((prev >= created || sameDay(prev, anchor)) && !isPaid(s, prev)) return { date: prev, overdue: true };
    }
  }
  const next = nextCharge(s, now);
  return next ? { date: next, overdue: false } : null;
}
export function price(s, date) {
  const ch = [...s.priceHistory].sort((a, b) => parse(a.date) - parse(b.date));
  if (!ch.length) return s.amount;
  if (date >= parse(ch[ch.length - 1].date)) return s.amount;
  if (date < parse(ch[0].date)) return ch[0].oldAmount;
  let v = ch[0].newAmount;
  for (const c of ch) if (parse(c.date) <= date) v = c.newAmount;
  return v;
}
export function typicalAmount(s) {
  if (!s.isVariable) return s.amount;
  const since = s.averageSince ? sod(parse(s.averageSince)) : null;
  const valid = s.payments.filter(p => !since || parse(p.date) >= since);
  if (!valid.length) return s.amount;
  const last = [...valid].sort((a, b) => parse(b.dueDate) - parse(a.dueDate)).slice(0, 3);
  return last.reduce((t, p) => t + p.amount, 0) / last.length;
}
export function chargeAmount(s, date) {
  const p = s.payments.find(p => sameDay(parse(p.dueDate), date));
  if (p) return p.amount;
  if (s.isVariable) return typicalAmount(s);
  return price(s, date);
}
export function othersShare(s) { return s.isShared ? s.members.reduce((t, m) => t + (Number(m.share) || 0), 0) : 0; }
export function monthlyCost(s, onlyMine) {
  if (s.kind === 'oneTime') return 0;
  let base = typicalAmount(s);
  if (onlyMine && s.isShared) base = Math.max(0, base - othersShare(s));
  return base * monthlyFactor(s);
}
export function currentPeriod(s, now = new Date()) {
  return previousCharge(s, addDays(sod(now), 1)) || nextCharge(s, now);
}
export function trialRunning(s, now = new Date()) {
  return s.isTrial && s.trialEndDate && parse(s.trialEndDate) > now;
}

export class Ledger {
  constructor(data, now = new Date()) { this.data = data; this.now = now; }
  get home() { return this.data.settings.homeCurrency || 'MXN'; }
  get onlyMine() { return !!this.data.settings.countOnlyMyShare; }
  toHome(a, c) { return toHome(this.data, a, c); }
  get active() { return this.data.subscriptions.filter(s => s.status === 'active'); }
  get recurringActive() { return this.active.filter(s => s.kind !== 'oneTime'); }
  monthly(s) { return this.toHome(monthlyCost(s, this.onlyMine), s.currency); }
  get monthlyTotal() { return this.recurringActive.reduce((t, s) => t + this.monthly(s), 0); }
  get yearlyTotal() { return this.monthlyTotal * 12; }
  charges(start, end, includeInactive = false) {
    const subs = includeInactive ? this.data.subscriptions : this.active;
    const out = [];
    for (const s of subs) for (const d of occurrences(s, start, end, this.now)) {
      let amt = chargeAmount(s, d);
      if (this.onlyMine && s.isShared) amt = Math.max(0, amt - othersShare(s));
      out.push({ sub: s, date: d, amount: amt, home: this.toHome(amt, s.currency), state: chargeState(s, d, this.now) });
    }
    return out.sort((a, b) => a.date - b.date);
  }
  get monthRange() { const s = monthStart(this.now); return [s, addMonths(s, 1)]; }
  get thisMonth() { return this.charges(...this.monthRange); }
  get remainingThisMonth() {
    const today = sod(this.now);
    return this.thisMonth.filter(c => c.date >= today && !isPaid(c.sub, c.date)).reduce((t, c) => t + c.home, 0);
  }
  get owedToMe() {
    let t = 0;
    for (const s of this.active) {
      if (!s.isShared) continue;
      const p = currentPeriod(s, this.now); if (!p) continue;
      const k = dayKey(p);
      for (const m of s.members) if (!(m.paidPeriods || []).includes(k)) t += this.toHome(Number(m.share) || 0, s.currency);
    }
    return t;
  }
  get potentialSavingsPerYear() {
    return this.recurringActive.filter(s => s.usage === 'low' || s.usage === 'medium').reduce((t, s) => t + this.monthly(s) * 12, 0);
  }
  get overdue() { return this.active.filter(s => due(s, this.now)?.overdue); }
  get byCategory() {
    const m = {};
    for (const s of this.recurringActive) m[s.category] = (m[s.category] || 0) + this.monthly(s);
    return Object.entries(m).filter(e => e[1] > 0).sort((a, b) => b[1] - a[1]);
  }
  /// Ahorro mensual de los cambios y cancelaciones vigentes (ChangeSavings.monthlyRate).
  get changeSavingsMonthly() {
    let t = 0;
    for (const s of this.data.subscriptions) {
      if (s.kind === 'oneTime') continue;
      const stop = s.status === 'paused' ? parse(s.pausedDate) : null;
      for (const c of s.changes || []) {
        const start = parse(c.date);
        if (start <= this.now && (!stop || stop > this.now)) t += this.toHome((c.oldMonthly || 0) - (c.newMonthly || 0), c.currency || s.currency);
      }
      if (s.status === 'cancelled' && s.cancelledDate && parse(s.cancelledDate) <= this.now) t += this.toHome(monthlyCost(s, this.onlyMine), s.currency);
    }
    return t;
  }
}

// ---------- Estudio (port de Studio.swift) ----------
export function received(j) { return Math.max(0, (j.payments || []).reduce((t, p) => t + (Number(p.amount) || 0), 0)); }
export function remaining(j) { return Math.max(0, (j.total || 0) - received(j)); }
export function fullyPaid(j) { return j.total > 0 && received(j) >= j.total - 0.005; }
export function percent(j) {
  if (fullyPaid(j)) return 100;
  if (!(j.total > 0)) return 0;
  return Math.min(99, Math.max(0, Math.round(received(j) / j.total * 100)));
}
export function jobTitle(j) {
  if ((j.name || '').trim()) return j.name;
  return j.kind === 'drawing' ? `Retrato · ${j.faces} ${j.faces === 1 ? 'rostro' : 'rostros'}` : `Tatuaje ${TATTOO_SIZES[j.size].toLowerCase()}`;
}
/// Etiqueta de "producto" para saber qué se vende más.
export function jobProduct(j) {
  if (j.kind === 'tattoo') return `Tatuaje ${TATTOO_SIZES[j.size].split(' ')[0].toLowerCase()}`;
  return `Retrato ${j.color ? 'a color' : 'B/N'} · ${j.faces} ${j.faces === 1 ? 'rostro' : 'rostros'}`;
}
export function rushPercent(days, p) { return days <= 3 ? p.rush1to3 : (days <= 6 ? p.rush4to6 : 0); }
export function quote(j, p, today = new Date(), withDate = true, framePrice = 0) {
  const out = []; let sum = 0;
  if (j.kind === 'drawing') {
    let sub = j.color ? p.faceColor : p.faceBW;
    out.push({ label: `1 rostro ${j.color ? 'a color' : 'blanco y negro'}`, amount: sub, extra: false });
    const more = Math.max(0, j.faces - 1);
    if (more > 0) {
      const a = more * p.faceExtra; sub += a;
      out.push({ label: `${more} ${more === 1 ? 'rostro adicional' : 'rostros adicionales'}`, amount: a, extra: true });
    }
    for (const [on, label, pr] of [[j.addSomething, 'Agregar algo', p.addSomething], [j.removeSomething, 'Quitar algo', p.removeSomething], [j.improve, 'Mejorar imagen', p.improve]]) {
      if (on) { sub += pr; out.push({ label, amount: pr, extra: true }); }
    }
    sum = sub;
    if (withDate) {
      const days = daysUntil(parse(j.date), today);
      const rush = Math.round(sub * rushPercent(days, p) / 100);
      if (rush > 0) {
        out.push({ label: days <= 0 ? 'Urgente (hoy)' : `Urgente (${days} ${days === 1 ? 'día' : 'días'})`, amount: rush, extra: true });
        sum += rush;
      }
    }
    if (j.frameSize) {
      out.push({ label: `Cuadro ${j.frameSize}`, amount: framePrice > 0 ? framePrice : null, extra: true });
      sum += framePrice;
    }
  } else {
    const base = [p.small, p.medium, p.large][j.size];
    out.push({ label: TATTOO_SIZES[j.size], amount: base, extra: false });
    out.push({ label: `${j.hours} h de trabajo`, amount: j.hours * p.hour, extra: false });
    sum = base + j.hours * p.hour;
    if (j.color) {
      const extra = Math.round(sum * p.tattooColor / 100);
      if (extra > 0) { out.push({ label: `A color (+${Math.round(p.tattooColor)}%)`, amount: extra, extra: true }); sum += extra; }
    }
    if (j.bodyPlace) out.push({ label: j.bodyPlace, amount: null, extra: false });
  }
  return { lines: out, total: Math.round(sum) };
}
export function frameLabel(f) {
  const n = v => Number.isInteger(v) ? String(v) : v.toFixed(1);
  return `${n(f.width)} × ${n(f.height)} cm`;
}
export function reservedFrames(studio, frameID, excluding) {
  return studio.jobs.filter(j => j.frameID === frameID && !j.delivered && j.id !== excluding).length;
}
/// Guarda el encargo. Al entregarse, su cuadro sale del stock (y regresa si se desmarca).
export function saveJob(studio, job) {
  const i = studio.jobs.findIndex(x => x.id === job.id);
  const before = i >= 0 && studio.jobs[i].delivered ? studio.jobs[i].frameID : null;
  const after = job.delivered ? job.frameID : null;
  if ((before || null) !== (after || null)) {
    const adj = (id, n) => { const f = studio.frames.find(f => f.id === id); if (f) f.quantity += n; };
    if (before) adj(before, 1);
    if (after) adj(after, -1);
  }
  if (i >= 0) studio.jobs[i] = job; else studio.jobs.push(job);
}
export function jobOverdue(j, now = new Date()) { return remaining(j) > 0 && j.stage !== 'quote' && sod(parse(j.date)) < sod(now); }

// ---------- Negocio: ingresos y costos ----------
export function studioIncome(d, start, end) {
  let t = 0;
  for (const j of d.studio.jobs) for (const p of j.payments || []) { const x = parse(p.date); if (x >= start && x < end) t += Number(p.amount) || 0; }
  for (const s of d.pc.sales) { const x = parse(s.date); if (x >= start && x < end && x <= new Date()) t += (Number(s.price) || 0) * (Number(s.qty) || 1); }
  return t;
}
export function studioCosts(d, start, end) {
  const parts = { supplies: 0, materials: 0, subs: 0 };
  for (const p of d.pc.purchases) { const x = parse(p.date); if (x >= start && x < end) parts.supplies += Number(p.cost) || 0; }
  for (const j of d.studio.jobs) {
    if (!j.materials) continue;
    const x = parse(j.deliveredDate) || parse(j.date);
    if (x >= start && x < end) parts.materials += j.materials;
  }
  const L = new Ledger(d);
  for (const c of L.charges(start, end, true)) if (c.sub.business && c.state !== 'past') parts.subs += c.home;
  parts.total = parts.supplies + parts.materials + parts.subs;
  return parts;
}

// ---------- Ahorro (port de Savings.swift) ----------
export function balance(sv, account) {
  return sv.entries.filter(e => !account || e.account === account).reduce((t, e) => t + (Number(e.amount) || 0), 0);
}
export function averageWeekly(sv, account, now = new Date()) {
  const mine = sv.entries.filter(e => e.account === account && parse(e.date) <= now);
  if (!mine.length) return 0;
  const first = new Date(Math.min(...mine.map(e => parse(e.date))));
  const start = new Date(Math.max(first, now - 12 * 7 * DAY));
  const net = mine.filter(e => parse(e.date) >= start).reduce((t, e) => t + e.amount, 0);
  const weeks = Math.max(1, Math.floor((now - start) / (7 * DAY)) + 1);
  return net / weeks;
}
export function weeklyPace(sv, now = new Date()) {
  const work = sv.weeklyWork > 0 ? sv.weeklyWork : averageWeekly(sv, 'work', now);
  return work + averageWeekly(sv, 'personal', now);
}
export function projected(sv, date, now = new Date()) {
  return balance(sv) + weeklyPace(sv, now) * Math.max(0, date - now) / (7 * DAY);
}
export function arrival(sv, target, now = new Date()) {
  const left = target - balance(sv);
  if (left <= 0) return now;
  const pace = weeklyPace(sv, now);
  if (!(pace > 0) || left / pace >= 5200) return null;
  return new Date(+now + left / pace * 7 * DAY);
}
export function savingsPlan(sv, goal, now = new Date()) {
  const left = goal.target - balance(sv);
  if (left <= 0) return [];
  const days = Math.max(1, Math.ceil((parse(goal.deadline) - now) / DAY));
  return [['Por día', 1], ['Por semana', 7], ['Por quincena', 15.22], ['Por mes', 30.44], ['Por bimestre', 60.88], ['Por trimestre', 91.31]]
    .filter(([, len]) => days >= Math.floor(len))
    .map(([title, len]) => { const times = Math.max(1, Math.floor(days / len)); return { title, amount: left / times, times }; });
}
export function milestones(now = new Date()) {
  const limit = +now + 30 * DAY;
  const y = now.getFullYear();
  const next = (m, d) => { for (let yy = y; yy <= y + 2; yy++) { const x = new Date(yy, m - 1, d, 12); if (+x >= limit) return x; } return new Date(limit); };
  return { mid: next(6, 30), end: next(12, 31) };
}

// ---------- CSV ----------
export function csv(rows) {
  const f = v => { const s = String(v ?? ''); return /[",\n]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s; };
  return rows.map(r => r.map(f).join(',')).join('\r\n');
}

// ---------- Datos que llegan del iPhone por el código QR ----------
/// Reemplaza los gastos con los del iPhone y agrega o actualiza los pedidos que manda,
/// conservando lo que solo existe en la PC (clientes, etapa, estilo, materiales, gastos del estudio).
export function mergeSync(cur, envelope) {
  const inc = envelope?.data || {};
  const oldSubs = Object.fromEntries(cur.subscriptions.map(s => [s.id, s]));
  const subs = (inc.subscriptions || []).map(s => {
    const o = oldSubs[s.id];
    if (o?.business && s.business == null) s.business = true;
    return normSub(s);
  });
  let added = 0, updated = 0;
  for (const j of inc.studio?.jobs || []) {
    const i = cur.studio.jobs.findIndex(x => x.id === j.id);
    if (i >= 0) {
      const o = cur.studio.jobs[i];
      keepPcFields(j, o);
      if (j.delivered) j.stage = 'delivered';
      else if (o.stage === 'delivered' || !j.stage) delete j.stage;
      cur.studio.jobs[i] = normJob(j); updated++;
    } else { cur.studio.jobs.push(normJob(j)); added++; }
  }
  cur.subscriptions = subs;
  if (inc.studio?.prices) cur.studio.prices = { ...DEFAULT_PRICES, ...inc.studio.prices };
  if (Array.isArray(inc.studio?.frames) && inc.studio.frames.length) cur.studio.frames = inc.studio.frames;
  const r = inc.rates;
  if (r?.updated && (!cur.rates.updated || parse(r.updated) > parse(cur.rates.updated))) cur.rates = r;
  if (inc.settings?.homeCurrency) cur.settings.homeCurrency = inc.settings.homeCurrency;
  for (const k of ['countOnlyMyShare', 'reminderDays']) if (inc.settings?.[k] != null) cur.settings[k] = inc.settings[k];
  linkClients(cur);
  cur.pc.lastSync = { at: iso(new Date()), device: envelope.device || 'iPhone', subs: subs.length, jobs: (inc.studio?.jobs || []).length };
  return { subs: subs.length, added, updated };
}
