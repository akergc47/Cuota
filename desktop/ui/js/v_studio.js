// Pantallas del Estudio: Pedidos y citas, Clientes, Cobros, Consumibles, Costos y ganancias, Tutoriales.
import * as C from './core.js';
import { S, pl, esc, money, money0, fDate, fTime, fRel, MESES, DIAS, cap, mesCorto, bar, stat, seg, chips, PLUS, head, empty, toast, commit, save, render, go, modal, closeModal, form, confirmBox, openUrl } from './app.js';
import { monthsBack, hbars, salesCounts } from './v_personal.js';
import { photoGrid, photoUrl, PH, releasePhotos } from './fotos.js';
import { addJobToPortfolio, clientPortfolio } from './v_portafolio.js';

const D = () => S.data;
const P = () => S.data.studio.prices;
const jobById = id => D().studio.jobs.find(j => j.id === id);
const clientById = id => D().pc.clients.find(c => c.id === id);
const KIND = { drawing: ['Dibujo', 'var(--sky)'], tattoo: ['Tatuaje', 'var(--pink)'] };
const stageLabel = k => C.STAGES.find(s => s[0] === k)?.[1] || k;

export function contactUrl(c) {
  if (!c) return '';
  const digits = (c.phone || c.handle || '').replace(/\D/g, '');
  const h = (c.handle || '').replace(/^@/, '').trim();
  if (c.channel === 'whatsapp' && digits.length >= 8) return `https://wa.me/${digits.length === 10 ? '52' + digits : digits}`;
  if (c.channel === 'instagram' && h) return `https://instagram.com/${encodeURIComponent(h)}`;
  if (c.channel === 'messenger' && h) return `https://m.me/${encodeURIComponent(h)}`;
  return '';
}
const contactBtn = (c, sm = true) => { const u = contactUrl(c); return u ? `<button class="btn ${sm ? 'sm' : ''}" data-act="open-url" data-url="${esc(u)}">Abrir ${esc(C.CHANNELS[c.channel])}</button>` : ''; };

// ================= PEDIDOS =================
function jobCard(j) {
  const [kl, kc] = KIND[j.kind], pct = C.percent(j), when = C.parse(j.date);
  const dt = j.stage === 'quote' ? 'Sin confirmar' : `${C.sameDay(when, new Date()) ? 'Hoy' : fDate(when)}${j.kind === 'tattoo' ? ' · ' + fTime(when) : ''}`;
  return `<button class="job" data-act="job" data-id="${j.id}"><div style="display:flex;flex-wrap:wrap;justify-content:space-between;gap:2px 6px"><span style="font-size:11px;font-weight:700;color:${kc}">${kl}${j.style ? ' · ' + esc(j.style) : ''}</span><span class="s"${C.jobOverdue(j) ? ' style="color:var(--bad)"' : ''}>${dt}</span></div>
    <div class="b" style="font-size:13px">${esc(C.jobTitle(j))}</div><p class="s">${esc(j.client || 'Cliente')} · ${esc(C.CHANNELS[j.channel] || '')}</p>
    ${j.pcPhotos?.length ? `<span class="jthumbs">${j.pcPhotos.slice(0, 3).map(n => `<img src="${esc(photoUrl(n, true))}" alt="" loading="lazy" onerror="this.remove()">`).join('')}${j.pcPhotos.length > 3 ? `<small>+${j.pcPhotos.length - 3}</small>` : ''}</span>` : ''}
    <div style="display:flex;flex-wrap:wrap;justify-content:space-between;gap:0 6px;font-size:12px"><b>${money0(j.total)}</b><span class="s">${pct}% pagado</span></div>${bar(pct, pct === 100 ? 'var(--ok)' : '')}</button>`;
}
function quickQuote() {
  const q = S.ui.qq || (S.ui.qq = { kind: 'drawing', faces: 1, color: true, days: 14, size: 1, hours: 2, add: false, rem: false, imp: false });
  q.kind = S.ui.qqKind || q.kind;
  const j = C.normJob({ kind: q.kind, faces: q.faces, color: q.color, size: Number(q.size), hours: q.hours, addSomething: q.add, removeSomething: q.rem, improve: q.imp, date: C.iso(C.addDays(new Date(), Number(q.days))) });
  const r = C.quote(j, P());
  const sel = (k, opts) => `<select data-act-change="qq" data-k="${k}" aria-label="${k}" style="min-height:34px">${opts.map(([v, l]) => `<option value="${v}" ${String(q[k]) === String(v) ? 'selected' : ''}>${l}</option>`).join('')}</select>`;
  const chk = (k, l) => `<label class="chk" style="min-height:26px;font-size:12px"><input type="checkbox" data-act-change="qq" data-k="${k}" ${q[k] ? 'checked' : ''}>${l}</label>`;
  return `<section class="p stack" style="gap:10px"><h2 class="h">Cotizador rápido</h2>${seg('qqKind', [['drawing', 'Dibujo'], ['tattoo', 'Tatuaje']], q.kind)}
    ${q.kind === 'drawing' ? `<div class="grid g2" style="gap:8px">${sel('faces', [1, 2, 3, 4, 5, 6].map(n => [n, `${n} ${n === 1 ? 'rostro' : 'rostros'}`]))}${sel('color', [[true, 'A color'], [false, 'Blanco y negro']])}${sel('days', [[0, 'Para hoy'], [2, 'En 2 días'], [5, 'En 5 días'], [7, 'En una semana'], [14, 'En 2 semanas']])}</div>${chk('add', 'Agregar algo')}${chk('rem', 'Quitar algo')}${chk('imp', 'Mejorar imagen')}`
      : `<div class="grid g2" style="gap:8px">${sel('size', C.TATTOO_SIZES.map((l, i) => [i, l]))}${sel('hours', [1, 2, 3, 4, 5, 6, 8].map(n => [n, `${n} h`]))}${sel('color', [[true, 'A color'], [false, 'Negro']])}</div>`}
    ${r.lines.filter(l => l.amount != null).map(l => `<div style="display:flex;justify-content:space-between;font-size:13px"><span>${esc(l.label)}</span><b${/Urgente/.test(l.label) ? ' style="color:var(--warn)"' : ''}>${l.extra ? '+' : ''}${money0(l.amount)}</b></div>`).join('')}
    <div style="height:1px;background:rgba(255,255,255,.08)"></div><div style="display:flex;justify-content:space-between;align-items:baseline"><span class="k">Total</span><span style="font-size:26px;font-weight:800">${money0(r.total)}</span></div>
    <button class="btn" data-act="qq-save">Guardar como pedido</button></section>`;
}
function vPedidos() {
  const d = D(), now = new Date(), f = S.ui.pKind || 'all';
  const jobs = d.studio.jobs.filter(j => f === 'all' || j.kind === f);
  const earned = C.studioIncome(d, C.monthStart(now), C.addMonths(C.monthStart(now), 1));
  const active = d.studio.jobs.filter(j => j.stage !== 'quote');
  const toCollect = active.reduce((t, j) => t + C.remaining(j), 0);
  const quotes = d.studio.jobs.filter(j => j.stage === 'quote').length;
  const ws = C.weekStart(now), we = C.addDays(ws, 7);
  const weekDel = d.studio.jobs.filter(j => !j.delivered && j.stage !== 'quote' && C.parse(j.date) >= ws && C.parse(j.date) < we);
  const cutoff = C.addDays(now, -30);
  const cols = C.STAGES.map(([k, l]) => {
    let list = jobs.filter(j => j.stage === k);
    if (k === 'delivered') list = list.filter(j => (C.parse(j.deliveredDate) || C.parse(j.date)) >= cutoff || C.remaining(j) > 0).sort((a, b) => C.parse(b.date) - C.parse(a.date));
    else list.sort((a, b) => C.parse(a.date) - C.parse(b.date));
    return `<div class="col"><div style="display:flex;justify-content:space-between"><h2 class="h" style="font-size:13px">${l}</h2><span class="s">${list.length}</span></div>${list.map(jobCard).join('') || '<p class="s" style="padding:8px 2px">—</p>'}</div>`;
  }).join('');
  const next = d.studio.jobs.filter(j => !j.delivered && j.stage !== 'quote' && C.parse(j.date) >= C.sod(now)).sort((a, b) => C.parse(a.date) - C.parse(b.date)).slice(0, 5);
  const cites = `<section class="p stack" style="gap:10px"><h2 class="h">Próximas citas y entregas</h2>${next.length ? next.map(j => { const x = C.parse(j.date); return `<button data-act="job" data-id="${j.id}" style="display:flex;gap:10px;align-items:center;background:none;border:0;color:inherit;text-align:left;cursor:pointer;padding:0"><div class="datebox"><small>${mesCorto(x.getMonth())}</small><b>${x.getDate()}</b></div><div class="grow"><div class="b" style="font-size:13px">${j.kind === 'tattoo' ? `Cita ${fTime(x)}` : 'Entrega'} · ${esc(j.client || 'Cliente')}</div><p class="s ell">${esc(C.jobTitle(j))}</p></div></button>`; }).join('') : '<p class="s">Nada agendado.</p>'}<button class="btn ghost sm" data-act="go" data-v="calendario">Ver calendario</button></section>`;
  const body = d.studio.jobs.length ? `<div class="kan">${cols}</div>` : `<div class="p">${empty('Aún no tienes pedidos', 'Usa el cotizador o «Nuevo pedido» para empezar. Si ya los tienes en tu iPhone, impórtalos desde Configuración.')}</div>`;
  return head('Estudio', 'Pedidos y citas', `<button class="btn ghost" data-act="frames">Cuadros en stock</button><button class="btn ghost" data-act="prices">Precios</button><button class="btn" data-act="job-new">${PLUS}Nuevo pedido</button>`)
    + `<div class="grid g4">${stat('Ganado este mes', money(earned), cap(MESES[now.getMonth()]), true)}${stat('Por cobrar', money(toCollect), pl(active.filter(j => C.remaining(j) > 0).length, 'pedido', 'pedidos'))}${stat('Cotizaciones', quotes, 'Sin anticipo todavía', false, '#FFC069')}${stat('Esta semana', weekDel.length, `${weekDel.filter(j => C.sameDay(C.parse(j.date), now)).length} hoy`, false, 'var(--sky)')}</div>`
    + `<div class="row"><div class="stack" style="flex:3 1 560px">${chips('pKind', [['all', 'Todo'], ['drawing', 'Dibujos'], ['tattoo', 'Tatuajes']], f)}${body}</div><div class="stack" style="flex:1 1 260px;gap:16px">${quickQuote()}${cites}</div></div>`;
}

