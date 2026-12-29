// Cuota para PC · sincronización automática con el iPhone.
//
// Cada gasto, pedido, lista de precios y stock de cuadros es un «registro» con una clave
// (s:<id>, j:<id>, m:prices, m:frames). Cada equipo guarda, por registro, una huella de su
// contenido y la fecha de su último cambio, más la lista de registros borrados con su fecha.
// Al sincronizar, por cada registro gana la versión con la fecha más reciente. Si las dos
// fechas son exactamente iguales gana la de la PC (así los dos terminan igual).
//
// El iPhone es el que llama: la PC solo responde. La lógica es pura para poder probarla con node.

import { iso, normSub, normJob, linkClients, DEFAULT_PRICES, uuid } from './core.js';

export const FORMAT = 'cuota-sync-2';
/// Fecha que reciben los registros que ya existían al estrenar la sincronización.
/// La del iPhone es un segundo después: en la primera vez gana lo del iPhone, como antes.
export const EPOCH = '2000-01-01T00:00:01.000Z';
const TOMB_DAYS = 120;

/// Fecha con milisegundos (los registros se comparan con precisión de milisegundo).
export const stamp = d => new Date(d).toISOString();
const time = v => { const t = Date.parse(v); return isNaN(t) ? 0 : t; };

// ---------- Huella estable ----------
export function stable(v) {
  if (v === null || typeof v !== 'object') return JSON.stringify(v) ?? 'null';
  if (Array.isArray(v)) return '[' + v.map(stable).join(',') + ']';
  return '{' + Object.keys(v).filter(k => v[k] !== undefined).sort().map(k => JSON.stringify(k) + ':' + stable(v[k])).join(',') + '}';
}
/// FNV-1a de 64 bits en dos mitades: rápido y suficiente para notar cambios.
export function hash(str) {
  let h1 = 0x811c9dc5, h2 = 0x01000193 ^ 0x5bd1e995;
  for (let i = 0; i < str.length; i++) {
    const c = str.charCodeAt(i);
    h1 = Math.imul(h1 ^ c, 0x01000193);
    h2 = Math.imul(h2 ^ c, 0x01000193 + 2);
  }
  return (h1 >>> 0).toString(16).padStart(8, '0') + (h2 >>> 0).toString(16).padStart(8, '0');
}

// ---------- Estado de sincronización (va dentro de data.pc.sync) ----------
export function state(d) {
  d.pc ??= {};
  const st = d.pc.sync ??= {};
  st.id ??= uuid();
  st.ledger ??= {};
  st.tomb ??= {};
  st.rev ??= 0;
  st.devices ??= [];
  return st;
}
export const rev = d => `${state(d).id}:${state(d).rev}`;

const up = v => String(v ?? '').toUpperCase();

/// Los registros que se sincronizan, por clave.
export function records(d) {
  const out = new Map();
  for (const s of d.subscriptions || []) out.set('s:' + up(s.id), s);
  for (const j of d.studio?.jobs || []) out.set('j:' + up(j.id), j);
  if (d.studio) {
    out.set('m:prices', d.studio.prices || {});
    out.set('m:frames', d.studio.frames || []);
  }
  return out;
}

/// Revisa qué registros cambiaron desde la última vez y les pone la fecha de ahora.
/// Devuelve cuántos cambiaron (incluye los borrados).
export function refresh(d, now = new Date()) {
  const st = state(d);
  const first = !st.init;
  const at = stamp(now);
  let changed = 0;
  const recs = records(d);
  for (const [k, obj] of recs) {
    const h = hash(stable(obj));
    const e = st.ledger[k];
    if (!e) { st.ledger[k] = { h, at: first ? EPOCH : at }; delete st.tomb[k]; if (!first) changed++; }
    else if (e.h !== h) { e.h = h; e.at = at; changed++; }
  }
  for (const k of Object.keys(st.ledger)) {
    if (!recs.has(k)) { delete st.ledger[k]; st.tomb[k] = at; changed++; }
  }
  const limit = now - TOMB_DAYS * 86_400_000;
  for (const [k, t] of Object.entries(st.tomb)) if (time(t) < limit) delete st.tomb[k];
  if (first) { st.init = true; changed++; }
  if (changed) st.rev++;
  return changed;
}

/// Todo lo que la PC tiene, para mandárselo al iPhone.
export function payload(d) {
  const st = state(d);
  const items = [];
  for (const [k, obj] of records(d)) items.push({ id: k, at: st.ledger[k]?.at || EPOCH, data: obj });
  for (const [k, at] of Object.entries(st.tomb)) items.push({ id: k, at, deleted: true });
  return items;
}

function findIndex(list, id) { return list.findIndex(x => up(x.id) === id); }

