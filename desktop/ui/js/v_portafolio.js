// Estudio · Portafolio: fotos de tus dibujos y tatuajes terminados, para enseñarlos a tus clientes.
import * as C from './core.js';
import { S, esc, fDate, pl, stat, chips, PLUS, head, empty, toast, commit, save, render, modal, closeModal, form, confirmBox, isApp } from './app.js';
import { photoUrl, photoGrid, PH, lightbox, releasePhotos } from './fotos.js';

const D = () => S.data;
const items = () => D().pc.portfolio || (D().pc.portfolio = []);
const byId = id => items().find(p => p.id === id);
export const DRAWING_STYLES = ['Retrato', 'Realismo', 'Caricatura', 'Lettering', 'Graffiti', 'Ilustración', 'Boceto', 'Otro'];
const KIND = { drawing: ['Dibujo', 'var(--sky)'], tattoo: ['Tatuaje', 'var(--pink)'] };

function filtered() {
  const f = S.ui.pfF || 'all', q = (S.ui.pfQ || '').trim().toLowerCase();
  return items().filter(p => (f === 'all' || (f === 'featured' ? p.featured : f === 'drawing' || f === 'tattoo' ? p.kind === f : p.style === f))
    && (!q || [p.title, p.style, p.client, p.notes, ...(p.tags || [])].some(v => (v || '').toLowerCase().includes(q))))
    .sort((a, b) => (b.featured ? 1 : 0) - (a.featured ? 1 : 0) || C.parse(b.date) - C.parse(a.date));
}
function tile(p) {
  const [kl, kc] = KIND[p.kind] || KIND.drawing, cover = p.photos?.[0];
  return `<button class="pf" data-act="pf-open" data-id="${p.id}">${cover ? `<img src="${esc(photoUrl(cover, true))}" alt="" loading="lazy" onerror="this.replaceWith(Object.assign(document.createElement('span'),{className:'pf-none',textContent:'Sin foto'}))">` : '<span class="pf-none">Sin foto</span>'}
    <span class="pf-info"><span style="display:flex;justify-content:space-between;gap:6px"><b class="ell">${p.featured ? '★ ' : ''}${esc(p.title || 'Sin título')}</b>${p.photos?.length > 1 ? `<span class="s">${p.photos.length} fotos</span>` : ''}</span><span class="s"><span style="color:${kc};font-weight:700">${kl}</span>${p.style ? ' · ' + esc(p.style) : ''} · ${fDate(p.date)}</span></span></button>`;
}
function vPortafolio() {
  const all = items(), list = filtered(), f = S.ui.pfF || 'all';
  const styles = [...new Set(all.map(p => p.style).filter(Boolean))];
  const count = {}; for (const p of all) if (p.style) count[p.style] = (count[p.style] || 0) + 1;
  const topStyle = Object.entries(count).sort((a, b) => b[1] - a[1])[0];
  const pending = D().studio.jobs.filter(j => j.delivered && !all.some(p => p.jobId === j.id)).sort((a, b) => C.parse(b.deliveredDate || b.date) - C.parse(a.deliveredDate || a.date)).slice(0, 4);
  const body = !all.length
    ? `<div class="p">${empty('Tu portafolio está vacío', 'Sube fotos de tus dibujos y tatuajes terminados para enseñarlos a tus clientes. También puedes agregar un pedido entregado con un clic.')}<div class="chips" style="justify-content:center"><button class="btn" data-act="pf-new">${PLUS}Agregar trabajo</button></div></div>`
    : list.length ? `<div class="pfgrid">${list.map(tile).join('')}</div>` : `<div class="p">${empty('Nada con este filtro', 'Prueba con «Todo».')}</div>`;
  return head('Estudio', 'Portafolio', `${isApp ? '<button class="btn ghost" data-act="photos-folder">Abrir carpeta</button>' : ''}${list.some(p => p.photos?.length) ? '<button class="btn ghost" data-act="pf-present">Presentar a un cliente</button>' : ''}<button class="btn" data-act="pf-new">${PLUS}Agregar trabajo</button>`)
    + `<div class="grid g4">${stat('Trabajos', all.length, pl(all.reduce((t, p) => t + (p.photos?.length || 0), 0), 'foto', 'fotos'), true)}${stat('Dibujos', all.filter(p => p.kind === 'drawing').length, '', false, 'var(--sky)')}${stat('Tatuajes', all.filter(p => p.kind === 'tattoo').length, '', false, 'var(--pink)')}${stat('Estilo que más muestras', topStyle ? esc(topStyle[0]) : '—', topStyle ? pl(topStyle[1], 'trabajo', 'trabajos') : 'Elige el estilo de cada trabajo')}</div>`
    + (pending.length ? `<section class="p stack" style="gap:8px"><h2 class="h">Pedidos entregados que aún no están en tu portafolio</h2><div class="chips">${pending.map(j => `<button class="btn ghost sm" data-act="pf-from-job" data-id="${j.id}">${PLUS}${esc(C.jobTitle(j))} · ${esc(j.client || 'Cliente')}</button>`).join('')}</div></section>` : '')
    + (all.length ? `<div class="chips"><input type="search" data-search="pfQ" value="${esc(S.ui.pfQ || '')}" placeholder="Buscar por título, estilo, cliente o etiqueta" aria-label="Buscar en el portafolio" style="max-width:320px">${chips('pfF', [['all', 'Todo'], ['featured', '★ Destacados'], ['drawing', 'Dibujos'], ['tattoo', 'Tatuajes'], ...styles.map(s => [s, s])], f)}</div>` : '')
    + body;
}