/// Formulario de pedido con cotización en vivo.
export function newJobForm(preset = {}) {
  const j = C.normJob({ kind: 'drawing', date: C.iso(C.noon(C.addDays(new Date(), 14))), stage: 'quote', ...preset });
  if (preset.date && preset.kind === 'tattoo') { const x = C.parse(j.date); x.setHours(16, 0, 0, 0); j.date = C.iso(x); }
  jobForm(j, true);
}
function localDT(d) { const x = C.parse(d); const p = n => String(n).padStart(2, '0'); return `${x.getFullYear()}-${p(x.getMonth() + 1)}-${p(x.getDate())}T${p(x.getHours())}:${p(x.getMinutes())}`; }
function jobForm(j, isNew) {
  const d = D(), frames = d.studio.frames;
  const frameOpts = [['', 'Sin cuadro'], ...frames.map(f => [f.id, `${C.frameLabel(f)} · ${Math.max(0, f.quantity - C.reservedFrames(d.studio, f.id, j.id))} disponibles${f.price ? ' · ' + money0(f.price) : ''}`]), ['custom', 'Medida especial']];
  const v = {
    kind: j.kind, name: j.name, clientId: j.clientId || (isNew ? '' : ''), newClient: '', channel: j.channel, handle: j.handle,
    date: localDT(j.date), stage: j.stage, faces: j.faces, color: j.color, addSomething: j.addSomething, removeSomething: j.removeSomething, improve: j.improve,
    frame: j.frameID || (j.frameSize ? 'custom' : ''), frameSize: j.frameID ? '' : j.frameSize, size: String(j.size), hours: j.hours, bodyPlace: j.bodyPlace, style: j.style,
    manual: !isNew && j.total > 0 && j.total !== C.quote(j, P(), new Date(), true, frames.find(f => f.id === j.frameID)?.price || 0).total, total: j.total, materials: j.materials || 0, notes: j.notes, deposit: 0,
  };
  const toJob = x => {
    const f = frames.find(f => f.id === x.frame);
    return { ...j, kind: x.kind, faces: Math.max(1, parseInt(x.faces) || 1), color: x.color === true || x.color === 'true', addSomething: x.addSomething, removeSomething: x.removeSomething, improve: x.improve,
      size: Number(x.size), hours: Math.max(1, parseInt(x.hours) || 1), bodyPlace: x.bodyPlace, date: C.iso(new Date(x.date || Date.now())),
      frameID: f ? f.id : null, frameSize: f ? C.frameLabel(f) : (x.frame === 'custom' ? x.frameSize : '') };
  };
  const calc = x => { const jj = toJob(x); const f = frames.find(f => f.id === x.frame); return C.quote(jj, P(), new Date(), true, f?.price || 0); };
  form({
    title: isNew ? 'Nuevo pedido' : 'Editar pedido', values: v, wide: true,
    fields: [
      { k: 'kind', label: 'Tipo', type: 'select', options: [['drawing', 'Dibujo'], ['tattoo', 'Tatuaje']] },
      { k: 'stage', label: 'Etapa', type: 'select', options: C.STAGES },
      { k: 'clientId', label: 'Cliente', type: 'select', options: [['', 'Nuevo cliente…'], ...[...d.pc.clients].sort((a, b) => a.name.localeCompare(b.name, 'es')).map(c => [c.id, c.name])] },
      { k: 'newClient', label: 'Nombre del cliente nuevo', show: x => !x.clientId },
      { k: 'channel', label: 'Contacto por', type: 'select', options: Object.entries(C.CHANNELS), show: x => !x.clientId },
      { k: 'handle', label: 'Número o usuario', show: x => !x.clientId },
      { k: 'date', label: 'Cita o fecha de entrega', type: 'datetime-local' },
      { k: 'name', label: 'Título (opcional)', placeholder: 'Ej. Rosa fine line' },
      { k: 'faces', label: 'Rostros', type: 'int', min: 1, show: x => x.kind === 'drawing' },
      { k: 'color', label: 'Color', type: 'select', options: [[true, 'A color'], [false, 'Blanco y negro']], show: x => x.kind === 'drawing' },
      { k: 'frame', label: 'Cuadro', type: 'select', options: frameOpts, show: x => x.kind === 'drawing' },
      { k: 'frameSize', label: 'Medida especial', placeholder: 'Ej. 50 × 70 cm', show: x => x.kind === 'drawing' && x.frame === 'custom' },
      { k: 'addSomething', label: 'Agregar algo', type: 'check', show: x => x.kind === 'drawing' },
      { k: 'removeSomething', label: 'Quitar algo', type: 'check', show: x => x.kind === 'drawing' },
      { k: 'improve', label: 'Mejorar imagen', type: 'check', show: x => x.kind === 'drawing' },
      { k: 'size', label: 'Tamaño', type: 'select', options: C.TATTOO_SIZES.map((l, i) => [String(i), l]), show: x => x.kind === 'tattoo' },
      { k: 'hours', label: 'Horas de trabajo', type: 'int', min: 1, show: x => x.kind === 'tattoo' },
      { k: 'color', label: 'Color', type: 'select', options: [[true, 'A color'], [false, 'Negro']], show: x => x.kind === 'tattoo' },
      { k: 'style', label: 'Estilo', type: 'select', options: [['', 'Sin elegir'], ...C.TATTOO_STYLES.map(s => [s, s])], show: x => x.kind === 'tattoo' },
      { k: 'bodyPlace', label: 'Zona del cuerpo', placeholder: 'Ej. antebrazo', show: x => x.kind === 'tattoo' },
      { k: 'materials', label: 'Costo de materiales (para tu ganancia)', type: 'money', min: 0 },
      { k: 'deposit', label: 'Anticipo recibido ahora', type: 'money', min: 0, show: () => isNew },
      { k: 'manual', label: 'Poner el precio a mano', type: 'check' },
      { k: 'total', label: 'Precio final', type: 'money', show: x => x.manual },
      { k: 'notes', label: 'Notas', type: 'textarea', full: true },
    ],
    live: () => {},
    extra: x => { const r = calc(x); return `<div class="p stack" style="gap:6px;background:var(--panel2)"><p class="k">Cotización</p>${r.lines.map(l => `<div style="display:flex;justify-content:space-between;font-size:13px"><span>${esc(l.label)}</span><b>${l.amount == null ? '' : (l.extra ? '+' : '') + money0(l.amount)}</b></div>`).join('')}<div style="display:flex;justify-content:space-between;align-items:baseline;border-top:1px solid rgba(255,255,255,.08);padding-top:6px"><span class="k">Total</span><b style="font-size:22px">${money0(x.manual ? x.total : r.total)}</b></div></div>`; },
    onSave: x => {
      const r = calc(x);
      const nj = toJob(x);
      let cid = x.clientId;
      if (!cid) {
        const name = (x.newClient || '').trim(); if (!name) { toast('Escribe el nombre del cliente'); return false; }
        const c = { id: C.uuid(), name, channel: x.channel, handle: x.handle.trim(), phone: /^\+?[\d\s-]{8,}$/.test(x.handle.trim()) ? x.handle.trim() : '', notes: '', created: C.iso(new Date()) };
        D().pc.clients.push(c); cid = c.id;
      }
      const c = clientById(cid);
      Object.assign(nj, { clientId: cid, client: c.name, channel: c.channel, handle: c.handle || c.phone || '', name: x.name.trim(), style: x.style, stage: x.stage, materials: Number(x.materials) || 0, notes: x.notes,
        total: x.manual ? (Number(x.total) || 0) : r.total, lines: r.lines.map(l => ({ label: l.label, amount: l.amount, extra: !!l.extra })) });
      nj.delivered = x.stage === 'delivered';
      if (nj.delivered && !nj.deliveredDate) nj.deliveredDate = C.iso(new Date());
      if (!nj.delivered) delete nj.deliveredDate;
      if (isNew && Number(x.deposit) > 0) { nj.payments.push({ id: C.uuid(), date: C.iso(new Date()), amount: Number(x.deposit), kind: 'deposit' }); if (nj.stage === 'quote') nj.stage = 'deposit'; }
      C.saveJob(D().studio, nj);
      toast(isNew ? 'Pedido guardado' : 'Cambios guardados');
    },
    onDelete: isNew ? null : () => { const s = D().studio; const old = jobById(j.id); if (old?.delivered && old.frameID) { const f = s.frames.find(f => f.id === old.frameID); if (f) f.quantity += 1; } s.jobs = s.jobs.filter(z => z.id !== j.id); releasePhotos(old?.pcPhotos); closeModal(); toast('Pedido eliminado'); },
  });
}
export function openJob(id) {
  const j = jobById(id); if (!j) return;
  const c = clientById(j.clientId), x = C.parse(j.date);
  const pays = [...j.payments].sort((a, b) => C.parse(a.date) - C.parse(b.date));
  modal(`<div style="display:flex;justify-content:space-between;gap:12px;align-items:flex-start"><div><p class="s" style="color:${KIND[j.kind][1]};font-weight:700">${KIND[j.kind][0]}${j.style ? ' · ' + esc(j.style) : ''}</p><h2>${esc(C.jobTitle(j))}</h2><p class="s">${esc(j.client || 'Cliente')} · ${cap(DIAS[x.getDay()])} ${fDate(x)}${j.kind === 'tattoo' ? ' · ' + fTime(x) : ''}</p></div><span class="b" style="font-size:22px">${money(j.total)}</span></div>
    <div class="chips">${C.STAGES.map(([k, l]) => `<button class="chip${j.stage === k ? ' on' : ''}" data-act="job-stage" data-id="${j.id}" data-v="${k}">${l}</button>`).join('')}</div>
    <div class="grid g3">${stat('Recibido', money(C.received(j)), C.percent(j) + '%')}${stat('Falta', money(C.remaining(j)), '', false, C.remaining(j) > 0 ? '#FFC069' : '')}${stat('Ganancia', money(j.total - (j.materials || 0)), j.materials ? `materiales ${money(j.materials)}` : 'sin costo de materiales')}</div>
    ${(j.lines || []).length ? `<div><p class="k" style="margin-bottom:6px">Cotización</p>${j.lines.map(l => `<div class="line" style="padding:6px 0"><span class="grow">${esc(l.label)}</span><b>${l.amount == null ? '' : (l.extra ? '+' : '') + money0(l.amount)}</b></div>`).join('')}</div>` : ''}
    <div><p class="k" style="margin-bottom:6px">Pagos</p>${pays.map(p => `<div class="line" style="padding:6px 0"><span class="grow">${p.kind === 'deposit' ? 'Anticipo' : p.kind === 'final' ? 'Liquidación' : 'Pago'} · ${fDate(p.date)}</span><b>${money(p.amount)}</b><button class="link" data-act="jpay-del" data-id="${j.id}" data-p="${p.id}">Quitar</button></div>`).join('') || '<p class="s">Sin pagos todavía.</p>'}</div>
    ${j.notes ? `<p class="s" style="white-space:pre-wrap">${esc(j.notes)}</p>` : ''}
    <div><p class="k" style="margin-bottom:8px">Fotos de referencia</p>${photoGrid(j.pcPhotos, { target: 'job', id: j.id, label: 'Agregar fotos de referencia', iphone: (j.photos || []).length })}</div>
    <div class="foot">${contactBtn(c, false)}<button class="btn ghost" data-act="job-reminder" data-id="${j.id}">Copiar recordatorio</button>${j.stage === 'ready' || j.stage === 'delivered' ? `<button class="btn ghost" data-act="job-portfolio" data-id="${j.id}">${(D().pc.portfolio || []).some(p => p.jobId === j.id) ? 'Ver en portafolio' : 'Agregar al portafolio'}</button>` : ''}<button class="btn ghost" data-act="job-edit" data-id="${j.id}">Editar</button>${C.remaining(j) > 0 ? `<button class="btn" data-act="jpay-new" data-id="${j.id}">Registrar pago</button>` : ''}</div>`, { wide: true });
}
// Fotos de referencia de cada pedido (solo en la PC; las del iPhone se quedan allá).
PH.job = {
  get: id => jobById(id)?.pcPhotos || [],
  title: id => { const j = jobById(id); return j ? `${C.jobTitle(j)} · ${j.client || 'Cliente'}` : ''; },
  add: (id, names) => { const j = jobById(id); if (!j) return; j.pcPhotos = [...(j.pcPhotos || []), ...names]; save(); render(); if (document.querySelector('.modal')) openJob(id); toast(pl(names.length, 'foto agregada', 'fotos agregadas')); },
  remove: (id, name) => confirmBox('¿Quitar esta foto de referencia?', () => { const j = jobById(id); if (!j) return; j.pcPhotos = j.pcPhotos.filter(n => n !== name); save(); releasePhotos([name]); render(); openJob(id); }, 'Quitar'),
};

