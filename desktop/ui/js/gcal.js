// Cuota para PC · Google Calendar.
//
// Mismas reglas que el iPhone (Shared/GoogleEvents.swift y App/Services/GoogleCalendarSync.swift):
// cada pago o encargo tiene un evento con identificador fijo en el calendario «Cuota»:
//   encargo → "cuotaj" + uuid sin guiones        cobro → "cuotas" + uuid sin guiones + aaaammdd
// Google solo guarda un evento por identificador, así que aunque el iPhone y la PC lo manden,
// nunca se repite. Cada evento guarda de qué registro sale y la fecha de su último cambio
// (la misma de la sincronización iPhone ↔ PC); un equipo solo lo reescribe si tiene algo más nuevo.
//
// La parte que arma los eventos es pura, para probarla con node.

import * as C from './core.js';
import { state as syncState, EPOCH } from './sync.js';

export const FORMAT = 1;
export const CAL_NAME = 'Cuota';
export const CAL_MARKER = 'cuota-app';
export const HORIZON_DAYS = 180;
export const MAX_CHARGES = 12;
const COLOR = { drawing: '3', tattoo: '11', charge: '5' };
const API = 'https://www.googleapis.com/calendar/v3';

const pad = (n, w = 2) => String(n).padStart(w, '0');
export const hex = id => String(id).toLowerCase().replace(/-/g, '');
export const jobEventId = id => 'cuotaj' + hex(id);
export const compactDay = d => { d = new Date(d); return `${d.getFullYear()}${pad(d.getMonth() + 1)}${pad(d.getDate())}`; };
export const isoDay = d => { d = new Date(d); return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`; };
export const shortDay = d => { d = new Date(d); return `${pad(d.getDate())}/${pad(d.getMonth() + 1)}/${d.getFullYear()}`; };
export const chargeEventId = (id, day) => 'cuotas' + hex(id) + compactDay(day);
export const jobRecord = id => 'j:' + String(id).toUpperCase();
export const subRecord = id => 's:' + String(id).toUpperCase();
const ms = at => { const t = Date.parse(at); return isNaN(t) ? Date.parse(EPOCH) : t; };

/// "$1,250" o "$1,250.50".
export function money(v) {
  const neg = v < 0;
  const cents = Math.round(Math.abs(v) * 100);
  const whole = Math.floor(cents / 100), frac = cents % 100;
  const s = '$' + String(whole).replace(/\B(?=(\d{3})+(?!\d))/g, ',') + (frac ? '.' + pad(frac) : '');
  return (neg ? '-' : '') + s;
}

const props = (rec, at) => ({ private: { cuota: '1', rec, at: String(ms(at)), v: String(FORMAT) } });
const clientName = j => (j.client || '').trim() || 'Cliente';
const tz = () => { try { return Intl.DateTimeFormat().resolvedOptions().timeZone || 'UTC'; } catch { return 'UTC'; } };

// ---------- Encargos ----------
export function jobStatus(j) {
  if (C.fullyPaid(j)) return 'Pagado';
  const r = C.received(j);
  return r > 0 ? `Anticipo ${money(r)}` : 'Sin anticipo';
}

export function jobSummary(j) {
  const kind = j.kind === 'tattoo' ? '🖋️ Tatuaje' : '🎨 Dibujo';
  const parts = [`${j.delivered ? '✅ ' : ''}${kind}`, clientName(j)];
  if (j.total > 0) parts.push(money(j.total));
  parts.push(jobStatus(j));
  return parts.join(' · ');
}

export function jobDescription(j) {
  const l = [];
  l.push(`Cliente: ${clientName(j)}`);
  const handle = (j.handle || '').trim();
  l.push(`Contacto: ${C.CHANNELS[j.channel] || 'WhatsApp'}${handle ? ' · ' + handle : ''}`);
  const name = (j.name || '').trim();
  if (name) l.push(`Pedido: ${name}`);
  l.push('');
  const color = `Color: ${j.color ? 'A color' : 'Blanco y negro'}`;
  if (j.kind === 'tattoo') {
    l.push(`Tamaño: ${C.TATTOO_SIZES[j.size] ?? C.TATTOO_SIZES[1]}`);
    l.push(color);
    if ((j.bodyPlace || '').trim()) l.push(`Lugar: ${j.bodyPlace}`);
    l.push(`Horas: ${j.hours}`);
  } else {
    l.push(`Rostros: ${j.faces}`);
    l.push(color);
    l.push(`Tamaño: ${j.frameSize ? 'Cuadro ' + j.frameSize : 'Sin cuadro'}`);
    const extras = [[j.addSomething, 'Agregar algo'], [j.removeSomething, 'Quitar algo'], [j.improve, 'Mejorar imagen']].filter(x => x[0]).map(x => x[1]);
    if (extras.length) l.push(`Extras: ${extras.join(', ')}`);
  }
  l.push('');
  const rec = C.received(j);
  l.push(`Costo: ${money(j.total || 0)}`);
  if (C.fullyPaid(j)) l.push(`Pagado: ${money(rec)} (completo)`);
  else if (rec > 0) { l.push(`Anticipo: ${money(rec)} (${C.percent(j)}%)`); l.push(`Falta: ${money(C.remaining(j))}`); }
  else { l.push('Anticipo: sin anticipo'); if (j.total > 0) l.push(`Falta: ${money(C.remaining(j))}`); }
  const pays = (j.payments || []).filter(p => Math.abs(Number(p.amount) || 0) > 0.004).sort((a, b) => C.parse(a.date) - C.parse(b.date));
  if (pays.length) l.push('Pagos: ' + pays.map(p => `${shortDay(C.parse(p.date))} ${money(Number(p.amount))}`).join(', '));
  const m = Number(j.materials) || 0;
  if (m > 0) { l.push(`Materiales: ${money(m)}`); l.push(`Ganancia: ${money((j.total || 0) - m)}`); }
  else l.push(`Ganancia: ${money(j.total || 0)} (sin costo de materiales)`);
  const dd = C.parse(j.deliveredDate);
  l.push(j.delivered ? `Entregado: Sí${dd ? ` (${shortDay(dd)})` : ''}` : 'Entregado: No');
  const notes = (j.notes || '').trim();
  if (notes) { l.push(''); l.push(`Notas: ${notes}`); }
  l.push('');
  l.push('— Cuota');
  return l.join('\n');
}

const wire = d => new Date(d).toISOString().replace(/\.\d{3}Z$/, 'Z');

export function jobEvent(j, at) {
  const start = C.parse(j.date) || new Date();
  const hours = j.kind === 'tattoo' ? Math.max(1, j.hours || 1) : 1;
  const end = new Date(+start + hours * 3_600_000);
  return {
    id: jobEventId(j.id),
    summary: jobSummary(j),
    description: jobDescription(j),
    start: { dateTime: wire(start), timeZone: tz() },
    end: { dateTime: wire(end), timeZone: tz() },
    colorId: j.kind === 'tattoo' ? COLOR.tattoo : COLOR.drawing,
    reminders: { useDefault: false, overrides: [{ method: 'popup', minutes: 1440 }, { method: 'popup', minutes: 60 }] },
    extendedProperties: props(jobRecord(j.id), at),
    status: 'confirmed',
  };
}

// ---------- Cobros ----------
export function chargeDates(s, now = new Date()) {
  if (s.status !== 'active') return [];
  const today = C.sod(now);
  const dates = C.occurrences(s, today, C.addDays(today, HORIZON_DAYS), now).slice(0, MAX_CHARGES);
  const due = C.due(s, now);
  if (due?.overdue && !dates.some(d => C.sameDay(d, due.date))) dates.unshift(due.date);
  return dates;
}

export function chargeSummary(s, d) {
  const paid = C.isPaid(s, d);
  let t = `${paid ? '✅ ' : ''}${s.autoPay ? '💳' : '🧾'} ${s.name} · ${s.isVariable && !paid ? '≈ ' : ''}${money(C.chargeAmount(s, d))}`;
  if (s.currency !== 'MXN') t += ' ' + s.currency;
  if (paid) t += ' · Pagado';
  return t;
}

export function chargeDescription(s, d) {
  const l = [];
  l.push(`Cobro: ${C.cycleText(s)}`);
  let method = C.METHODS[s.paymentMethod] || 'Otro';
  if (s.paymentLabel) method += ` (${s.paymentLabel})`;
  l.push(`Método: ${method}${s.autoPay ? ' · automático' : ' · lo pagas tú'}`);
  const others = C.othersShare(s);
  if (s.isShared && others > 0) l.push(`Compartida: te pagan ${money(others)}`);
  if (C.isPaid(s, d)) l.push('Estado: Pagado');
  const notes = (s.notes || '').trim();
  if (notes) l.push(`Notas: ${notes}`);
  l.push('');
  l.push('— Cuota');
  return l.join('\n');
}

/// Los cobros van en su fecha de 10:00 a 12:00 (no de todo el día), como pidió Nestor.
export const CHARGE_HOURS = [10, 12];
export function chargeEvent(s, d, at) {
  const day = new Date(d);
  const start = new Date(day.getFullYear(), day.getMonth(), day.getDate(), CHARGE_HOURS[0]);
  const end = new Date(day.getFullYear(), day.getMonth(), day.getDate(), CHARGE_HOURS[1]);
  const ev = {
    id: chargeEventId(s.id, d),
    summary: chargeSummary(s, d),
    description: chargeDescription(s, d),
    start: { dateTime: wire(start), timeZone: tz() },
    end: { dateTime: wire(end), timeZone: tz() },
    colorId: COLOR.charge,
    transparency: 'transparent',
    // Aviso un día antes, a la misma hora del cobro.
    reminders: { useDefault: false, overrides: [{ method: 'popup', minutes: 1440 }] },
    extendedProperties: props(subRecord(s.id), at),
    status: 'confirmed',
  };
  if (/^https?:\/\//i.test(s.url || '')) ev.source = { title: s.name, url: s.url };
  return ev;
}

// ---------- Plan: qué hay que escribir o borrar ----------
/// remote: [{ id, rec, at (ms), v, day }]. Devuelve { writes: [evento], deletes: [id], done }.
export function plan(d, remote, done = {}, now = new Date()) {
  const st = syncState(d);
  const atOf = rec => st.ledger[rec]?.at || EPOCH;
  const today = compactDay(now);
  const todo = {};
  for (const j of d.studio.jobs) { const r = jobRecord(j.id), mark = `${ms(atOf(r))}|${FORMAT}`; if (done[r] !== mark) todo[r] = mark; }
  for (const s of d.subscriptions) { const r = subRecord(s.id), mark = `${ms(atOf(r))}|${FORMAT}|${today}`; if (done[r] !== mark) todo[r] = mark; }
  for (const [r, t] of Object.entries(st.tomb)) if (/^[js]:/.test(r)) { const mark = `x|${ms(t)}`; if (done[r] !== mark) todo[r] = mark; }

  const byId = new Map(remote.map(x => [x.id, x]));
  const byRec = new Map();
  for (const x of remote) { if (!byRec.has(x.rec)) byRec.set(x.rec, []); byRec.get(x.rec).push(x); }
  const newer = (r, local) => !r || local > r.at || (local === r.at && FORMAT > r.v);
  const writes = [], deletes = [], next = { ...done };

  for (const j of d.studio.jobs) {
    const r = jobRecord(j.id);
    if (!todo[r]) continue;
    const at = atOf(r);
    if (newer(byId.get(jobEventId(j.id)), ms(at))) writes.push(jobEvent(j, at));
    next[r] = todo[r];
  }
  const todayIso = isoDay(now);
  for (const s of d.subscriptions) {
    const r = subRecord(s.id);
    if (!todo[r]) continue;
    const at = atOf(r), local = ms(at);
    const keep = new Set();
    for (const day of chargeDates(s, now)) {
      const id = chargeEventId(s.id, day);
      keep.add(id);
      if (newer(byId.get(id), local)) writes.push(chargeEvent(s, day, at));
    }
    for (const x of byRec.get(r) || []) if (!keep.has(x.id) && x.at <= local && (x.day || '') >= todayIso) deletes.push(x.id);
    next[r] = todo[r];
  }
  for (const [r, t] of Object.entries(st.tomb)) {
    if (!todo[r]) continue;
    for (const x of byRec.get(r) || []) if (x.at <= ms(t)) deletes.push(x.id);
    next[r] = todo[r];
  }
  const live = new Set([...d.studio.jobs.map(j => jobRecord(j.id)), ...d.subscriptions.map(s => subRecord(s.id))]);
  for (const k of Object.keys(next)) if (!live.has(k) && !st.tomb[k]) delete next[k];
  return { writes, deletes, done: next, pending: Object.keys(todo).length };
}

// ---------- Llamadas (call = (method, url, body) => Promise<{ status, body }>) ----------
export class GoogleError extends Error { constructor(status, message) { super(message); this.status = status; } }

async function api(call, method, path, body, query) {
  let url = API + path;
  if (query) url += '?' + new URLSearchParams(query).toString();
  const r = await call(method, url, body == null ? null : JSON.stringify(body));
  let json = {};
  try { json = r.body ? JSON.parse(r.body) : {}; } catch {}
  if (r.status < 200 || r.status >= 300) throw new GoogleError(r.status, json?.error?.message || `Error ${r.status}`);
  return json;
}
const enc = encodeURIComponent;

export async function ensureCalendar(call, g) {
  if (g.calendarId) {
    try { await api(call, 'GET', `/calendars/${enc(g.calendarId)}`); return g.calendarId; }
    catch (e) { if (e.status !== 404 && e.status !== 403) throw e; g.calendarId = null; g.done = {}; }
  }
  const found = [];
  let pageToken = null;
  do {
    const q = { maxResults: '250', minAccessRole: 'owner' };
    if (pageToken) q.pageToken = pageToken;
    const json = await api(call, 'GET', '/users/me/calendarList', null, q);
    for (const it of json.items || []) if (it.summary === CAL_NAME && (it.description || '').includes(CAL_MARKER)) found.push(it.id);
    pageToken = json.nextPageToken || null;
  } while (pageToken);
  found.sort();
  if (found.length) return (g.calendarId = found[0]);
  const created = await api(call, 'POST', '/calendars', { summary: CAL_NAME, description: `Pagos y encargos de la app Cuota. No cambies esta descripción (${CAL_MARKER}).`, timeZone: tz() });
  if (!created.id) throw new GoogleError(0, 'Google no creó el calendario.');
  return (g.calendarId = created.id);
}

export async function listEvents(call, cal) {
  const out = [];
  let pageToken = null;
  do {
    const q = { maxResults: '2500', privateExtendedProperty: 'cuota=1', fields: 'items(id,start,extendedProperties),nextPageToken' };
    if (pageToken) q.pageToken = pageToken;
    const json = await api(call, 'GET', `/calendars/${enc(cal)}/events`, null, q);
    for (const it of json.items || []) {
      const p = it.extendedProperties?.private;
      if (!it.id || !p?.rec) continue;
      out.push({ id: it.id, rec: p.rec, at: Number(p.at) || 0, v: Number(p.v) || 0, day: it.start?.date || (it.start?.dateTime || '').slice(0, 10) || null });
    }
    pageToken = json.nextPageToken || null;
  } while (pageToken);
  return out;
}

async function upsert(call, cal, ev) {
  try { await api(call, 'POST', `/calendars/${enc(cal)}/events`, ev); }
  catch (e) { if (e.status !== 409) throw e; await api(call, 'PUT', `/calendars/${enc(cal)}/events/${ev.id}`, ev); }
}
async function remove(call, cal, id) {
  try { await api(call, 'DELETE', `/calendars/${enc(cal)}/events/${id}`); }
  catch (e) { if (e.status !== 404 && e.status !== 410) throw e; }
}

/// Estado guardado en data.pc.gcal (solo de esta PC).
export function gstate(d) {
  d.pc.gcal ??= {};
  d.pc.gcal.done ??= {};
  return d.pc.gcal;
}

/// Sincroniza. full = revisar todo aunque ya se haya mandado. Devuelve cuántos eventos cambió.
export async function sync(d, call, { full = false, now = new Date() } = {}) {
  const g = gstate(d);
  if (full) g.done = {};
  const pre = plan(d, [], g.done, now);
  if (!pre.pending) return 0;
  const cal = await ensureCalendar(call, g);
  const remote = await listEvents(call, cal);
  const p = plan(d, remote, g.done, now);
  let n = 0;
  // Si algo falla a medias no se marca nada: la próxima vez se revisa otra vez (sin duplicar).
  for (const ev of p.writes) { await upsert(call, cal, ev); n++; }
  for (const id of p.deletes) { await remove(call, cal, id); n++; }
  g.done = p.done;
  g.lastSync = C.iso(now);
  return n;
}
