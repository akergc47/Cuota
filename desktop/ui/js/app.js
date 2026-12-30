// Cuota para PC · arranque, guardado, ventanas emergentes y avisos.
import * as C from './core.js';
import * as Y from './sync.js';
import { VIEWS, NAV } from './views.js';
import * as N from './novedades.js';
import * as G from './gcal.js';

const tauri = window.__TAURI__?.core;
const invoke = (cmd, args) => tauri ? tauri.invoke(cmd, args) : Promise.reject(new Error('sin Tauri'));

export const S = {
  data: C.emptyData(),
  route: 'gastos',
  ui: {},            // estado de cada pantalla (filtros, selección, mes del calendario…)
  version: '1.0.0',
  hadFile: false,     // ya había datos guardados al abrir
  updating: false,    // hay una actualización instalándose
};

// ---------- Utilidades de interfaz ----------
export const esc = v => String(v ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
export function money(v, cur) {
  const st = S.data.settings;
  if (st.hideAmounts) return '$ •••';
  cur = cur || st.homeCurrency || 'MXN';
  try {
    return new Intl.NumberFormat('es-MX', { style: 'currency', currency: cur, minimumFractionDigits: st.showCents ? 2 : 0, maximumFractionDigits: st.showCents ? 2 : 0 }).format(v || 0);
  } catch { return `$${(v || 0).toFixed(2)}`; }
}
export const money0 = v => S.data.settings.hideAmounts ? '$ •••' : new Intl.NumberFormat('es-MX', { style: 'currency', currency: S.data.settings.homeCurrency || 'MXN', maximumFractionDigits: 0 }).format(v || 0);
const MES = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
export const MESES = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];
export const DIAS = ['domingo', 'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado'];
export function fDate(d) {
  d = C.parse(d); if (!d) return '';
  const now = new Date();
  return `${d.getDate()} ${MES[d.getMonth()]}${d.getFullYear() !== now.getFullYear() && Math.abs(d - now) > 300 * 86400000 ? ' ' + d.getFullYear() : ''}`;
}
export function fTime(d) { d = C.parse(d); return d ? d.toLocaleTimeString('es-MX', { hour: 'numeric', minute: '2-digit' }) : ''; }
export function fRel(d) {
  const n = C.daysUntil(C.parse(d));
  if (n === 0) return 'Hoy'; if (n === 1) return 'Mañana'; if (n === -1) return 'Ayer';
  return n > 1 ? `En ${n} días` : `Hace ${-n} días`;
}
export const mesCorto = i => MES[i];
export const pl = (n, s, p) => `${n} ${n === 1 ? s : p}`;
export const cap = s => s.charAt(0).toUpperCase() + s.slice(1);
export function bar(pct, color) { return `<div class="bar"><div style="width:${Math.max(0, Math.min(100, pct))}%;${color ? `background:${color}` : ''}"></div></div>`; }
export function stat(label, value, sub = '', hero = false, color = '') {
  return `<div class="p stat${hero ? ' hero' : ''}"><p class="k">${label}</p><p class="v">${value}</p><p class="s"${color && !hero ? ` style="color:${color}"` : ''}>${sub}</p></div>`;
}
export function seg(name, options, current) {
  return `<div class="seg" role="group">${options.map(([v, l]) => `<button class="chip${v === current ? ' on' : ''}" data-act="ui" data-k="${name}" data-v="${v}" aria-pressed="${v === current}">${l}</button>`).join('')}</div>`;
}
export function chips(name, options, current) {
  return `<div class="chips">${options.map(([v, l]) => `<button class="chip${v === current ? ' on' : ''}" data-act="ui" data-k="${name}" data-v="${v}" aria-pressed="${v === current}">${l}</button>`).join('')}</div>`;
}
export const PLUS = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" aria-hidden="true"><path d="M12 5v14M5 12h14"/></svg>';
export function head(eyebrow, title, actions = '') {
  return `<div class="head"><div><p class="eyebrow">${eyebrow}</p><h1>${title}</h1></div><div class="chips">${actions}</div></div>`;
}
export function empty(title, text) { return `<div class="empty"><b>${title}</b>${text}</div>`; }

export function toast(text) {
  const t = document.getElementById('toast');
  t.textContent = text; t.classList.add('on');
  clearTimeout(toast.t); toast.t = setTimeout(() => t.classList.remove('on'), 2600);
}

// ---------- Guardado ----------
let saveTimer = null;
export function save() {
  clearTimeout(saveTimer);
  saveTimer = setTimeout(flush, 350);
}
async function flush() {
  clearTimeout(saveTimer);
  // Si tus datos no se pudieron leer, no se escribe encima hasta que elijas qué hacer.
  if (S.loadFailed) return;
  Y.refresh(S.data, new Date());   // fecha los gastos y pedidos que cambiaron, para el iPhone
  const json = JSON.stringify(S.data);
  if (tauri) {
    try { await invoke('save_data', { json, day: C.dayKey(new Date()) }); } catch (e) { toast('No se pudo guardar: ' + e); }
  } else localStorage.setItem('cuota-data', json);
  gcalSchedule();
}
// Al cerrar la ventana se guarda lo que faltara.
window.addEventListener('beforeunload', () => { if (saveTimer) flush(); });
export function commit() { save(); render(); }