function jobPayForm(j) {
  form({
    title: `Pago de ${esc(C.jobTitle(j))}`, values: { amount: C.received(j) === 0 ? Math.round(j.total / 2) : C.remaining(j), date: C.dayKey(new Date()), kind: C.received(j) === 0 ? 'deposit' : 'final' },
    extra: `<p class="s">Total ${money(j.total)} · ya recibiste ${money(C.received(j))} · faltan ${money(C.remaining(j))}</p>`,
    fields: [{ k: 'amount', label: 'Monto', type: 'money', min: 0 }, { k: 'date', label: 'Fecha', type: 'date' }, { k: 'kind', label: 'Tipo', type: 'select', options: [['deposit', 'Anticipo'], ['final', 'Liquidación'], ['other', 'Otro pago']] }],
    onSave: x => {
      const a = Number(x.amount) || 0; if (a <= 0) { toast('Escribe el monto'); return false; }
      j.payments.push({ id: C.uuid(), date: C.iso(C.noon(C.fromKey(x.date))), amount: a, kind: x.kind });
      if (j.stage === 'quote') j.stage = 'deposit';
      toast(C.fullyPaid(j) ? 'Pedido liquidado' : 'Pago registrado');
    },
  });
}
function reminderText(j) {
  const x = C.parse(j.date);
  const when = `${DIAS[x.getDay()]} ${x.getDate()} de ${MESES[x.getMonth()]}${j.kind === 'tattoo' ? ' a las ' + fTime(x) : ''}`;
  if (C.remaining(j) > 0 && j.stage !== 'quote') return `Hola ${j.client || ''}, te recuerdo ${j.kind === 'tattoo' ? 'tu cita de tatuaje' : 'la entrega de tu dibujo'} el ${when}. Queda pendiente ${money(C.remaining(j))} de ${money(j.total)}. ¡Gracias!`;
  return `Hola ${j.client || ''}, te recuerdo ${j.kind === 'tattoo' ? 'tu cita de tatuaje' : 'la entrega de tu dibujo'} el ${when}. ¡Nos vemos!`;
}

function pricesForm() {
  const p = P();
  form({
    title: 'Precios del Estudio', values: { ...p }, wide: true,
    fields: [
      { k: 'faceBW', label: 'Retrato 1 rostro B/N', type: 'money' }, { k: 'faceColor', label: 'Retrato 1 rostro a color', type: 'money' },
      { k: 'faceExtra', label: 'Cada rostro adicional', type: 'money' }, { k: 'addSomething', label: 'Agregar algo', type: 'money' },
      { k: 'removeSomething', label: 'Quitar algo', type: 'money' }, { k: 'improve', label: 'Mejorar imagen', type: 'money' },
      { k: 'rush1to3', label: 'Recargo urgente 0 a 3 días (%)', type: 'number' }, { k: 'rush4to6', label: 'Recargo 4 a 6 días (%)', type: 'number' },
      { k: 'small', label: 'Tatuaje chico 5 cm', type: 'money' }, { k: 'medium', label: 'Tatuaje mediano 10 cm', type: 'money' },
      { k: 'large', label: 'Tatuaje grande 20 cm', type: 'money' }, { k: 'hour', label: 'Hora de trabajo', type: 'money' },
      { k: 'tattooColor', label: 'Extra por color en tatuaje (%)', type: 'number' },
    ],
    onSave: x => { for (const k of Object.keys(C.DEFAULT_PRICES)) p[k] = Number(x[k]) || 0; toast('Precios guardados'); },
  });
}
function framesModal() {
  const s = D().studio;
  modal(`<h2>Cuadros en stock</h2><p class="s">Al entregar un dibujo con cuadro, se descuenta solo.</p>
    ${s.frames.map(f => `<div class="line"><span class="grow b">${C.frameLabel(f)}</span><span class="s">${Math.max(0, f.quantity - C.reservedFrames(s, f.id))} libres de ${f.quantity}</span><span>${f.price ? money0(f.price) : 'incluido'}</span><button class="btn sm ghost" data-act="frame-qty" data-id="${f.id}" data-v="-1" aria-label="Uno menos">−</button><button class="btn sm ghost" data-act="frame-qty" data-id="${f.id}" data-v="1" aria-label="Uno más">+</button><button class="link" data-act="frame-del" data-id="${f.id}">Quitar</button></div>`).join('') || '<p class="s">Sin cuadros registrados.</p>'}
    <div class="chips"><input type="number" id="fr-w" placeholder="Ancho cm" style="max-width:110px" aria-label="Ancho en centímetros"><input type="number" id="fr-h" placeholder="Alto cm" style="max-width:110px" aria-label="Alto en centímetros"><input type="number" id="fr-q" placeholder="Cantidad" style="max-width:110px" aria-label="Cantidad"><input type="number" id="fr-p" placeholder="Precio extra" style="max-width:130px" aria-label="Precio extra"><button class="btn sm" data-act="frame-add">Agregar</button></div>
    <div class="foot"><button class="btn" data-act="close">Listo</button></div>`);
}