/// Aplica lo que llegó del iPhone. Devuelve cuántos gastos y pedidos cambiaron.
export function apply(d, items, now = new Date()) {
  const st = state(d);
  refresh(d, now);   // primero lo que haya cambiado aquí, para no perderlo
  const res = { subs: 0, jobs: 0, other: 0 };
  const touched = [];
  for (const it of Array.isArray(items) ? items : []) {
    const k = String(it?.id || '');
    const kind = k.slice(0, 2);
    if (!['s:', 'j:', 'm:'].includes(kind) || !it.at || !time(it.at)) continue;
    const localAt = st.ledger[k]?.at ?? st.tomb[k];
    // Gana la fecha más reciente; en un empate exacto se queda lo de la PC.
    if (localAt && time(it.at) <= time(localAt)) continue;
    const id = k.slice(2);
    const count = () => { if (kind === 's:') res.subs++; else if (kind === 'j:') res.jobs++; else res.other++; };
    if (it.deleted) {
      if (kind === 's:') { const i = findIndex(d.subscriptions, id); if (i >= 0) { d.subscriptions.splice(i, 1); count(); } }
      else if (kind === 'j:') { const i = findIndex(d.studio.jobs, id); if (i >= 0) { d.studio.jobs.splice(i, 1); count(); } }
      delete st.ledger[k];
      st.tomb[k] = it.at;
      continue;
    }
    const data = it.data;
    if (data == null || typeof data !== 'object') continue;
    if (kind === 's:') {
      if (Array.isArray(data)) continue;
      const i = findIndex(d.subscriptions, id);
      const old = i >= 0 ? d.subscriptions[i] : null;
      const s = { ...data };
      // «Gasto del estudio» solo existe en la PC.
      if (s.business == null && old?.business != null) s.business = old.business;
      normSub(s);
      if (i >= 0) d.subscriptions[i] = s; else d.subscriptions.push(s);
    } else if (kind === 'j:') {
      if (Array.isArray(data)) continue;
      const i = findIndex(d.studio.jobs, id);
      const old = i >= 0 ? d.studio.jobs[i] : null;
      const j = { ...data };
      // Etapa, estilo, materiales y cliente solo existen en la PC.
      if (old) for (const f of ['stage', 'style', 'materials', 'clientId']) if (j[f] == null && old[f] != null) j[f] = old[f];
      if (j.delivered) j.stage = 'delivered';
      else if (j.stage === 'delivered') delete j.stage;
      normJob(j);
      if (i >= 0) d.studio.jobs[i] = j; else d.studio.jobs.push(j);
    } else if (k === 'm:prices') {
      if (Array.isArray(data)) continue;
      d.studio.prices = { ...DEFAULT_PRICES, ...data };
    } else if (k === 'm:frames') {
      if (!Array.isArray(data)) continue;
      d.studio.frames = data;
    } else continue;
    delete st.tomb[k];
    touched.push([k, it.at]);
    count();
  }
  if (touched.length) {
    linkClients(d);
    const recs = records(d);
    for (const [k, at] of touched) if (recs.has(k)) st.ledger[k] = { h: hash(stable(recs.get(k))), at };
    // linkClients pudo tocar otros pedidos: se fechan ahora.
    refresh(d, now);
    st.rev++;
  }
  return res;
}

// ---------- Peticiones que llegan del iPhone ----------
function randomKey() {
  const b = new Uint8Array(24);
  globalThis.crypto.getRandomValues(b);
  return Array.from(b, x => x.toString(16).padStart(2, '0')).join('');
}
const ok = body => ({ status: 200, body: { ok: true, ...body } });
const fail = (status, message) => ({ status, body: { ok: false, message } });

/// req = { kind: 'pair' | 'rev' | 'sync', key, body }. Devuelve { status, body, changes }.
export function handle(d, req, { pcName = 'PC', now = new Date() } = {}) {
  const st = state(d);
  let body = {};
  if (req.body) { try { body = JSON.parse(req.body); } catch { return fail(400, 'Los datos no llegaron completos. Intenta de nuevo.'); } }
  if (req.kind === 'pair') {
    const device = String(body.device || 'iPhone').slice(0, 60);
    const dev = { id: uuid(), name: device, key: randomKey(), pairedAt: iso(now), lastSync: null };
    st.devices.push(dev);
    return { ...ok({ key: dev.key, pcId: st.id, pcName }), paired: dev };
  }
  const dev = req.key ? st.devices.find(x => x.key === req.key) : null;
  if (!dev) return fail(401, 'Esta PC ya no reconoce tu iPhone. Vuelve a escanear el código en Cuota para PC.');
  if (req.kind === 'rev') {
    refresh(d, now);
    return ok({ rev: rev(d) });
  }
  if (req.kind === 'sync') {
    if (body.format !== FORMAT) return fail(400, 'Actualiza Cuota en el iPhone y en la PC a la versión más nueva.');
    const changes = apply(d, body.items, now);
    dev.lastSync = iso(now);
    if (body.device) dev.name = String(body.device).slice(0, 60);
    return { ...ok({ rev: rev(d), items: payload(d), now: stamp(now) }), changes };
  }
  return fail(404, 'Petición desconocida');
}
