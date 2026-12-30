// Cuota para PC · fotos de referencia de los pedidos y del portafolio.
//
// Las fotos se reducen aquí mismo (1600 px, como en el iPhone) y se guardan en la carpeta
// «Estudio» junto a los datos, con una miniatura de 400 px para las cuadrículas.
// La app las muestra con foto://nombre.jpg (http://foto.localhost/… en Windows).
import { S, esc, toast, call, isApp } from './app.js';

const MAX = 1600, MINI = 420;
const core = () => window.__TAURI__?.core;

/// Dirección para mostrar una foto (mini = la miniatura).
export function photoUrl(name, mini = false) {
  if (!name) return '';
  const file = mini ? name.replace(/\.jpg$/, '-mini.jpg') : name;
  const c = core();
  if (c?.convertFileSrc) return c.convertFileSrc(file, 'foto');
  // Sin la app (pruebas en el navegador): se guardan en localStorage.
  return localStorage.getItem('cuota-foto-' + file) || '';
}

async function shrink(file, max, quality) {
  const bmp = await createImageBitmap(file);
  const scale = Math.min(1, max / Math.max(bmp.width, bmp.height, 1));
  const w = Math.max(1, Math.round(bmp.width * scale)), h = Math.max(1, Math.round(bmp.height * scale));
  const cv = document.createElement('canvas');
  cv.width = w; cv.height = h;
  const ctx = cv.getContext('2d');
  ctx.fillStyle = '#fff'; ctx.fillRect(0, 0, w, h);   // las PNG transparentes quedan sobre blanco
  ctx.imageSmoothingQuality = 'high';
  ctx.drawImage(bmp, 0, 0, w, h);
  bmp.close?.();
  return cv.toDataURL('image/jpeg', quality);
}