// ================= CLIENTES =================
function clientStats(c) {
  const jobs = D().studio.jobs.filter(j => j.clientId === c.id);
  return { jobs, paid: jobs.reduce((t, j) => t + C.received(j), 0), owes: jobs.filter(j => j.stage !== 'quote').reduce((t, j) => t + C.remaining(j), 0) };
}
function vClientes() {
  const d = D(), q = (S.ui.cSearch || '').trim().toLowerCase(), f = S.ui.cFilter || 'all';
  let list = d.pc.clients.map(c => ({ c, ...clientStats(c) }));
  if (q) list = list.filter(x => [x.c.name, x.c.handle, x.c.phone].some(v => (v || '').toLowerCase().includes(q)));
  list = list.filter(x => f === 'all' || (f === 'owes' && x.owes > 0) || (f === 'tattoo' && x.jobs.some(j => j.kind === 'tattoo')) || (f === 'drawing' && x.jobs.some(j => j.kind === 'drawing')));
  list.sort((a, b) => a.c.name.localeCompare(b.c.name, 'es'));
  const sel = clientById(S.ui.cSel) || list[0]?.c;
  const nextOf = x => { const n = x.jobs.filter(j => !j.delivered).sort((a, b) => C.parse(a.date) - C.parse(b.date))[0]; return n ? (n.stage === 'quote' ? 'Cotización' : fDate(n.date)) : '—'; };
  const table = `<section class="p stack" style="flex:3 1 440px"><input type="search" data-search="cSearch" value="${esc(S.ui.cSearch || '')}" placeholder="Buscar por nombre, teléfono o usuario" aria-label="Buscar cliente">
    ${chips('cFilter', [['all', 'Todos'], ['owes', 'Con saldo pendiente'], ['tattoo', 'Tatuaje'], ['drawing', 'Dibujo']], f)}
    ${list.length ? `<div class="scroll"><table class="t"><thead><tr><th scope="col" style="width:28%">Cliente</th><th scope="col" style="width:18%">Contacto</th><th scope="col" style="width:12%" class="r">Pedidos</th><th scope="col" style="width:18%" class="r">Total pagado</th><th scope="col" style="width:24%">Próximo</th></tr></thead><tbody>${list.map(x => `<tr class="click${sel && x.c.id === sel.id ? ' sel' : ''}" data-act="client-sel" data-id="${x.c.id}"><th scope="row">${esc(x.c.name)}</th><td>${esc(C.CHANNELS[x.c.channel] || '')}</td><td class="r">${x.jobs.length}</td><td class="r">${money(x.paid)}</td><td>${nextOf(x)}</td></tr>`).join('')}</tbody></table></div>` : empty('Sin clientes', 'Se agregan solos al guardar un pedido, o crea uno aquí.')}</section>`;
  let detail = `<section class="p" style="flex:2 1 320px">${empty('Elige un cliente', '')}</section>`;
  if (sel) {
    const st = clientStats(sel), cur = st.jobs.filter(j => !j.delivered || C.remaining(j) > 0).sort((a, b) => C.parse(a.date) - C.parse(b.date))[0];
    const idx = cur ? C.STAGES.findIndex(s => s[0] === cur.stage) : -1;
    const steps = cur ? [['Cotizado · ' + money(cur.total), fDate(cur.created)], [C.received(cur) > 0 ? 'Anticipo ' + money(cur.payments[0]?.amount || 0) : 'Anticipo', cur.payments[0] ? fDate(cur.payments[0].date) : 'Pendiente'], ['En proceso', `${cur.kind === 'tattoo' ? 'Cita' : 'Entrega'} el ${fDate(cur.date)}`], ['Listo', ''], ['Entregado y liquidado', C.remaining(cur) > 0 ? `Falta ${money(C.remaining(cur))}` : '']]
      .map(([t, s], i) => { const done = i === 4 ? C.fullyPaid(cur) && cur.delivered : i === 1 ? C.received(cur) > 0 : i <= idx; return `<div style="display:flex;gap:10px"><div style="display:flex;flex-direction:column;align-items:center"><span class="dot" style="width:12px;height:12px;margin-top:3px;background:${done ? 'var(--accent)' : '#3A3A44'}"></span>${i < 4 ? '<span style="flex:1;width:2px;background:#2A2A32"></span>' : ''}</div><div style="padding-bottom:12px"><div class="b" style="font-size:13px">${t}</div><p class="s">${s}</p></div></div>`; }).join('') : '';
    const ini = sel.name.split(/\s+/).map(w => w[0]).slice(0, 2).join('').toUpperCase();
    detail = `<section class="p stack" style="flex:2 1 320px;gap:14px"><div style="display:flex;gap:12px;align-items:center"><div class="mono" style="width:52px;height:52px;border-radius:16px;background:linear-gradient(135deg,#30D158,#12A594);font-size:20px">${esc(ini)}</div><div class="grow"><h2 class="h" style="font-size:18px">${esc(sel.name)}</h2><p class="s">${esc(C.CHANNELS[sel.channel] || '')}${sel.handle ? ' · ' + esc(sel.handle) : ''} · desde ${fDate(sel.created)}</p></div><button class="btn sm ghost" data-act="client-edit" data-id="${sel.id}">Editar</button></div>
      <div class="grid g3" style="gap:8px">${stat('Pedidos', st.jobs.length)}${stat('Pagado', money0(st.paid))}${stat('Debe', money0(st.owes), '', false, st.owes > 0 ? '#FFC069' : '')}</div>
      ${sel.notes ? `<div><p class="k" style="margin-bottom:6px">Notas</p><p style="margin:0;font-size:13px;color:#D4D4D8;white-space:pre-wrap">${esc(sel.notes)}</p></div>` : ''}
      ${cur ? `<div><p class="k" style="margin-bottom:10px">Seguimiento · ${esc(C.jobTitle(cur))}</p>${steps}</div>` : ''}
      ${st.jobs.length ? `<div><p class="k" style="margin-bottom:6px">Historial</p>${[...st.jobs].sort((a, b) => C.parse(b.date) - C.parse(a.date)).map(j => `<button class="line" data-act="job" data-id="${j.id}" style="width:100%;background:none;border-left:0;border-right:0;border-top:0;color:inherit;cursor:pointer;text-align:left"><span class="grow ell">${esc(C.jobTitle(j))}</span><span class="s">${fDate(j.date)}</span><span class="tag" style="background:#ffffff14">${stageLabel(j.stage)}</span><b>${money0(j.total)}</b></button>`).join('')}</div>` : ''}
      ${(() => { const pf = clientPortfolio(sel.id); return pf.length ? `<div><p class="k" style="margin-bottom:6px">En tu portafolio</p><div class="chips">${pf.map(p => `<button class="pfmini" data-act="pf-open" data-id="${p.id}" title="${esc(p.title)}"><img src="${esc(photoUrl(p.photos[0], true))}" alt="${esc(p.title)}" loading="lazy"></button>`).join('')}</div></div>` : ''; })()}
      <div class="chips">${contactBtn(sel)}<button class="btn sm ghost" data-act="job-new" data-client="${sel.id}">${PLUS}Nuevo pedido</button></div></section>`;
  }
  return head('Estudio', 'Clientes', `<button class="btn ghost" data-act="clients-csv">Exportar a Excel</button><button class="btn" data-act="client-new">${PLUS}Nuevo cliente</button>`) + `<div class="row">${table}${detail}</div>`;
}
function clientForm(c) {
  const isNew = !c; c = c || { id: C.uuid(), name: '', channel: 'whatsapp', handle: '', phone: '', notes: '', created: C.iso(new Date()) };
  form({
    title: isNew ? 'Nuevo cliente' : 'Editar cliente', values: { ...c },
    fields: [{ k: 'name', label: 'Nombre' }, { k: 'channel', label: 'Contacto por', type: 'select', options: Object.entries(C.CHANNELS) }, { k: 'phone', label: 'Teléfono', type: 'tel', placeholder: 'Para WhatsApp' }, { k: 'handle', label: 'Usuario', placeholder: 'Instagram o Messenger' }, { k: 'notes', label: 'Notas', type: 'textarea', full: true, placeholder: 'Preferencias, estilo que le gusta, cómo recoge…' }],
    onSave: x => {
      if (!x.name.trim()) { toast('Escribe el nombre'); return false; }
      Object.assign(c, { name: x.name.trim(), channel: x.channel, phone: x.phone.trim(), handle: x.handle.trim(), notes: x.notes });
      if (isNew) D().pc.clients.push(c);
      for (const j of D().studio.jobs) if (j.clientId === c.id) { j.client = c.name; j.channel = c.channel; j.handle = c.handle || c.phone; }
      S.ui.cSel = c.id;
    },
    onDelete: isNew || clientStats(c).jobs.length ? null : () => { D().pc.clients = D().pc.clients.filter(z => z.id !== c.id); closeModal(); },
  });
}