async function load() {
  let raw = '', readError = '';
  try { raw = tauri ? await invoke('load_data') : (localStorage.getItem('cuota-data') || ''); } catch (e) { readError = String(e); }
  S.hadFile = !!raw;
  S.data = C.emptyData();
  if (raw) {
    try { S.data = C.normalize(JSON.parse(raw)); } catch { S.loadFailed = 'damaged'; }
  } else if (readError) S.loadFailed = readError;
  try { S.version = tauri ? await invoke('app_version') : S.version; } catch {}
}
/// Tus datos no se pudieron leer: no se toca el archivo hasta que elijas.
async function loadProblem() {
  const list = await backupList();
  const why = S.loadFailed === 'damaged' ? 'El archivo de tus datos está dañado. Se guardó una copia aparte en la carpeta Respaldos.' : `Windows no dejó leer el archivo de tus datos (${esc(S.loadFailed)}).`;
  modal(`<h2>No se pudieron leer tus datos</h2><p style="margin:0">${why}</p><p class="s">Mientras no elijas, Cuota no guarda nada para no escribir encima.</p>
    ${list.length ? `<p class="k">Respaldos automáticos</p><div class="stack" style="gap:6px">${list.slice(0, 6).map(b => `<button class="line" data-act="backup-load" data-v="${esc(b.name)}" style="width:100%;background:none;border-left:0;border-right:0;border-top:0;color:inherit;cursor:pointer;text-align:left"><span class="grow b">${esc(backupLabel(b))}</span><span class="s">${(b.size / 1024).toFixed(0)} KB</span><span class="link">Restaurar</span></button>`).join('')}</div>` : '<p class="s">No hay respaldos automáticos todavía.</p>'}
    <div class="foot"><button class="btn ghost" data-act="open-folder">Abrir carpeta</button><button class="btn danger" data-act="start-empty">Empezar de cero</button></div>`);
}
export async function backupList() {
  if (!tauri) return [];
  try { return await invoke('list_backups'); } catch { return []; }
}
export function backupLabel(b) {
  const m = /^cuota-(\d{4}-\d{2}-\d{2})\.json$/.exec(b.name);
  if (m) return `Copia del ${fDate(C.fromKey(m[1]))} ${C.fromKey(m[1]).getFullYear()}`;
  if (/^cuota-danado/.test(b.name)) return `Archivo dañado (${fDate(new Date(b.modified * 1000))})`;
  return b.name;
}
/// Lista de respaldos automáticos para restaurar uno.
export async function restoreMenu() {
  const list = await backupList();
  modal(`<h2>Restaurar un respaldo</h2><p class="s">Cuota guarda una copia de cómo estaban tus datos antes del primer cambio de cada día (las últimas 10).</p>
    ${list.length ? `<div class="stack" style="gap:6px">${list.map(b => `<button class="line" data-act="backup-load" data-v="${esc(b.name)}" style="width:100%;background:none;border-left:0;border-right:0;border-top:0;color:inherit;cursor:pointer;text-align:left"><span class="grow b">${esc(backupLabel(b))}</span><span class="s">${(b.size / 1024).toFixed(0)} KB</span><span class="link">Restaurar</span></button>`).join('')}</div>` : '<p class="s">Todavía no hay respaldos. Se crea el primero cuando cambias algo.</p>'}
    <div class="foot"><button class="btn ghost" data-act="open-folder">Abrir carpeta</button><button class="btn" data-act="close">Cerrar</button></div>`);
}
export async function loadBackup(name) {
  let raw;
  try { raw = await invoke('read_backup', { name }); } catch (e) { toast(String(e)); return; }
  applyBackup(raw, backupLabel({ name, modified: Date.now() / 1000 }));
}

// ---------- Pintar ----------
export function render() {
  applyTheme();
  document.getElementById('side').innerHTML = sidebar();
  const v = VIEWS[S.route] || VIEWS.gastos;
  const main = document.getElementById('main');
  const y = window.scrollY;
  main.innerHTML = v();
  window.scrollTo(0, y);
}
export function go(route) { S.route = route; window.scrollTo(0, 0); render(); document.getElementById('main').focus({ preventScroll: true }); }

function sidebar() {
  const item = n => `<button class="${S.route === n.id ? 'on' : ''}${n.id === 'configuracion' ? ' cfg' : ''}" data-act="go" data-v="${n.id}" aria-current="${S.route === n.id ? 'page' : 'false'}"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="${n.d}"/></svg><span>${n.label}</span></button>`;
  return `<div class="brand"><div class="logo">C</div><div><div style="font-weight:800;font-size:17px">Cuota</div><div class="s">Para PC</div></div></div>
  <div class="group">Personal</div>${NAV.filter(n => n.g === 'p').map(item).join('')}
  <div class="group">Estudio</div>${NAV.filter(n => n.g === 'e').map(item).join('')}
  <div class="spacer"></div>${item(NAV.find(n => n.id === 'configuracion'))}`;
}