/// Reduce y guarda las imágenes. Devuelve los nombres guardados.
export async function savePhotos(files) {
  const list = [...(files || [])].filter(f => /^image\//.test(f.type) || /\.(jpe?g|png|webp|gif|bmp|avif)$/i.test(f.name || ''));
  if (!list.length) { if (files?.length) toast('Esos archivos no son imágenes'); return []; }
  const names = [];
  let failed = 0;
  if (list.length > 1) toast(`Guardando ${list.length} fotos…`);
  for (const f of list) {
    try {
      const data = await shrink(f, MAX, 0.86), mini = await shrink(f, MINI, 0.8);
      let name;
      if (isApp) name = await call('photo_save', { data, mini });
      else {
        name = (crypto.randomUUID?.() || String(Date.now() + Math.random())).replace(/[^\w-]/g, '').toUpperCase() + '.jpg';
        try { localStorage.setItem('cuota-foto-' + name, data); localStorage.setItem('cuota-foto-' + name.replace(/\.jpg$/, '-mini.jpg'), mini); } catch { failed++; continue; }
      }
      names.push(name);
    } catch { failed++; }
  }
  if (failed) toast(failed === 1 ? 'Una imagen no se pudo leer (prueba con JPG o PNG)' : `${failed} imágenes no se pudieron leer (prueba con JPG o PNG)`);
  return names;
}

/// Todas las fotos que siguen en uso (pedidos y portafolio).
export function photoRefs(d = S.data) {
  const set = new Set();
  for (const j of d.studio.jobs) for (const n of j.pcPhotos || []) set.add(n);
  for (const p of d.pc.portfolio || []) for (const n of p.photos || []) set.add(n);
  return set;
}
/// Borra del disco las fotos que ya nadie usa. Llamar después de quitar la referencia.
export function releasePhotos(names) {
  const used = photoRefs();
  const gone = [...new Set(names || [])].filter(n => !used.has(n));
  if (!gone.length) return;
  if (isApp) call('photo_delete', { names: gone }).catch(() => {});
  else for (const n of gone) { localStorage.removeItem('cuota-foto-' + n); localStorage.removeItem('cuota-foto-' + n.replace(/\.jpg$/, '-mini.jpg')); }
}

/// Abre el selector de archivos de Windows (varias imágenes).
export function pickImages() {
  return new Promise(res => {
    const i = document.createElement('input');
    i.type = 'file'; i.accept = 'image/*'; i.multiple = true;
    i.onchange = () => res([...i.files]);
    i.click();
  });
}

const CAM = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M4 7h3l2-3h6l2 3h3v12H4z"/><circle cx="12" cy="13" r="3.5"/></svg>';

/// Cuadrícula de fotos que acepta agregar (botón, arrastrar o Ctrl+V), ver y quitar.
/// target: 'job' | 'port' | 'form'; id: el pedido o trabajo.
export function photoGrid(names, { target, id = '', editable = true, label = 'Agregar fotos', iphone = 0 } = {}) {
  const tiles = (names || []).map((n, i) => `<div class="ph"><button class="ph-img" data-act="ph-view" data-target="${target}" data-id="${esc(id)}" data-i="${i}" aria-label="Ver foto ${i + 1}"><img src="${esc(photoUrl(n, true))}" alt="" loading="lazy" onerror="this.closest('.ph').classList.add('missing')"></button>${editable ? `<button class="ph-del" data-act="ph-del" data-target="${target}" data-id="${esc(id)}" data-n="${esc(n)}" aria-label="Quitar foto ${i + 1}" title="Quitar foto">×</button>` : ''}</div>`).join('');
  const add = editable ? `<button class="ph-add" data-act="ph-add" data-target="${target}" data-id="${esc(id)}">${CAM}<span>${names?.length ? 'Más fotos' : label}</span><small>o arrástralas aquí · Ctrl+V</small></button>` : '';
  const phone = iphone ? `<p class="s" style="grid-column:1/-1">${iphone === 1 ? 'Hay 1 foto' : `Hay ${iphone} fotos`} de referencia guardada${iphone === 1 ? '' : 's'} en el iPhone.</p>` : '';
  return `<div class="phgrid" data-drop="${target}" data-id="${esc(id)}">${tiles}${add}${phone}</div>`;
}

// ---------- Visor a pantalla completa ----------
const LB = { list: [], i: 0, title: '', timer: null };
export function lightbox(list, start = 0, { title = '', present = false } = {}) {
  if (!list?.length) return;
  LB.list = list; LB.i = Math.max(0, Math.min(list.length - 1, start)); LB.title = title;
  let el = document.getElementById('lightbox');
  if (!el) { el = document.createElement('div'); el.id = 'lightbox'; el.setAttribute('role', 'dialog'); el.setAttribute('aria-modal', 'true'); document.body.appendChild(el); }
  clearInterval(LB.timer); LB.timer = null;
  if (present) { LB.timer = setInterval(() => step(1), 5000); el.requestFullscreen?.().catch(() => {}); }
  drawLB();
}
function drawLB() {
  const el = document.getElementById('lightbox'); if (!el) return;
  const it = LB.list[LB.i], n = LB.list.length;
  el.innerHTML = `<div class="lb-top"><div class="grow"><b>${esc(it.title || LB.title)}</b>${it.sub ? `<span class="s"> · ${esc(it.sub)}</span>` : ''}</div><span class="s">${LB.i + 1} de ${n}</span>
    ${isApp ? `<button class="btn ghost sm" data-lb="open">Abrir en el visor de Windows</button>` : ''}${n > 1 ? `<button class="btn ghost sm" data-lb="play">${LB.timer ? 'Pausar' : 'Presentar'}</button>` : ''}<button class="btn sm" data-lb="close">Cerrar</button></div>
    <div class="lb-stage">${n > 1 ? '<button class="lb-nav" data-lb="prev" aria-label="Anterior">‹</button>' : ''}<img src="${esc(photoUrl(it.name))}" alt="${esc(it.title || '')}" onerror="this.replaceWith(Object.assign(document.createElement('p'),{className:'s',textContent:'Esta foto no está en esta PC.'}))">${n > 1 ? '<button class="lb-nav" data-lb="next" aria-label="Siguiente">›</button>' : ''}</div>
    ${n > 1 ? `<div class="lb-strip">${LB.list.map((x, i) => `<button data-lb="go" data-i="${i}" class="${i === LB.i ? 'on' : ''}" aria-label="Foto ${i + 1}"><img src="${esc(photoUrl(x.name, true))}" alt="" loading="lazy"></button>`).join('')}</div>` : ''}`;
  el.querySelector('.lb-strip .on')?.scrollIntoView({ block: 'nearest', inline: 'center' });
}
function step(d) { LB.i = (LB.i + d + LB.list.length) % LB.list.length; drawLB(); }
export function closeLightbox() {
  clearInterval(LB.timer); LB.timer = null;
  document.getElementById('lightbox')?.remove();
  if (document.fullscreenElement) document.exitFullscreen?.().catch(() => {});
}
export const lightboxOpen = () => !!document.getElementById('lightbox');

document.addEventListener('click', e => {
  const b = e.target.closest('[data-lb]'); if (!b) return;
  const a = b.dataset.lb;
  if (a === 'close') closeLightbox();
  else if (a === 'prev') step(-1);
  else if (a === 'next') step(1);
  else if (a === 'go') { LB.i = Number(b.dataset.i); drawLB(); }
  else if (a === 'open') call('photo_open', { name: LB.list[LB.i].name }).catch(err => toast(String(err)));
  else if (a === 'play') { if (LB.timer) { clearInterval(LB.timer); LB.timer = null; } else LB.timer = setInterval(() => step(1), 5000); drawLB(); }
});
// Las teclas del visor van primero (Esc no cierra la ventana de abajo).
document.addEventListener('keydown', e => {
  if (!lightboxOpen()) return;
  if (e.key === 'Escape') closeLightbox();
  else if (e.key === 'ArrowLeft') step(-1);
  else if (e.key === 'ArrowRight' || e.key === ' ') step(1);
  else return;
  e.preventDefault(); e.stopImmediatePropagation();
}, true);
document.addEventListener('click', e => { if (e.target.id === 'lightbox' || e.target.classList?.contains('lb-stage')) closeLightbox(); });

// ---------- Arrastrar y pegar ----------
// Cada lugar con fotos registra aquí cómo leerlas, agregarlas y quitarlas:
// PH[target] = { get(id) → nombres, add(id, nombres), remove(id, nombre), title(id) }.
export const PH = {};
async function dropInto(zone, files) {
  const fn = PH[zone.dataset.drop]?.add; if (!fn) return;
  const names = await savePhotos(files);
  if (names.length) fn(zone.dataset.id, names);
}
document.addEventListener('dragover', e => {
  const z = e.target.closest?.('[data-drop]');
  if (!e.dataTransfer?.types?.includes('Files')) return;
  e.preventDefault();
  e.dataTransfer.dropEffect = z ? 'copy' : 'none';
  document.querySelectorAll('.phgrid.over').forEach(x => x !== z && x.classList.remove('over'));
  z?.classList.add('over');
});
document.addEventListener('dragleave', e => { const z = e.target.closest?.('[data-drop]'); if (z && !z.contains(e.relatedTarget)) z.classList.remove('over'); });
document.addEventListener('drop', e => {
  if (!e.dataTransfer?.files?.length) return;
  e.preventDefault();
  const z = e.target.closest?.('[data-drop]');
  document.querySelectorAll('.phgrid.over').forEach(x => x.classList.remove('over'));
  if (z) dropInto(z, e.dataTransfer.files);
});
document.addEventListener('paste', e => {
  if (lightboxOpen()) return;
  const files = [...(e.clipboardData?.files || [])].filter(f => /^image\//.test(f.type));
  if (!files.length) return;
  const z = document.querySelector('.modal [data-drop]') || (!document.querySelector('.modal') && document.querySelector('#main [data-drop]'));
  if (!z) return;
  e.preventDefault();
  dropInto(z, files);
});
export async function addFromPicker(zoneTarget, id) {
  const files = await pickImages();
  const fn = PH[zoneTarget]?.add; if (!fn || !files.length) return;
  const names = await savePhotos(files);
  if (names.length) fn(id, names);
}

export const photoActions = {
  'ph-add': el => addFromPicker(el.dataset.target, el.dataset.id),
  'ph-del': el => { const t = PH[el.dataset.target]; if (t) t.remove(el.dataset.id, el.dataset.n); },
  'ph-view': el => {
    const t = PH[el.dataset.target]; if (!t) return;
    const title = t.title?.(el.dataset.id) || '';
    lightbox(t.get(el.dataset.id).map(name => ({ name, title })), Number(el.dataset.i) || 0);
  },
};