// ================= COBROS =================
function vCobros() {
  const d = D(), now = new Date(), f = S.ui.cobF || 'pending';
  const jobs = d.studio.jobs.filter(j => j.stage !== 'quote' || C.received(j) > 0);
  const list = jobs.filter(j => ({ pending: C.remaining(j) > 0, overdue: C.jobOverdue(j), nodeposit: C.received(j) === 0, paid: C.fullyPaid(j) })[f]).sort((a, b) => C.parse(a.date) - C.parse(b.date));
  const all = d.studio.jobs.filter(j => j.stage === 'quote' && C.received(j) === 0);
  if (f === 'nodeposit') list.push(...all);
  const monthPays = d.studio.jobs.flatMap(j => j.payments).filter(p => C.sameMonth(C.parse(p.date), now));
  const withPay = d.studio.jobs.filter(j => j.payments.length && j.total > 0);
  const avgDep = withPay.length ? Math.round(withPay.reduce((t, j) => t + [...j.payments].sort((a, b) => C.parse(a.date) - C.parse(b.date))[0].amount / j.total, 0) / withPay.length * 100) : 0;
  const tag = j => { if (C.fullyPaid(j)) return ['Pagado', 'var(--ok)']; if (C.jobOverdue(j)) return ['Atrasado', 'var(--bad)']; if (j.stage === 'quote') return ['Sin anticipo', '#FFC069']; if (C.sameDay(C.parse(j.date), now)) return [j.kind === 'tattoo' ? 'Cita hoy' : 'Entrega hoy', 'var(--sky)']; return ['Próximo', 'var(--warn)']; };
  const rows = list.map(j => { const [t, c] = tag(j); return `<tr class="click" data-act="job" data-id="${j.id}"><th scope="row">${esc(C.jobTitle(j))}</th><td>${esc(j.client || '')}</td><td class="r">${money0(j.total)}</td><td class="r">${money0(C.received(j))}</td><td class="r b">${money0(C.remaining(j))}</td><td>${fDate(j.date)}</td><td><span class="tag" style="background:color-mix(in srgb, ${c} 18%, transparent);color:${c}">${t}</span></td></tr>`; }).join('');
  const open = d.studio.jobs.filter(j => C.remaining(j) > 0).sort((a, b) => C.parse(a.date) - C.parse(b.date));
  const pj = open.find(j => j.id === S.ui.cobJob) || open[0];
  const pay = `<section class="p stack" style="flex:1 1 280px;align-self:flex-start"><h2 class="h">Registrar pago</h2>
    ${open.length ? `<label class="f">Pedido<select data-act-change="cob-job">${open.map(j => `<option value="${j.id}" ${pj && j.id === pj.id ? 'selected' : ''}>${esc(C.jobTitle(j))} · ${esc(j.client || '')}</option>`).join('')}</select></label>
      <p class="s">Total ${money(pj.total)} · recibido ${money(C.received(pj))} · faltan ${money(C.remaining(pj))}</p>
      <button class="btn" data-act="jpay-new" data-id="${pj.id}">Registrar pago</button><button class="btn ghost" data-act="job-reminder" data-id="${pj.id}">Copiar recordatorio para ${esc(C.CHANNELS[pj.channel] || 'el cliente')}</button>
      <p class="s">Al liquidar, el pedido queda pagado y se suma a tus ganancias del mes.</p>` : '<p class="s">No tienes cobros pendientes.</p>'}</section>`;
  return head('Estudio', 'Cobros de dibujos y tatuajes', `<button class="btn ghost" data-act="go" data-v="ganancias">Ver ganancias</button>`)
    + `<div class="grid g4">${stat('Por cobrar', money(d.studio.jobs.filter(j => j.stage !== 'quote').reduce((t, j) => t + C.remaining(j), 0)), pl(d.studio.jobs.filter(j => j.stage !== 'quote' && C.remaining(j) > 0).length, 'pedido', 'pedidos'), true)}${stat(`Cobrado en ${MESES[now.getMonth()]}`, money(monthPays.reduce((t, p) => t + p.amount, 0)), pl(monthPays.length, 'pago', 'pagos'), false, 'var(--mint)')}${stat('Atrasado', money(d.studio.jobs.filter(j => C.jobOverdue(j)).reduce((t, j) => t + C.remaining(j), 0)), pl(d.studio.jobs.filter(j => C.jobOverdue(j)).length, 'pedido', 'pedidos'), false, '#FF8A8A')}${stat('Anticipo promedio', avgDep + '%', 'del total de cada pedido')}</div>`
    + `<div class="row"><section class="p stack" style="flex:3 1 520px">${chips('cobF', [['pending', 'Pendientes'], ['overdue', 'Atrasados'], ['nodeposit', 'Sin anticipo'], ['paid', 'Pagados']], f)}
      ${rows ? `<div class="scroll"><table class="t" style="min-width:620px"><thead><tr><th scope="col" style="width:24%">Pedido</th><th scope="col" style="width:15%">Cliente</th><th scope="col" style="width:11%" class="r">Total</th><th scope="col" style="width:12%" class="r">Recibido</th><th scope="col" style="width:11%" class="r">Falta</th><th scope="col" style="width:11%">Fecha</th><th scope="col" style="width:16%">Estado</th></tr></thead><tbody>${rows}</tbody></table></div>` : empty('Nada aquí', 'Prueba con otro filtro.')}</section>${pay}</div>`;
}

// ================= CONSUMIBLES =================
function stockCell(c) {
  const col = c.qty < c.min ? 'var(--bad)' : c.qty === c.min ? 'var(--warn)' : 'var(--ok)';
  return `<div class="stack" style="gap:4px"><span class="b" style="color:${col}">${c.qty} ${esc(c.unit || '')} <span class="s" style="font-weight:500">mín. ${c.min}</span></span>${bar(c.min > 0 ? c.qty / (c.min * 2) * 100 : 100, col)}</div>`;
}
function vConsumibles() {
  const d = D(), q = (S.ui.sSearch || '').trim().toLowerCase(), f = S.ui.sType || 'all', now = new Date();
  let list = d.pc.consumables.filter(c => !q || [c.name, c.type, c.supplier, c.notes].some(v => (v || '').toLowerCase().includes(q)));
  const low = d.pc.consumables.filter(c => c.qty < c.min);
  list = list.filter(c => f === 'all' || (f === 'low' ? c.qty < c.min : c.type === f)).sort((a, b) => a.name.localeCompare(b.name, 'es'));
  const last = id => { const p = d.pc.purchases.filter(p => p.consumableId === id).sort((a, b) => C.parse(b.date) - C.parse(a.date))[0]; return p ? fDate(p.date) : '—'; };
  const rows = list.map(c => `<tr><th scope="row"><button class="link" style="font-size:13px;color:var(--text);text-align:left" data-act="supply" data-id="${c.id}">${esc(c.name)}</button></th><td>${esc(c.type)}</td><td>${stockCell(c)}</td><td class="r">${c.cost ? money0(c.cost) : '—'}</td><td>${last(c.id)}</td><td class="b">${c.nextRestock ? fDate(c.nextRestock) : '—'}</td><td><div class="chips" style="gap:6px;flex-wrap:nowrap"><button class="btn sm" data-act="buy" data-id="${c.id}">Compré</button><button class="btn sm ghost" data-act="shop-menu" data-id="${c.id}">Buscar</button></div></td></tr>`).join('');
  const horizon = C.addDays(now, 31);
  const next = d.pc.consumables.filter(c => c.nextRestock && C.parse(c.nextRestock) < horizon).sort((a, b) => C.parse(a.nextRestock) - C.parse(b.nextRestock));
  const ms = C.monthStart(now), monthSpend = d.pc.purchases.filter(p => C.parse(p.date) >= ms).reduce((t, p) => t + (Number(p.cost) || 0), 0);
  const tattoos = d.studio.jobs.filter(j => j.kind === 'tattoo' && j.delivered && j.materials > 0);
  const side = `<section class="p stack" style="flex:1 1 270px;align-self:flex-start;gap:8px"><h2 class="h">Próximos restocks</h2><p class="s">Siguientes 31 días · también salen en el Calendario</p>
    ${next.map(c => { const x = C.parse(c.nextRestock); return `<div class="line"><div class="datebox"><small>${mesCorto(x.getMonth())}</small><b>${x.getDate()}</b></div><span class="grow b ell" style="font-size:13px">${esc(c.name)}</span><b style="font-size:13px">${c.cost ? money0(c.cost) : ''}</b></div>`; }).join('') || '<p class="s">Nada por comprar pronto.</p>'}
    <div style="display:flex;justify-content:space-between;align-items:baseline;margin-top:8px"><span class="k">Costo estimado</span><span style="font-size:22px;font-weight:800">${money0(next.reduce((t, c) => t + (c.cost || 0), 0))}</span></div>
    <p class="s">Al marcar «Compré», se suma a Costos y a tu presupuesto del Estudio, y la existencia sube.</p><button class="btn" data-act="buy">Registrar compra</button></section>`;
  const types = [['all', 'Todos'], ...C.SUPPLY_TYPES.filter(t => d.pc.consumables.some(c => c.type === t)).map(t => [t, t]), ...(low.length ? [['low', `Por agotarse · ${low.length}`]] : [])];
  return head('Estudio', 'Consumibles y restock', `<button class="btn" data-act="supply-new">${PLUS}Agregar producto</button>`)
    + `<div class="grid g4">${stat('Productos', d.pc.consumables.length, pl(new Set(d.pc.consumables.map(c => c.type)).size, 'tipo', 'tipos'), true)}${stat('Por agotarse', low.length, 'bajo el mínimo', false, low.length ? '#FF8A8A' : '')}${stat('Gastado en insumos', money(monthSpend), cap(MESES[now.getMonth()]))}${stat('Insumos por tatuaje', tattoos.length ? money0(tattoos.reduce((t, j) => t + j.materials, 0) / tattoos.length) : '—', 'promedio de materiales', false, 'var(--pink)')}</div>`
    + `<div class="row"><section class="p stack" style="flex:3 1 560px"><input type="search" data-search="sSearch" value="${esc(S.ui.sSearch || '')}" placeholder="Buscar consumible: cartuchos, tinta, papel…" aria-label="Buscar consumible">${chips('sType', types, f)}
      ${rows ? `<div class="scroll"><table class="t" style="min-width:720px"><thead><tr><th scope="col" style="width:22%">Producto</th><th scope="col" style="width:10%">Tipo</th><th scope="col" style="width:15%">Existencia</th><th scope="col" style="width:9%" class="r">Costo</th><th scope="col" style="width:11%">Última compra</th><th scope="col" style="width:10%">Restock</th><th scope="col" style="width:23%">Comprar</th></tr></thead><tbody>${rows}</tbody></table></div>` : empty(d.pc.consumables.length ? 'Sin resultados' : 'Aún no registras consumibles', d.pc.consumables.length ? 'Prueba con otra palabra.' : 'Agrega tintas, agujas, papel o lo que uses para llevar su existencia y fechas de compra.')}</section>${side}</div>`;
}
export function openConsumable(c) {
  const isNew = !c; c = c || { id: C.uuid(), name: '', type: 'Tintas', unit: 'pzas', qty: 0, min: 1, cost: 0, supplier: '', url: '', restockDays: 0, nextRestock: '', notes: '' };
  form({
    title: isNew ? 'Nuevo consumible' : 'Editar consumible', wide: true,
    values: { ...c, nextRestock: c.nextRestock ? C.dayKey(C.parse(c.nextRestock)) : '' },
    fields: [
      { k: 'name', label: 'Producto', placeholder: 'Ej. Cartuchos 3RL (caja de 20)' }, { k: 'type', label: 'Tipo', type: 'select', options: C.SUPPLY_TYPES.map(t => [t, t]) },
      { k: 'qty', label: 'Existencia', type: 'number', min: 0 }, { k: 'unit', label: 'Unidad', placeholder: 'pzas, cajas, frascos' },
      { k: 'min', label: 'Mínimo (te aviso al bajar)', type: 'number', min: 0 }, { k: 'cost', label: 'Costo por compra', type: 'money' },
      { k: 'restockDays', label: 'Comprar cada (días, opcional)', type: 'int', min: 0 }, { k: 'nextRestock', label: 'Próximo restock', type: 'date' },
      { k: 'supplier', label: 'Proveedor' }, { k: 'url', label: 'Enlace de compra', type: 'url', placeholder: 'https://' },
      { k: 'notes', label: 'Notas', type: 'textarea', full: true },
    ],
    onSave: x => {
      if (!x.name.trim()) { toast('Escribe el nombre'); return false; }
      Object.assign(c, { name: x.name.trim(), type: x.type, qty: Number(x.qty) || 0, unit: x.unit, min: Number(x.min) || 0, cost: Number(x.cost) || 0, restockDays: Number(x.restockDays) || 0, nextRestock: x.nextRestock ? C.iso(C.noon(C.fromKey(x.nextRestock))) : '', supplier: x.supplier, url: x.url.trim(), notes: x.notes });
      if (isNew) D().pc.consumables.push(c);
    },
    onDelete: isNew ? null : () => { D().pc.consumables = D().pc.consumables.filter(z => z.id !== c.id); closeModal(); },
  });
}
export function purchaseForm(id) {
  const d = D(), c = d.pc.consumables.find(x => x.id === id);
  form({
    title: 'Registrar compra', values: { item: id || (d.pc.consumables[0]?.id ?? 'free'), name: '', type: 'Publicidad', qty: 1, cost: c?.cost || 0, date: C.dayKey(new Date()) },
    fields: [
      { k: 'item', label: 'Qué compraste', type: 'select', options: [...d.pc.consumables.map(x => [x.id, x.name]), ['free', 'Otro gasto del estudio']] },
      { k: 'name', label: 'Descripción', show: x => x.item === 'free', placeholder: 'Ej. anuncio en Instagram' }, { k: 'type', label: 'Tipo', type: 'select', options: C.SUPPLY_TYPES.map(t => [t, t]), show: x => x.item === 'free' },
      { k: 'qty', label: 'Cantidad', type: 'number', min: 0, show: x => x.item !== 'free' }, { k: 'cost', label: 'Costo total', type: 'money' }, { k: 'date', label: 'Fecha', type: 'date' },
    ],
    onSave: x => {
      const it = d.pc.consumables.find(z => z.id === x.item);
      if (!it && !x.name.trim()) { toast('Escribe qué compraste'); return false; }
      const date = C.noon(C.fromKey(x.date));
      d.pc.purchases.push({ id: C.uuid(), date: C.iso(date), consumableId: it?.id || null, name: it ? it.name : x.name.trim(), type: it ? it.type : x.type, qty: Number(x.qty) || 0, cost: Number(x.cost) || 0 });
      if (it) { it.qty += Number(x.qty) || 0; if (it.restockDays > 0) it.nextRestock = C.iso(C.addDays(date, it.restockDays)); else if (it.nextRestock && C.parse(it.nextRestock) <= C.addDays(date, 3)) it.nextRestock = ''; }
      toast('Compra registrada');
    },
  });
}