const BGS = {
  system: null, midnight: ['#0B1026', '#1B1F4B', '#2A1B3D'], aurora: ['#0F2027', '#1D5C63', '#3FA796'], sunset: ['#3A1C71', '#D76D77', '#FFAF7B'],
  ocean: ['#0F2B46', '#1565C0', '#4FC3F7'], forest: ['#0B1F14', '#1E4D2B', '#4C8C4A'], graphite: ['#141414', '#232526', '#414345'],
  // En la PC todo es oscuro: Caramelo es la versión oscura del fondo claro del iPhone.
  candy: ['#2A1F3D', '#3B2A55', '#4A3A6E'], mesh: ['#5B2A86', '#1B98E0', '#F45B69'],
};
/// Fondo de una tarjeta según el acabado elegido (Sólido, Degradado o Vidrio, como en el iPhone).
export function cardBg(hex) {
  const c = /^#[0-9a-f]{6}/i.test(hex || '') ? hex.slice(0, 7) : '#7C5CFF';
  const surf = S.data.settings.surface || 'gradient';
  if (surf === 'solid') return `background:${c};color:${C.textOn(c)}`;
  if (surf === 'glass') return `background:linear-gradient(135deg, ${c}55, ${c}22);color:#fff;border:1px solid ${c}66;backdrop-filter:blur(14px)`;
  return `background:linear-gradient(135deg, ${c}F2, ${shade(c, .72)});color:${C.textOn(c)}`;
}
export const BG_LIST = BGS;
function shade(hex, f) {
  const n = parseInt(hex.slice(1), 16); let r = n >> 16, g = n >> 8 & 255, b = n & 255;
  r = Math.round(r * f); g = Math.round(g * f); b = Math.round(b * f);
  return '#' + [r, g, b].map(x => Math.min(255, x).toString(16).padStart(2, '0')).join('');
}
function applyTheme() {
  const st = S.data.settings;
  const acc = /^#[0-9a-f]{6}$/i.test(st.accentHex || '') ? st.accentHex : '#7C5CFF';
  document.documentElement.style.setProperty('--accent', acc);
  document.documentElement.style.setProperty('--accent2', shade(acc, 0.7));
  const bg = BGS[st.background];
  if (bg) { document.body.classList.add('bg-gradient'); document.body.style.setProperty('--bgimg', `linear-gradient(180deg, ${bg.map(c => shade(c, .55)).join(', ')})`); }
  else { document.body.classList.remove('bg-gradient'); }
  document.body.classList.toggle('bg-live', st.background === 'mesh');
}

// ---------- Ventanas emergentes ----------
let modalClose = null;
export function closeModal() { document.getElementById('modal-root').innerHTML = ''; modalClose = null; }
/// Cerrar por Cancelar, Esc o clic afuera: avisa a quien abrió la ventana (por ejemplo, para invalidar el código QR).
function dismiss() { const fn = modalClose; closeModal(); fn?.(); }
export function modal(html, { wide = false, onClose } = {}) {
  const root = document.getElementById('modal-root');
  root.innerHTML = `<div class="modal-bg" data-act="modal-bg"><div class="modal${wide ? ' wide' : ''}" role="dialog" aria-modal="true">${html}</div></div>`;
  modalClose = onClose || null;
  const first = root.querySelector('input, select, textarea, button');
  first?.focus();
  return root.querySelector('.modal');
}

/// Formulario genérico. fields: [{k, label, type, options, full, help, step, min, show}]
export function form({ title, fields, values = {}, onSave, saveLabel = 'Guardar', extra = '', wide = false, onDelete, deleteLabel = 'Eliminar', live, onClose }) {
  const vals = { ...values };
  const field = f => {
    const v = vals[f.k];
    const id = `f_${f.k}`;
    const cls = `f${f.full ? ' full' : ''}`;
    const help = f.help ? `<span class="s" style="font-weight:500">${f.help}</span>` : '';
    switch (f.type) {
      case 'check': return `<label class="chk${f.full ? ' full' : ''}"><input type="checkbox" id="${id}" data-k="${f.k}" ${v ? 'checked' : ''}> ${f.label}</label>`;
      case 'select': return `<label class="${cls}" for="${id}">${f.label}<select id="${id}" data-k="${f.k}">${f.options.map(([ov, ol]) => `<option value="${esc(ov)}" ${String(ov) === String(v) ? 'selected' : ''}>${esc(ol)}</option>`).join('')}</select>${help}</label>`;
      case 'textarea': return `<label class="${cls}" for="${id}">${f.label}<textarea id="${id}" data-k="${f.k}" placeholder="${esc(f.placeholder || '')}">${esc(v)}</textarea>${help}</label>`;
      case 'color': return `<label class="${cls}" for="${id}">${f.label}<input type="color" id="${id}" data-k="${f.k}" value="${esc(v || '#7C5CFF')}">${help}</label>`;
      case 'html': return `<div class="${f.full ? 'full' : ''}" data-slot="${f.k}">${f.html(vals)}</div>`;
      default: {
        const type = f.type === 'money' || f.type === 'int' ? 'number' : (f.type || 'text');
        const step = f.type === 'money' ? '0.01' : f.type === 'int' ? '1' : (f.step || 'any');
        return `<label class="${cls}" for="${id}">${f.label}<input type="${type}" id="${id}" data-k="${f.k}" value="${esc(v ?? '')}" ${type === 'number' ? `step="${step}" min="${f.min ?? ''}"` : ''} placeholder="${esc(f.placeholder || '')}">${help}</label>`;
      }
    }
  };
  const extraHtml = () => typeof extra === 'function' ? extra(vals) : extra;
  const draw = () => `<h2>${title}</h2><div class="fgrid">${fields.filter(f => !f.show || f.show(vals)).map(field).join('')}</div><div data-extra>${extraHtml()}</div>
    <div class="foot">${onDelete ? `<button class="btn danger" data-act="form-del" style="margin-right:auto">${deleteLabel}</button>` : ''}<button class="btn ghost" data-act="close">Cancelar</button><button class="btn" data-act="form-ok">${saveLabel}</button></div>`;
  const m = modal(draw(), { wide, onClose });
  const read = () => {
    m.querySelectorAll('[data-k]').forEach(el => {
      const f = fields.find(f => f.k === el.dataset.k); if (!f) return;
      if (f.type === 'check') vals[f.k] = el.checked;
      else if (f.type === 'number' || f.type === 'money') vals[f.k] = el.value === '' ? 0 : Number(el.value);
      else if (f.type === 'int') vals[f.k] = parseInt(el.value) || 0;
      else vals[f.k] = el.value;
    });
  };
  const redraw = () => { const focused = document.activeElement?.dataset?.k; m.innerHTML = draw(); if (focused) m.querySelector(`[data-k="${focused}"]`)?.focus(); };
  m.addEventListener('change', () => { read(); live?.(vals); if (fields.some(f => f.show) || live) redraw(); });
  // Al escribir solo se actualiza la cotización de abajo; así no se pierde el cursor.
  m.addEventListener('input', e => {
    if (!live || e.target.tagName === 'TEXTAREA') return;
    read(); live(vals);
    const box = m.querySelector('[data-extra]'); if (box && typeof extra === 'function') box.innerHTML = extraHtml();
  });
  m.addEventListener('click', e => {
    const a = e.target.closest('[data-act]')?.dataset.act;
    if (a === 'form-ok') { read(); if (onSave(vals) !== false) { closeModal(); commit(); } }
    if (a === 'form-del') { confirmBox(`¿${deleteLabel}? No se puede deshacer.`, () => { onDelete(); commit(); }); }
    if (a === 'form-slot') { read(); }
  });
  m.addEventListener('keydown', e => { if (e.key === 'Enter' && e.target.tagName === 'INPUT') { e.preventDefault(); m.querySelector('[data-act=form-ok]').click(); } });
  return { vals, redraw, m, read };
}