function openItem(id) {
  const p = byId(id); if (!p) return;
  const [kl, kc] = KIND[p.kind] || KIND.drawing, job = D().studio.jobs.find(j => j.id === p.jobId);
  modal(`<div style="display:flex;justify-content:space-between;gap:12px;align-items:flex-start"><div><p class="s" style="color:${kc};font-weight:700">${kl}${p.style ? ' · ' + esc(p.style) : ''}</p><h2>${p.featured ? '★ ' : ''}${esc(p.title || 'Sin título')}</h2><p class="s">${fDate(p.date)} ${C.parse(p.date).getFullYear()}${p.client ? ' · ' + esc(p.client) : ''}</p></div><button class="btn ghost sm" data-act="pf-star" data-id="${p.id}">${p.featured ? 'Quitar de destacados' : '★ Destacar'}</button></div>
    ${photoGrid(p.photos, { target: 'port', id: p.id, label: 'Agregar fotos del trabajo' })}
    ${(p.tags || []).length ? `<div class="chips">${p.tags.map(t => `<span class="chip static">${esc(t)}</span>`).join('')}</div>` : ''}
    ${p.notes ? `<p class="s" style="white-space:pre-wrap">${esc(p.notes)}</p>` : ''}
    <div class="foot">${job ? `<button class="btn ghost" data-act="job" data-id="${job.id}">Ver pedido</button>` : ''}${p.photos?.length ? `<button class="btn ghost" data-act="pf-show" data-id="${p.id}">Ver en grande</button>` : ''}<button class="btn ghost" data-act="pf-edit" data-id="${p.id}">Editar</button><button class="btn" data-act="close">Listo</button></div>`, { wide: true });
}

let editing = null;   // el formulario abierto, para que las fotos nuevas lleguen a él
function itemForm(p, preset = {}) {
  const isNew = !p;
  p = p || { id: C.uuid(), title: '', kind: 'drawing', style: '', date: C.iso(C.noon(new Date())), photos: [], jobId: '', clientId: '', client: '', tags: [], notes: '', featured: false, ...preset };
  const d = D(), jobs = d.studio.jobs.filter(j => j.stage !== 'quote').sort((a, b) => C.parse(b.date) - C.parse(a.date));
  const v = { ...p, date: C.dayKey(C.parse(p.date)), tags: (p.tags || []).join(', '), photos: [...(p.photos || [])], added: [] };
  const f = form({
    title: isNew ? 'Agregar al portafolio' : 'Editar trabajo', values: v, wide: true,
    fields: [
      { k: 'title', label: 'Título', placeholder: 'Ej. Retrato familiar a color' },
      { k: 'kind', label: 'Tipo', type: 'select', options: [['drawing', 'Dibujo'], ['tattoo', 'Tatuaje']] },
      { k: 'style', label: 'Estilo', type: 'select', options: [['', 'Sin elegir'], ...C.TATTOO_STYLES.map(s => [s, s])], show: x => x.kind === 'tattoo' },
      { k: 'style', label: 'Estilo', type: 'select', options: [['', 'Sin elegir'], ...DRAWING_STYLES.map(s => [s, s])], show: x => x.kind !== 'tattoo' },
      { k: 'date', label: 'Fecha', type: 'date' },
      { k: 'jobId', label: 'Pedido (opcional)', type: 'select', options: [['', 'Ninguno'], ...jobs.map(j => [j.id, `${C.jobTitle(j)} · ${j.client || 'Cliente'}`])] },
      { k: 'tags', label: 'Etiquetas separadas por coma', full: true, placeholder: 'Ej. mascotas, color, grafito' },
      { k: 'notes', label: 'Notas', type: 'textarea', full: true, placeholder: 'Materiales, horas, lo que aprendiste…' },
      { k: 'featured', label: '★ Destacado (aparece primero)', type: 'check' },
      { k: 'photos', type: 'html', full: true, html: x => `<p class="k" style="margin:0 0 8px">Fotos</p>${photoGrid(x.photos, { target: 'pform', id: p.id, label: 'Agregar fotos del trabajo terminado' })}${x.jobId && (d.studio.jobs.find(j => j.id === x.jobId)?.pcPhotos || []).some(n => !x.photos.includes(n)) ? '<button class="link" data-act="pf-use-refs" style="margin-top:6px">Usar también las fotos de referencia del pedido</button>' : ''}` },
    ],
    onSave: x => {
      if (!x.photos.length && !x.title.trim()) { toast('Agrega una foto o un título'); return false; }
      const job = d.studio.jobs.find(j => j.id === x.jobId);
      const removed = (p.photos || []).filter(n => !x.photos.includes(n));
      Object.assign(p, { title: x.title.trim() || (job ? C.jobTitle(job) : ''), kind: x.kind, style: x.style, date: C.iso(C.noon(C.fromKey(x.date || C.dayKey(new Date())))), jobId: x.jobId || '', clientId: job?.clientId || p.clientId || '', client: job?.client || p.client || '',
        tags: x.tags.split(',').map(t => t.trim()).filter(Boolean), notes: x.notes, featured: !!x.featured, photos: [...x.photos] });
      if (isNew) items().push(p);
      editing = null;
      releasePhotos(removed);
      toast(isNew ? 'Agregado a tu portafolio' : 'Cambios guardados');
    },
    onDelete: isNew ? null : () => { const names = p.photos || []; D().pc.portfolio = items().filter(z => z.id !== p.id); editing = null; releasePhotos(names); closeModal(); toast('Trabajo eliminado'); },
    deleteLabel: 'Eliminar del portafolio',
    onClose: () => { if (editing) { releasePhotos(editing.vals.added); editing = null; } },
  });
  editing = { ...f, id: p.id };
  f.m.addEventListener('click', e => {
    if (e.target.closest('[data-act=pf-use-refs]')) { f.read(); const job = d.studio.jobs.find(j => j.id === f.vals.jobId); for (const n of job?.pcPhotos || []) if (!f.vals.photos.includes(n)) f.vals.photos.push(n); f.redraw(); }
  });
}