// ================= COSTOS Y GANANCIAS =================
function vGanancias() {
  const d = D(), per = S.ui.gnPer || 'month', now = new Date();
  const [start, end] = per === 'week' ? [C.weekStart(now), C.addDays(C.weekStart(now), 7)] : per === 'year' ? [C.yearStart(now), C.addYears(C.yearStart(now), 1)] : [C.monthStart(now), C.addMonths(C.monthStart(now), 1)];
  const inc = C.studioIncome(d, start, end), cost = C.studioCosts(d, start, end), profit = inc - cost.total, margin = inc > 0 ? Math.round(profit / inc * 100) : 0;
  const prevStart = per === 'week' ? C.addDays(start, -7) : per === 'year' ? C.addYears(start, -1) : C.addMonths(start, -1);
  const prevProfit = C.studioIncome(d, prevStart, start) - C.studioCosts(d, prevStart, start).total;
  const vs = prevProfit > 0 && profit >= 0 ? `${profit >= prevProfit ? '+' : ''}${Math.round((profit - prevProfit) / prevProfit * 100)}% vs periodo anterior` : 'Ingresos menos costos';
  const months = monthsBack(6), data = months.map(m => [C.studioIncome(d, m, C.addMonths(m, 1)), C.studioCosts(d, m, C.addMonths(m, 1)).total]);
  const mx = Math.max(1, ...data.flat());
  const chart = `<div style="display:flex;gap:8px;padding-top:8px" role="img" aria-label="Ingresos y costos de los últimos 6 meses">${months.map((m, i) => `<div style="flex:1;display:flex;flex-direction:column;align-items:center;gap:6px"><div style="display:flex;align-items:flex-end;gap:4px;height:180px"><div title="Ingresos ${money(data[i][0])}" style="width:22px;height:${Math.max(2, data[i][0] / mx * 180)}px;background:var(--accent);border-radius:6px 6px 2px 2px"></div><div title="Costos ${money(data[i][1])}" style="width:22px;height:${Math.max(2, data[i][1] / mx * 180)}px;background:var(--orange);border-radius:6px 6px 2px 2px"></div></div><span class="s">${cap(mesCorto(m.getMonth()))}</span></div>`).join('')}</div>`;
  const parts = [['Insumos y consumibles', cost.supplies, 'var(--orange)'], ['Materiales de pedidos', cost.materials, 'var(--mint)'], ['Gastos marcados del estudio', cost.subs, 'var(--sky)']];
  const delivered = d.studio.jobs.filter(j => { const x = C.parse(j.deliveredDate) || C.parse(j.date); return j.delivered && x >= start && x < end; });
  const sales = d.pc.sales.filter(s => { const x = C.parse(s.date); return x >= start && x < end; }).sort((a, b) => C.parse(b.date) - C.parse(a.date));
  return head('Estudio', 'Costos y ganancias', seg('gnPer', [['week', 'Semana'], ['month', 'Mes'], ['year', 'Año']], per) + `<button class="btn ghost" data-act="products">Productos</button><button class="btn" data-act="sale-new">${PLUS}Registrar venta</button>`)
    + `<div class="grid g4">${stat('Ganancia', money(profit), vs, true)}${stat('Ingresos', money(inc), 'Pedidos, clases y ventas', false, '#B9A8FF')}${stat('Costos', money(cost.total), 'Insumos y gastos del estudio', false, '#FFB86B')}${stat('Margen', margin + '%', 'de cada peso cobrado', false, 'var(--mint)')}</div>`
    + `<div class="row"><section class="p stack" style="flex:3 1 480px"><div style="display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap;gap:8px"><h2 class="h">Ingresos y costos por mes</h2><div class="legend"><span><i style="background:var(--accent)"></i>Ingresos</span><span><i style="background:var(--orange)"></i>Costos</span></div></div>${chart}</section>
      <section class="p stack" style="flex:1 1 260px;gap:14px"><h2 class="h">¿En qué se va el dinero?</h2><p class="s">${money(cost.total)} en el periodo</p>${parts.map(([n, v, c]) => `<div class="stack" style="gap:5px"><div style="display:flex;justify-content:space-between;font-size:13px"><span>${n}</span><b>${money0(v)}</b></div>${bar(cost.total ? v / cost.total * 100 : 0, c)}</div>`).join('')}<p class="s">Marca un gasto como «del estudio» en Gastos para que cuente aquí.</p></section></div>
    <div class="row"><section class="p" style="flex:3 1 480px"><h2 class="h" style="margin-bottom:8px">Ganancia por pedido entregado</h2>${delivered.length ? `<div class="scroll"><table class="t"><thead><tr><th scope="col" style="width:46%">Pedido</th><th scope="col" style="width:18%" class="r">Cobrado</th><th scope="col" style="width:18%" class="r">Materiales</th><th scope="col" style="width:18%" class="r">Ganancia</th></tr></thead><tbody>${delivered.map(j => `<tr class="click" data-act="job" data-id="${j.id}"><th scope="row">${esc(C.jobTitle(j))}</th><td class="r">${money0(C.received(j))}</td><td class="r" style="color:#FFB86B">${money0(j.materials || 0)}</td><td class="r b" style="color:var(--mint)">${money0(C.received(j) - (j.materials || 0))}</td></tr>`).join('')}</tbody></table></div>` : '<p class="s">No hay pedidos entregados en este periodo.</p>'}</section>
      <section class="p stack" style="flex:2 1 320px;gap:6px"><h2 class="h">Ventas y clases</h2>${sales.length ? sales.slice(0, 10).map(s => { const p = d.pc.products.find(p => p.id === s.productId); return `<button class="line" data-act="sale" data-id="${s.id}" style="width:100%;background:none;border-left:0;border-right:0;border-top:0;color:inherit;cursor:pointer;text-align:left"><span class="grow ell">${esc(p?.name || s.name || 'Venta')}${s.qty > 1 ? ' × ' + s.qty : ''}</span><span class="s">${fDate(s.date)}</span><b>${money0((s.price || 0) * (s.qty || 1))}</b></button>`; }).join('') : '<p class="s">Registra láminas, stickers, clases u otras ventas sueltas.</p>'}</section></div>`;
}
function saleForm(s) {
  const d = D(), isNew = !s;
  if (!d.pc.products.length && isNew) { toast('Primero agrega lo que vendes en «Productos»'); productsModal(); return; }
  s = s || { id: C.uuid(), productId: d.pc.products[0].id, qty: 1, price: d.pc.products[0].price, date: C.iso(new Date()), clientId: '', note: '' };
  form({
    title: isNew ? 'Registrar venta o clase' : 'Editar venta', values: { ...s, date: localDT(s.date) },
    fields: [{ k: 'productId', label: 'Producto', type: 'select', options: d.pc.products.map(p => [p.id, p.name]) }, { k: 'qty', label: 'Cantidad', type: 'int', min: 1 }, { k: 'price', label: 'Precio por pieza', type: 'money', help: 'Se llena con el precio del producto; cámbialo si cobraste otro.' }, { k: 'date', label: 'Fecha (una clase futura sale en el Calendario)', type: 'datetime-local' }, { k: 'clientId', label: 'Cliente (opcional)', type: 'select', options: [['', 'Sin cliente'], ...d.pc.clients.map(c => [c.id, c.name])] }, { k: 'note', label: 'Nota' }],
    live: x => { const p = d.pc.products.find(p => p.id === x.productId); if (p && x._last !== x.productId) { x.price = p.price; x._last = x.productId; } },
    onSave: x => { Object.assign(s, { productId: x.productId, qty: Math.max(1, parseInt(x.qty) || 1), price: Number(x.price) || 0, date: C.iso(new Date(x.date)), clientId: x.clientId, note: x.note }); if (isNew) d.pc.sales.push(s); },
    onDelete: isNew ? null : () => { d.pc.sales = d.pc.sales.filter(z => z.id !== s.id); closeModal(); },
  });
}
function productsModal() {
  const d = D();
  modal(`<h2>Productos que vendes</h2><p class="s">Láminas, stickers, clases de dibujo y lo que vendas aparte de los pedidos. Retratos y tatuajes se cuentan solos desde los pedidos.</p>
    ${d.pc.products.map(p => `<div class="line"><span class="grow b">${esc(p.name)}</span><span class="tag" style="background:#ffffff14">${p.kind === 'clase' ? 'Clase' : 'Producto'}</span><span>${money0(p.price)}</span><button class="link" data-act="product-del" data-id="${p.id}">Quitar</button></div>`).join('') || '<p class="s">Sin productos todavía.</p>'}
    <div class="chips"><input type="text" id="pr-name" placeholder="Nombre" style="max-width:200px" aria-label="Nombre del producto"><input type="number" id="pr-price" placeholder="Precio" style="max-width:120px" aria-label="Precio"><select id="pr-kind" style="width:auto" aria-label="Tipo"><option value="producto">Producto</option><option value="clase">Clase</option></select><button class="btn sm" data-act="product-add">Agregar</button></div>
    <div class="foot"><button class="btn" data-act="close">Listo</button></div>`);
}