export function confirmBox(text, onYes, yes = 'Sí, continuar') {
  modal(`<h2>¿Seguro?</h2><p style="margin:0">${text}</p><div class="foot"><button class="btn ghost" data-act="close">Cancelar</button><button class="btn danger" data-act="confirm-yes">${yes}</button></div>`);
  document.querySelector('[data-act=confirm-yes]').onclick = () => { closeModal(); onYes(); };
}

// ---------- Archivos, enlaces y avisos ----------
export async function openUrl(url) {
  if (!/^https?:\/\//i.test(url || '')) { toast('El enlace debe empezar con https://'); return; }
  if (tauri) { try { await invoke('open_url', { url }); } catch (e) { toast(String(e)); } }
  else window.open(url, '_blank', 'noopener');
}
export async function saveFile(name, content, bom = false) {
  if (tauri) { try { if (await invoke('save_file', { name, content, bom })) toast('Archivo guardado'); } catch (e) { toast('No se pudo guardar: ' + e); } return; }
  const blob = new Blob([(bom ? '\ufeff' : '') + content], { type: 'text/plain' });
  const a = document.createElement('a'); a.href = URL.createObjectURL(blob); a.download = name; a.click();
}
export async function importBackup() {
  // El selector de archivos de la propia ventana: no hace falta otra pieza en la app.
  const raw = await new Promise(res => { const i = document.createElement('input'); i.type = 'file'; i.accept = '.json,application/json'; i.onchange = () => i.files[0] ? i.files[0].text().then(res, () => res(null)) : res(null); i.click(); });
  if (raw) applyBackup(raw, 'ese respaldo');
}
function applyBackup(raw, label) {
  let incoming;
  try { incoming = JSON.parse(raw); } catch { toast('Ese archivo no es un respaldo de Cuota'); return; }
  if (!incoming || typeof incoming !== 'object' || !('subscriptions' in incoming || 'studio' in incoming)) { toast('Ese archivo no es un respaldo de Cuota'); return; }
  const n = (incoming.subscriptions || []).length, j = (incoming.studio?.jobs || []).length;
  const fromPC = !!incoming.pc;
  confirmBox(`Se cargarán ${pl(n, 'gasto', 'gastos')} y ${pl(j, 'encargo', 'encargos')} de ${esc(label)} y reemplazarán los que tienes en la PC.${fromPC ? ' Es un respaldo de la PC: también trae clientes, consumibles, portafolio y tutoriales.' : ' Clientes, consumibles, portafolio y tutoriales de la PC se conservan.'}`, () => {
    const cur = S.data;
    const keepPC = incoming.pc ? incoming.pc : cur.pc;
    // Los datos que solo usa la PC sobreviven al viaje por el iPhone.
    const oldJobs = Object.fromEntries(cur.studio.jobs.map(x => [x.id, x]));
    for (const job of incoming.studio?.jobs || []) C.keepPcFields(job, oldJobs[job.id]);
    const oldSubs = Object.fromEntries(cur.subscriptions.map(x => [x.id, x]));
    for (const s of incoming.subscriptions || []) if (s.business == null && oldSubs[s.id]?.business) s.business = true;
    // La vinculación con el iPhone es de esta PC: no se pierde al restaurar.
    if (cur.pc?.sync) keepPC.sync = cur.pc.sync;
    incoming.pc = keepPC;
    S.data = C.normalize(incoming);
    S.loadFailed = false;
    commit();
    toast('Respaldo cargado');
  }, 'Cargar respaldo');
}
// ---------- Google Calendar ----------
// Manda cobros y pedidos al calendario «Cuota» de Google (ver gcal.js). Cada evento tiene un
// identificador fijo: aunque el iPhone también esté conectado, nunca se repite.
export const GCAL = { status: null, working: false, again: false, error: '', timer: null };
const gcall = (method, url, body) => invoke('gcal_request', { method, url, body });
export async function gcalStatus() {
  if (!tauri) return;
  try { GCAL.status = await invoke('gcal_status'); } catch { GCAL.status = null; }
}
export function gcalSchedule(delay = 2500) {
  if (!GCAL.status?.connected || S.loadFailed) return;
  clearTimeout(GCAL.timer);
  GCAL.timer = setTimeout(() => gcalSync(), delay);
}
export async function gcalSync(full = false) {
  if (!tauri || !GCAL.status?.connected || S.loadFailed) return 0;
  if (GCAL.working) { GCAL.again = true; return 0; }
  GCAL.working = true;
  if (S.route === 'configuracion' && !document.querySelector('.modal')) render();
  let n = 0;
  const before = JSON.stringify(S.data.pc.gcal || {});
  try {
    Y.refresh(S.data, new Date());
    n = await G.sync(S.data, gcall, { full });
    GCAL.error = '';
  } catch (e) {
    GCAL.error = String(e?.message || e);
    if (/Conecta tu cuenta|venció o se quitó/.test(GCAL.error)) await gcalStatus();
  } finally {
    GCAL.working = false;
  }
  if (JSON.stringify(S.data.pc.gcal || {}) !== before) save();
  if (S.route === 'configuracion' && !document.querySelector('.modal')) render();
  if (GCAL.again) { GCAL.again = false; gcalSchedule(500); }
  return n;
}
export async function gcalConnect() {
  if (!tauri) { toast('Disponible en la app de Windows'); return; }
  toast('Se abrió tu navegador: entra con tu cuenta de Google y acepta los permisos');
  try {
    await invoke('gcal_connect');
    await gcalStatus();
    S.data.pc.gcal = { done: {} };
    const n = await gcalSync(true);
    toast(GCAL.error ? 'Conectado, pero: ' + GCAL.error : `Google Calendar conectado${n ? ` · ${n} eventos enviados` : ''}`);
  } catch (e) { toast(String(e)); }
  render();
}
export async function gcalDisconnect() {
  try { await invoke('gcal_disconnect'); } catch {}
  await gcalStatus();
  S.data.pc.gcal = { done: {} };
  save();
  render();
  toast('Google Calendar desconectado en esta PC');
}

// ---------- Sincronización con el iPhone (misma red Wi-Fi) ----------
// La PC queda escuchando mientras Cuota está abierta. El iPhone vinculado pregunta cada
// pocos segundos y, cuando algo cambió en cualquiera de los dos, se intercambian los cambios.
export const LINK = { info: null, error: '', onPaired: null };
const DEVICE_LABEL = d => d.name || 'iPhone';

export async function startSync() {
  if (!tauri || startSync.on || S.loadFailed) return;
  startSync.on = true;
  const st = Y.state(S.data);
  try { LINK.info = await invoke('sync_start', { pcId: st.id }); LINK.error = ''; }
  catch (e) { LINK.error = String(e); }
  const ev = window.__TAURI__?.event;
  if (!ev) return;
  await ev.listen('pc-sync-request', async e => {
    const req = e.payload || {};
    let r;
    try { r = Y.handle(S.data, req, { pcName: LINK.info?.name || 'PC', now: new Date() }); }
    catch (err) { r = { status: 500, body: { ok: false, message: 'La PC no pudo leer los cambios: ' + err } }; }
    try { await invoke('sync_reply', { id: req.id, status: r.status, body: JSON.stringify(r.body) }); } catch {}
    if (req.kind === 'pair' && r.status === 200) { save(); LINK.onPaired?.(r.paired); return; }
    if (req.kind === 'sync' && r.status === 200) {
      save();
      const n = r.changes.subs + r.changes.jobs + r.changes.other;
      if (n) {
        const parts = [];
        if (r.changes.subs) parts.push(pl(r.changes.subs, 'gasto', 'gastos'));
        if (r.changes.jobs) parts.push(pl(r.changes.jobs, 'pedido', 'pedidos'));
        if (r.changes.other && !parts.length) parts.push('precios del estudio');
        toast(`Llegaron cambios del iPhone: ${parts.join(' y ')}`);
        if (!document.querySelector('.modal')) render();
      } else if (S.route === 'configuracion' && !document.querySelector('.modal')) render();
    }
  });
}

export function unpairPhone(id) {
  const st = Y.state(S.data);
  st.devices = st.devices.filter(d => d.id !== id);
  commit();
  toast('Ese iPhone ya no se sincroniza con esta PC');
}
export const pairedPhones = () => Y.state(S.data).devices;

export async function linkPhone(ip) {
  if (!tauri) { toast('La sincronización con el iPhone funciona en la app de Windows'); return; }
  let info;
  try { info = await invoke('link_qr', { ip: ip || null }); } catch (e) { modal(`<h2>No se pudo abrir la conexión</h2><p style="margin:0">${esc(String(e))}</p><p class="s">Revisa que la PC esté conectada al Wi-Fi o por cable.</p><div class="foot"><button class="btn" data-act="close">Cerrar</button></div>`); return; }
  const stop = () => { invoke('link_qr_stop').catch(() => {}); LINK.onPaired = null; };
  const m = modal(`<h2>Vincular tu iPhone</h2>
    <div style="display:flex;gap:20px;flex-wrap:wrap;align-items:center">
      <div style="background:#fff;border-radius:16px;padding:10px;flex:none" role="img" aria-label="Código QR para vincular el iPhone">${info.qr_svg.replace(/<\?xml[^>]*>/, '').replace('<svg', '<svg style="width:230px;height:230px;display:block"')}</div>
      <div class="stack grow" style="min-width:220px;gap:8px">
        <p style="margin:0"><b>1.</b> Conecta el iPhone y la PC a la misma red Wi-Fi.</p>
        <p style="margin:0"><b>2.</b> En Cuota del iPhone abre <b>Configuración › Sincronizar con PC</b> y escanea este código. También puedes escanearlo con la cámara.</p>
        <p style="margin:0"><b>3.</b> Toca <b>Vincular con esta PC</b>. Solo se hace una vez: después, cada gasto o pedido que agregues o cambies en uno aparece solo en el otro.</p>
        <p class="s" id="link-status">Esperando al iPhone… El código sirve una vez y dura 15 minutos.</p>
        <p class="s">Si Windows pregunta por el Firewall, permite el acceso en redes privadas.</p>
        <p class="s">Dirección de la PC: ${esc(info.ip)}:${info.port}${info.others.length ? ` · <button class="link" data-act="link-other" data-v="${esc(info.others[0])}">Probar con ${esc(info.others[0])}</button>` : ''}</p>
      </div></div>
    <div class="foot"><button class="btn ghost" data-act="close">Cerrar</button></div>`, { wide: true, onClose: stop });
  m.querySelector('[data-act=link-other]')?.addEventListener('click', e => { e.stopPropagation(); stop(); linkPhone(e.target.dataset.v); });
  LINK.onPaired = dev => {
    LINK.onPaired = null;
    closeModal();
    modal(`<h2>Listo, ${esc(DEVICE_LABEL(dev))} quedó vinculado</h2><p style="margin:0">Desde ahora tus gastos, pagos, dibujos y tatuajes se pasan solos entre el iPhone y la PC cada vez que cambias algo, mientras los dos estén en el mismo Wi-Fi y Cuota esté abierta aquí.</p><p class="s">Si cambias lo mismo en los dos, se queda el cambio más reciente. El ahorro y la configuración se quedan en cada equipo.</p><div class="foot"><button class="btn" data-act="close">Entendido</button></div>`);
    render();
  };
}
export function exportBackup() {
  saveFile(`cuota-${C.dayKey(new Date())}.json`, JSON.stringify(S.data, null, 2));
}
export async function notify(title, body) {
  if (tauri) { try { await invoke('notify', { title, body }); } catch {} }
  else if ('Notification' in window && Notification.permission === 'granted') new Notification(title, { body });
}
export async function call(cmd, args) { return invoke(cmd, args); }
export const isApp = !!tauri;

// Revisa cada 30 minutos qué toca avisar (cobros, citas, entregas y restocks).
function checkAlerts() {
  const d = S.data, st = d.settings, now = new Date();
  if (st.notificationsEnabled === false) return;
  const seen = d.pc.notified; let changed = false;
  const once = (key, title, body) => { if (seen[key]) return; seen[key] = C.iso(now); changed = true; notify(title, body); };
  const hour = now.getHours();
  if (hour >= (st.reminderHour ?? 9)) {
    const days = (st.reminderDays || [7, 3, 1]), today = C.dayKey(now);
    for (const s of d.subscriptions) {
      if (s.status !== 'active' || s.remindersEnabled === false) continue;
      // Prueba gratis por terminar (como en el iPhone): 2 días antes y el último día.
      if (s.isTrial && s.trialEndDate) {
        const left = C.daysUntil(C.parse(s.trialEndDate), now);
        if (left >= 0 && left <= 2) once(`trial${left}-${s.id}-${C.dayKey(C.parse(s.trialEndDate))}`, `La prueba de ${s.name} termina ${left === 0 ? 'hoy' : left === 1 ? 'mañana' : 'en 2 días'}`, 'Si no la vas a usar, cancélala antes de que se cobre.');
      }
      const du = C.due(s, now); if (!du) continue;
      const n = C.daysUntil(du.date, now);
      // Los vencidos se recuerdan una vez al día, hasta que los marques como pagados.
      if (du.overdue) once(`venc-${s.id}-${C.dayKey(du.date)}-${today}`, `${s.name} está vencido`, `El cobro del ${fDate(du.date)} sigue sin marcarse como pagado.`);
      else if (n === 0 && st.remindOnDay !== false) once(`hoy-${s.id}-${C.dayKey(du.date)}`, `${s.name} se cobra hoy`, money(C.chargeAmount(s, du.date), s.currency));
      else if ((s.customReminderDays || days).includes(n)) once(`pre${n}-${s.id}-${C.dayKey(du.date)}`, `${s.name} se cobra en ${n} ${n === 1 ? 'día' : 'días'}`, `${money(C.chargeAmount(s, du.date), s.currency)} · ${fDate(du.date)}`);
    }
    // Resumen de la semana los lunes.
    if (now.getDay() === 1) {
      const L = new C.Ledger(d, now), ws = C.sod(now), week = L.charges(ws, C.addDays(ws, 7)).filter(c => c.state !== 'paid');
      if (week.length) once(`semana-${today}`, `Esta semana: ${pl(week.length, 'cobro', 'cobros')}`, `${money(week.reduce((t, c) => t + c.home, 0))} en total · ${week.slice(0, 3).map(c => c.sub.name).join(', ')}${week.length > 3 ? '…' : ''}`);
    }
  }
  if (d.pc.notifyStudio !== false) for (const j of d.studio.jobs) {
    if (j.delivered || j.stage === 'quote') continue;
    const at = C.parse(j.date); const mins = (at - now) / 60000;
    const what = j.kind === 'tattoo' ? 'Cita de tatuaje' : 'Entrega de dibujo';
    if (C.daysUntil(at, now) === 1 && hour >= 9) once(`job1-${j.id}-${C.dayKey(at)}`, `${what} mañana`, `${C.jobTitle(j)} · ${j.client || 'Cliente'}${j.kind === 'tattoo' ? ' · ' + fTime(at) : ''}`);
    if (j.kind === 'tattoo' && mins > 0 && mins <= 60) once(`job0-${j.id}-${C.dayKey(at)}`, 'Cita en menos de una hora', `${C.jobTitle(j)} · ${j.client || 'Cliente'} · ${fTime(at)}`);
  }
  if (d.pc.notifyRestock !== false) for (const c of d.pc.consumables) {
    if (c.qty < c.min) once(`min-${c.id}-${C.dayKey(now)}`, `${c.name} está por agotarse`, `Quedan ${c.qty}; tu mínimo es ${c.min}.`);
    if (c.nextRestock && C.daysUntil(C.parse(c.nextRestock), now) === 1) once(`rs-${c.id}-${C.dayKey(C.parse(c.nextRestock))}`, `Restock de ${c.name} mañana`, c.cost ? `Costo aproximado ${money(c.cost)}` : '');
  }
  // Limpia avisos de hace más de 60 días.
  for (const k of Object.keys(seen)) if (now - C.parse(seen[k]) > 60 * C.DAY) { delete seen[k]; changed = true; }
  if (changed) save();
}

// Tipos de cambio (las mismas fuentes que en iPhone).
export async function refreshRates(force = false) {
  const r = S.data.rates;
  if (!force && r.updated && new Date() - C.parse(r.updated) < 12 * 3600_000) return;
  for (const url of ['https://open.er-api.com/v6/latest/USD', 'https://api.frankfurter.app/latest?from=USD']) {
    try {
      const res = await fetch(url); if (!res.ok) continue;
      const j = await res.json();
      const rates = j.rates; if (!rates) continue;
      rates.USD = 1;
      S.data.rates = { rates, updated: C.iso(new Date()) };
      save(); if (force) { toast('Tipos de cambio actualizados'); render(); }
      return;
    } catch {}
  }
  if (force) toast('No se pudieron descargar los tipos de cambio');
}

// ---------- Actualizaciones ----------
const mb = n => `${(n / 1048576).toFixed(n < 1048576 ? 2 : 1)} MB`;
const newsList = items => `<ul class="news">${items.map(t => `<li>${esc(t)}</li>`).join('')}</ul>`;

// Busca versiones nuevas en GitHub y, si hay, ofrece instalarla desde aquí.
export async function checkUpdates(manual = false) {
  if (!tauri) { if (manual) toast('Disponible en la app de Windows'); return; }
  if (S.updating) return;
  if (manual) toast('Buscando actualizaciones…');
  let c;
  try { c = await invoke('update_check'); } catch (e) { if (manual) toast(String(e)); return; }
  if (!c.available) { if (manual) toast(`Tienes la versión más nueva (${S.version})`); return; }
  if (document.querySelector('.modal') && !manual) return;
  if (c.kind === 'pagina') {
    modal(`<h2>Hay una versión nueva</h2><p style="margin:0">Cuota para PC ${esc(c.version)} está lista. Tienes la ${esc(S.version)}.</p><p class="s">Esta versión se descarga desde GitHub.</p><div class="foot"><button class="btn ghost" data-act="close">Después</button><button class="btn" data-act="upd-page">Descargar</button></div>`);
    document.querySelector('[data-act=upd-page]').onclick = () => { closeModal(); openUrl(c.page); };
    return;
  }
  const what = c.kind === 'parche' ? `Solo se descargan los cambios: ${mb(c.size)}.` : `Descarga de ${mb(c.size)}.`;
  modal(`<h2>Hay una versión nueva</h2><p style="margin:0">Cuota para PC ${esc(c.version)} está lista. Tienes la ${esc(S.version)}.</p>${c.notes?.length ? `<p class="k" style="margin:14px 0 4px">Qué trae</p>${newsList(c.notes)}` : ''}<p class="s">${what} Cuota se cierra y se vuelve a abrir sola; tus datos no se tocan.</p><div class="foot"><button class="btn ghost" data-act="close">Después</button><button class="btn" data-act="upd-now">Actualizar ahora</button></div>`);
  document.querySelector('[data-act=upd-now]').onclick = () => installUpdate(c);
}

async function installUpdate(c) {
  S.updating = true;
  await flush();
  modal(`<h2>Actualizando a la ${esc(c.version)}</h2><p class="s" id="upd-txt" style="margin:6px 0 10px">Descargando…</p><div class="bar"><div id="upd-bar" style="width:0%"></div></div><p class="s" style="margin-top:12px">No cierres Cuota; se va a cerrar y abrir sola en unos segundos.</p>`);
  const ev = window.__TAURI__?.event;
  let un = null;
  try {
    un = ev ? await ev.listen('update-progress', e => {
      const p = e.payload || {}, t = document.getElementById('upd-txt'), b = document.getElementById('upd-bar');
      if (p.done) { if (t) t.textContent = 'Listo. Abriendo la versión nueva…'; if (b) b.style.width = '100%'; return; }
      const pct = p.total ? Math.round(p.got / p.total * 100) : 0;
      if (b) b.style.width = pct + '%';
      if (t) t.textContent = pct >= 100 ? 'Instalando…' : `Descargando… ${mb(p.got)} de ${mb(p.total)}`;
    }) : null;
  } catch {}
  try {
    await invoke('update_install');
  } catch (e) {
    S.updating = false; un?.();
    modal(`<h2>No se pudo actualizar</h2><p style="margin:0">${esc(String(e))}</p><p class="s">Tu versión actual sigue igual. Puedes intentarlo otra vez o descargarla desde GitHub.</p><div class="foot"><button class="btn ghost" data-act="close">Cerrar</button><button class="btn" data-act="upd-page">Abrir GitHub</button></div>`);
    document.querySelector('[data-act=upd-page]').onclick = () => { closeModal(); openUrl(c.page); };
  }
}

// Novedades al abrir la primera vez después de actualizar.
function whatsNew() {
  const pc = S.data.pc, seen = pc.lastSeenVersion;
  if (seen === S.version || S.version === '1.0.0') return;
  pc.lastSeenVersion = S.version; save();
  if (!seen && !S.hadFile) return;          // primera vez que se abre: nada que comparar
  const list = seen ? N.since(seen, S.version) : [N.current(S.version)];
  if (!list.length) return;
  showNews(list, `Novedades de Cuota ${S.version}`);
}
export function showNews(list, title) {
  modal(`<h2>${esc(title)}</h2>${list.map((n, i) => `${list.length > 1 ? `<p class="k" style="margin:${i ? 14 : 4}px 0 4px">Versión ${esc(n.version)}</p>` : ''}${newsList(n.cambios)}`).join('')}<div class="foot"><button class="btn" data-act="close">Entendido</button></div>`);
}
export const novedades = N;

// ---------- Eventos globales ----------
import { ACTIONS, CHANGES } from './views.js';
document.addEventListener('change', e => {
  const k = e.target.dataset?.actChange;
  if (k && CHANGES[k]) CHANGES[k](e.target, e);
});
document.addEventListener('click', e => {
  const el = e.target.closest('[data-act]');
  if (!el) return;
  const act = el.dataset.act;
  if (S.updating && (act === 'modal-bg' || act === 'close')) return;
  if (act === 'modal-bg') { if (e.target === el) dismiss(); return; }
  if (act === 'close') { dismiss(); return; }
  if (act === 'go') { go(el.dataset.v); return; }
  if (act === 'go-close') { closeModal(); go(el.dataset.v); return; }
  if (act === 'ui') { S.ui[el.dataset.k] = el.dataset.v; render(); return; }
  const fn = ACTIONS[act];
  if (fn) { e.preventDefault(); fn(el, e); }
});
document.addEventListener('input', e => {
  const k = e.target.dataset?.search;
  if (k) {
    S.ui[k] = e.target.value;
    const pos = e.target.selectionStart;
    render();
    const el = document.querySelector(`[data-search="${k}"]`);
    if (el) { el.focus(); el.setSelectionRange(pos, pos); }
  }
});
document.addEventListener('keydown', e => { if (e.key === 'Escape' && document.querySelector('.modal') && !S.updating) dismiss(); });
// Sin el menú del navegador (Atrás, Actualizar, Imprimir…): solo en campos de texto, para copiar y pegar.
document.addEventListener('contextmenu', e => { if (!e.target.closest('input, textarea, [contenteditable]') && !e.defaultPrevented) e.preventDefault(); });

(async () => {
  await load();
  if (!S.loadFailed) Y.refresh(S.data, new Date());
  render();
  if (S.loadFailed) loadProblem(); else whatsNew();
  startSync();
  gcalStatus().then(() => gcalSchedule(3000));
  setInterval(() => gcalSchedule(0), 30 * 60_000);
  refreshRates();
  checkAlerts();
  setInterval(checkAlerts, 30 * 60_000);
  setInterval(() => { if (!document.querySelector('.modal')) render(); }, 10 * 60_000);
  if (S.data.pc.autoUpdates !== false) {
    setTimeout(() => checkUpdates(false), 4000);
    setInterval(() => checkUpdates(false), 6 * 3600_000);
  }
})();