// Fotos en el trabajo ya guardado.
PH.port = {
  get: id => byId(id)?.photos || [],
  title: id => byId(id)?.title || '',
  add: (id, names) => { const p = byId(id); if (!p) return; p.photos.push(...names); save(); render(); openItem(id); toast(pl(names.length, 'foto agregada', 'fotos agregadas')); },
  remove: (id, name) => confirmBox('¿Quitar esta foto del portafolio?', () => { const p = byId(id); if (!p) return; p.photos = p.photos.filter(n => n !== name); save(); releasePhotos([name]); render(); openItem(id); }, 'Quitar'),
};
// Fotos dentro del formulario (se guardan al tocar Guardar).
PH.pform = {
  get: () => editing?.vals.photos || [],
  title: () => editing?.vals.title || '',
  add: (id, names) => { if (!editing) { releasePhotos(names); return; } editing.read(); editing.vals.photos.push(...names); editing.vals.added.push(...names); editing.redraw(); },
  remove: (id, name) => { if (!editing) return; editing.read(); editing.vals.photos = editing.vals.photos.filter(n => n !== name); editing.redraw(); },
};

export function addJobToPortfolio(job) {
  const done = items().find(p => p.jobId === job.id);
  if (done) { openItem(done.id); return; }
  itemForm(null, { title: C.jobTitle(job), kind: job.kind, style: job.style || (job.kind === 'drawing' ? 'Retrato' : ''), date: job.deliveredDate || job.date, jobId: job.id, clientId: job.clientId || '', client: job.client || '' });
}
/// Fotos del portafolio de un cliente (para su ficha).
export const clientPortfolio = clientId => items().filter(p => p.clientId === clientId && p.photos?.length);

export const portfolioViews = { portafolio: vPortafolio };
export const portfolioActions = {
  'pf-new': () => itemForm(null),
  'pf-open': el => openItem(el.dataset.id),
  'pf-edit': el => { closeModal(); itemForm(byId(el.dataset.id)); },
  'pf-star': el => { const p = byId(el.dataset.id); if (p) { p.featured = !p.featured; commit(); openItem(p.id); } },
  'pf-show': el => { const p = byId(el.dataset.id); if (p) lightbox(p.photos.map(name => ({ name, title: p.title, sub: p.style })), 0); },
  'pf-present': () => { const list = filtered().flatMap(p => (p.photos || []).map(name => ({ name, title: p.title, sub: [KIND[p.kind]?.[0], p.style].filter(Boolean).join(' · ') }))); if (list.length) lightbox(list, 0, { present: true }); },
  'pf-from-job': el => { closeModal(); const j = D().studio.jobs.find(x => x.id === el.dataset.id); if (j) addJobToPortfolio(j); },
};
export const portfolioChange = {};