// ================= TUTORIALES =================
// Fuentes reales revisadas; el usuario puede agregar las suyas.
export const BUILTIN_TUTORIALS = [
  { id: 'b-drawabox', src: 'drawabox.com', title: 'Drawabox', desc: 'Lecciones gratuitas de construcción: líneas, elipses, cajas y formas en 3D.', tags: ['Dibujo', 'Fundamentos'], url: 'https://drawabox.com/lesson/0', color: '#7C5CFF' },
  { id: 'b-proko-portrait', src: 'proko.com', title: 'Proko: Portrait Drawing Fundamentals', desc: 'Curso de retrato: estructura de la cabeza, rasgos y sombreado.', tags: ['Dibujo', 'Retrato'], url: 'https://proko.com/course/portrait-drawing-fundamentals', color: '#0091FF' },
  { id: 'b-proko-gesture', src: 'proko.com', title: 'Proko: seguridad de línea con gesto', desc: 'Lección para trazar con más soltura y confianza usando el gesto.', tags: ['Dibujo', 'Gesto', 'Línea'], url: 'https://www.proko.com/course-lesson/finding-line-confidence-with-gesture-part-2', color: '#3E63DD' },
  { id: 'b-loa', src: 'line-of-action.com', title: 'Line of Action', desc: 'Práctica de gesto con poses por tiempo: 30 s, 1 min, 2 min.', tags: ['Dibujo', 'Gesto'], url: 'https://line-of-action.com', color: '#30D158' },
  { id: 'b-domestika-rose', src: 'domestika.org', title: 'Domestika: rosa tatuada para principiantes', desc: 'Curso guiado de diseño y trazo de una rosa para tatuaje.', tags: ['Tatuaje', 'Línea'], url: 'https://www.domestika.org/en/courses/5960-guided-course-rose-tattoo-for-beginners', color: '#FF7AB6' },
  { id: 'b-nucleus', src: 'Tattoo Nucleus', title: 'Tattoo Basics: lining, shading y stipple', desc: 'Video de técnica de línea, sombreado y puntillismo.', tags: ['Tatuaje', 'Sombreado', 'Línea'], url: 'https://tattoonucleus.vhx.tv/products/tattoo-basics-lining-shading-stipple-shading', color: '#FF9F0A' },
];
const TECHNIQUES = ['Gesto', 'Retrato', 'Proporciones', 'Sombreado', 'Línea', 'Color', 'Lettering', 'Línea en piel sintética', 'Diseño de tatuaje', 'Otro'];
function allTutorials() {
  const pc = D().pc;
  return [...BUILTIN_TUTORIALS.filter(t => !pc.hiddenTutorials.includes(t.id)).map(t => ({ ...t, builtin: true, done: (pc.doneTutorials || []).includes(t.id) })), ...pc.tutorials.map(t => ({ ...t, src: t.src || (t.url || '').replace(/^https?:\/\/(www\.)?/, '').split('/')[0], color: t.color || '#8B8D98' }))];
}
function vTutoriales() {
  const pc = D().pc, f = S.ui.tF || 'all', now = new Date();
  const ws = C.weekStart(now), week = pc.practice.filter(p => C.parse(p.date) >= ws);
  const mins = week.reduce((t, p) => t + p.minutes, 0), goal = pc.practiceGoalMin || 300;
  const byTech = {}; for (const p of week) byTech[p.technique] = (byTech[p.technique] || 0) + p.minutes;
  const hm = m => `${Math.floor(m / 60)} h ${m % 60} min`;
  let list = allTutorials();
  list = list.filter(t => f === 'all' || (f === 'done' ? t.done : f === 'todo' ? !t.done : t.tags?.includes(f)));
  const timer = S.ui.timer;
  const cards = list.map(t => `<article class="tut"><div class="cover" style="background:linear-gradient(135deg,${t.color}55,${t.color}11)">${esc(t.src || '')}</div><h3 style="margin:0;font-size:14px">${esc(t.title)}</h3>${t.desc ? `<p class="s" style="line-height:1.45">${esc(t.desc)}</p>` : ''}<div class="chips" style="gap:6px">${(t.tags || []).map(x => `<span class="chip static" style="padding:4px 9px">${esc(x)}</span>`).join('')}${t.done ? '<span class="chip static" style="padding:4px 9px;color:var(--mint)">Visto</span>' : ''}</div>
    <div class="chips" style="margin-top:auto;gap:6px"><button class="btn sm" data-act="open-url" data-url="${esc(t.url)}">Abrir</button><button class="btn sm ghost" data-act="practice-new" data-v="${esc((t.tags || [])[1] || 'Otro')}" data-t="${t.id}">Registrar práctica</button><button class="link" data-act="tut-done" data-id="${t.id}">${t.done ? 'Quitar visto' : 'Marcar visto'}</button>${t.builtin ? `<button class="link" data-act="tut-hide" data-id="${t.id}">Ocultar</button>` : `<button class="link" data-act="tut-edit" data-id="${t.id}">Editar</button>`}</div></article>`).join('');
  const recent = [...pc.practice].sort((a, b) => C.parse(b.date) - C.parse(a.date)).slice(0, 6);
  return head('Estudio', 'Tutoriales para mejorar', `${pc.hiddenTutorials.length ? '<button class="btn ghost" data-act="tut-unhide">Mostrar ocultos</button>' : ''}<button class="btn" data-act="tut-new">${PLUS}Agregar tutorial</button>`)
    + `<section class="p" style="display:flex;flex-wrap:wrap;gap:20px;align-items:center"><div style="flex:1 1 220px"><p class="k">Práctica esta semana</p><p class="v">${hm(mins)} <span style="font-size:14px;color:var(--muted);font-weight:600">de ${hm(goal)}</span></p><div style="margin-top:8px">${bar(mins / goal * 100, 'var(--ok)')}</div></div>
      <div class="chips" style="flex:2 1 300px">${Object.entries(byTech).map(([k, v]) => `<span class="chip static">${esc(k)} · ${hm(v)}</span>`).join('') || '<span class="s">Registra lo que practicas para ver en qué técnica avanzas.</span>'}</div>
      <div class="chips">${timer ? `<span class="b" id="timer" style="font-size:20px;font-variant-numeric:tabular-nums">00:00</span><button class="btn" data-act="timer-stop">Terminar práctica</button>` : `<select data-act-change="timer-tech" aria-label="Técnica a practicar" style="width:auto">${TECHNIQUES.map(t => `<option ${S.ui.timerTech === t ? 'selected' : ''}>${t}</option>`).join('')}</select><button class="btn" data-act="timer-start">Iniciar práctica con cronómetro</button>`}<button class="btn ghost sm" data-act="practice-goal">Meta semanal</button></div></section>`
    + chips('tF', [['all', 'Todo'], ['Dibujo', 'Dibujo'], ['Retrato', 'Retrato'], ['Gesto', 'Gesto'], ['Tatuaje', 'Tatuaje'], ['Sombreado', 'Sombreado'], ['todo', 'Pendientes'], ['done', 'Vistos']], f)
    + `<div class="grid" style="grid-template-columns:repeat(auto-fill,minmax(250px,1fr));gap:14px">${cards}<button class="addcard" data-act="tut-new" style="min-height:240px;border-radius:18px;border:2px dashed rgba(255,255,255,.18);background:transparent;color:#D4D4D8;font-weight:700;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:8px;cursor:pointer">${PLUS}Agregar tutorial propio<span class="s">Pega un enlace de YouTube, curso o PDF</span></button></div>`
    + (recent.length ? `<section class="p stack" style="gap:4px"><h2 class="h">Práctica reciente</h2>${recent.map(p => `<div class="line"><span class="grow">${esc(p.technique)}${p.note ? ' · ' + esc(p.note) : ''}</span><span class="s">${fDate(p.date)}</span><b>${p.minutes} min</b><button class="link" data-act="practice-del" data-id="${p.id}">Quitar</button></div>`).join('')}</section>` : '');
}
function practiceForm(tech, minutes = 30, tutorialId = '') {
  form({
    title: 'Registrar práctica', values: { technique: TECHNIQUES.includes(tech) ? tech : 'Otro', minutes, date: C.dayKey(new Date()), note: '' },
    fields: [{ k: 'technique', label: 'Técnica', type: 'select', options: TECHNIQUES.map(t => [t, t]) }, { k: 'minutes', label: 'Minutos', type: 'int', min: 1 }, { k: 'date', label: 'Fecha', type: 'date' }, { k: 'note', label: 'Qué hiciste (opcional)', full: true }],
    onSave: x => { D().pc.practice.push({ id: C.uuid(), date: C.iso(C.noon(C.fromKey(x.date))), minutes: Math.max(1, parseInt(x.minutes) || 1), technique: x.technique, tutorialId, note: x.note }); toast('Práctica guardada'); },
  });
}
function tutorialForm(t) {
  const isNew = !t; t = t || { id: C.uuid(), title: '', url: '', desc: '', tags: [], done: false };
  form({
    title: isNew ? 'Agregar tutorial' : 'Editar tutorial', values: { title: t.title, url: t.url, desc: t.desc, tags: (t.tags || []).join(', ') },
    fields: [{ k: 'title', label: 'Título' }, { k: 'url', label: 'Enlace', type: 'url', placeholder: 'https://' }, { k: 'desc', label: 'Qué enseña', full: true }, { k: 'tags', label: 'Etiquetas separadas por coma', full: true, placeholder: 'Dibujo, Retrato' }],
    onSave: x => {
      if (!x.title.trim() || !/^https?:\/\//i.test(x.url.trim())) { toast('Escribe un título y un enlace que empiece con https://'); return false; }
      Object.assign(t, { title: x.title.trim(), url: x.url.trim(), desc: x.desc, tags: x.tags.split(',').map(s => s.trim()).filter(Boolean) });
      if (isNew) D().pc.tutorials.push(t);
    },
    onDelete: isNew ? null : () => { D().pc.tutorials = D().pc.tutorials.filter(z => z.id !== t.id); closeModal(); },
  });
}
setInterval(() => { const el = document.getElementById('timer'); const t = S.ui.timer; if (el && t) { const s = Math.floor((Date.now() - t.start) / 1000); el.textContent = `${String(Math.floor(s / 60)).padStart(2, '0')}:${String(s % 60).padStart(2, '0')}`; } }, 1000);

function copyText(t, ok) {
  const fallback = () => { const a = document.createElement('textarea'); a.value = t; document.body.appendChild(a); a.select(); try { document.execCommand('copy'); toast(ok); } catch { toast('No se pudo copiar'); } a.remove(); };
  if (navigator.clipboard?.writeText) navigator.clipboard.writeText(t).then(() => toast(ok), fallback); else fallback();
}

// ================= REGISTRO =================
export const studioViews = { pedidos: vPedidos, clientes: vClientes, cobros: vCobros, consumibles: vConsumibles, ganancias: vGanancias, tutoriales: vTutoriales };
export const studioActions = {
  job: el => { closeModal(); openJob(el.dataset.id); },
  'job-new': el => { closeModal(); const pre = {}; if (el.dataset.date) { pre.date = C.iso(C.noon(C.fromKey(el.dataset.date))); pre.stage = 'progress'; } if (el.dataset.client) pre.clientId = el.dataset.client; newJobForm(pre); },
  'job-edit': el => { closeModal(); jobForm(structuredClone(jobById(el.dataset.id)), false); },
  'job-stage': el => { const j = { ...jobById(el.dataset.id) }; j.payments = [...j.payments]; j.stage = el.dataset.v; j.delivered = j.stage === 'delivered'; if (j.delivered && !j.deliveredDate) j.deliveredDate = C.iso(new Date()); if (!j.delivered) delete j.deliveredDate; C.saveJob(D().studio, j); save(); render(); openJob(j.id); },
  'jpay-new': el => { closeModal(); jobPayForm(jobById(el.dataset.id)); },
  'job-portfolio': el => { const j = jobById(el.dataset.id); if (j) { closeModal(); addJobToPortfolio(j); } },
  'jpay-del': el => { const j = jobById(el.dataset.id); j.payments = j.payments.filter(p => p.id !== el.dataset.p); save(); render(); openJob(j.id); },
  'job-reminder': el => copyText(reminderText(jobById(el.dataset.id)), 'Recordatorio copiado; pégalo en el chat del cliente'),
  'qq-save': () => { const q = S.ui.qq; newJobForm({ kind: q.kind, faces: Number(q.faces), color: q.color === true || q.color === 'true', size: Number(q.size), hours: Number(q.hours), addSomething: q.add, removeSomething: q.rem, improve: q.imp, date: C.iso(C.noon(C.addDays(new Date(), Number(q.days)))) }); },
  prices: () => pricesForm(),
  frames: () => framesModal(),
  'frame-add': () => { const w = Number(document.getElementById('fr-w').value), h = Number(document.getElementById('fr-h').value); if (!(w > 0 && h > 0)) { toast('Escribe ancho y alto'); return; } D().studio.frames.push({ id: C.uuid(), width: w, height: h, quantity: parseInt(document.getElementById('fr-q').value) || 0, price: Number(document.getElementById('fr-p').value) || 0 }); save(); framesModal(); },
  'frame-qty': el => { const f = D().studio.frames.find(f => f.id === el.dataset.id); f.quantity = Math.max(0, f.quantity + Number(el.dataset.v)); save(); framesModal(); },
  'frame-del': el => { D().studio.frames = D().studio.frames.filter(f => f.id !== el.dataset.id); save(); framesModal(); },
  'client-sel': el => { S.ui.cSel = el.dataset.id; render(); },
  'client-new': () => clientForm(null),
  'client-edit': el => clientForm(clientById(el.dataset.id)),
  'clients-csv': () => import('./app.js').then(m => m.saveFile(`clientes-${C.dayKey(new Date())}.csv`, C.csv([['Nombre', 'Contacto', 'Teléfono', 'Usuario', 'Pedidos', 'Pagado', 'Debe', 'Notas'], ...D().pc.clients.map(c => { const s = clientStats(c); return [c.name, C.CHANNELS[c.channel], c.phone, c.handle, s.jobs.length, s.paid, s.owes, c.notes]; })]), true)),
  supply: el => openConsumable(D().pc.consumables.find(c => c.id === el.dataset.id)),
  'supply-new': () => openConsumable(null),
  buy: el => purchaseForm(el.dataset.id),
  'shop-menu': el => { const c = D().pc.consumables.find(c => c.id === el.dataset.id); modal(`<h2>Buscar «${esc(c.name)}»</h2><p class="s">Se abre en tu navegador para comparar precios.</p><div class="stack"><button class="btn" data-act="shop" data-id="${c.id}" data-v="ml">Mercado Libre</button><button class="btn ghost" data-act="shop" data-id="${c.id}" data-v="amz">Amazon México</button>${c.url ? `<button class="btn ghost" data-act="open-url" data-url="${esc(c.url)}">Mi enlace guardado</button>` : ''}${c.supplier ? `<p class="s">Proveedor: ${esc(c.supplier)}</p>` : ''}</div><div class="foot"><button class="btn ghost" data-act="close">Cerrar</button></div>`); },
  shop: el => { closeModal(); const c = D().pc.consumables.find(c => c.id === el.dataset.id); const q = c.name; openUrl(el.dataset.v === 'ml' ? `https://listado.mercadolibre.com.mx/${encodeURIComponent(q.toLowerCase().replace(/\s+/g, '-'))}` : `https://www.amazon.com.mx/s?k=${encodeURIComponent(q)}`); },
  'sale-new': () => saleForm(null),
  sale: el => saleForm(D().pc.sales.find(s => s.id === el.dataset.id)),
  products: () => productsModal(),
  'product-add': () => { const name = document.getElementById('pr-name').value.trim(); if (!name) { toast('Escribe el nombre'); return; } D().pc.products.push({ id: C.uuid(), name, price: Number(document.getElementById('pr-price').value) || 0, kind: document.getElementById('pr-kind').value }); save(); productsModal(); },
  'product-del': el => { D().pc.products = D().pc.products.filter(p => p.id !== el.dataset.id); save(); productsModal(); },
  'tut-new': () => tutorialForm(null),
  'tut-edit': el => tutorialForm(D().pc.tutorials.find(t => t.id === el.dataset.id)),
  'tut-done': el => { const pc = D().pc, id = el.dataset.id, own = pc.tutorials.find(t => t.id === id); if (own) own.done = !own.done; else { pc.doneTutorials = pc.doneTutorials || []; pc.doneTutorials = pc.doneTutorials.includes(id) ? pc.doneTutorials.filter(x => x !== id) : [...pc.doneTutorials, id]; } commit(); },
  'tut-hide': el => { D().pc.hiddenTutorials.push(el.dataset.id); commit(); },
  'tut-unhide': () => { D().pc.hiddenTutorials = []; commit(); },
  'practice-new': el => practiceForm(el.dataset.v, 30, el.dataset.t || ''),
  'practice-del': el => { D().pc.practice = D().pc.practice.filter(p => p.id !== el.dataset.id); commit(); },
  'practice-goal': () => form({ title: 'Meta de práctica semanal', values: { h: (D().pc.practiceGoalMin || 300) / 60 }, fields: [{ k: 'h', label: 'Horas por semana', type: 'number', min: 0.5, step: 0.5 }], onSave: x => { D().pc.practiceGoalMin = Math.round((Number(x.h) || 5) * 60); } }),
  'timer-start': () => { S.ui.timer = { start: Date.now(), tech: S.ui.timerTech || TECHNIQUES[0] }; render(); },
  'timer-stop': () => { const t = S.ui.timer; S.ui.timer = null; render(); practiceForm(t.tech, Math.max(1, Math.round((Date.now() - t.start) / 60000))); },
};
export const studioChange = {
  qq: el => { const q = S.ui.qq; const k = el.dataset.k; q[k] = el.type === 'checkbox' ? el.checked : (el.value === 'true' ? true : el.value === 'false' ? false : el.value); render(); },
  'cob-job': el => { S.ui.cobJob = el.value; render(); },
  'timer-tech': el => { S.ui.timerTech = el.value; },
};
