// Cuota para PC · los 9 estilos para ver tus gastos (los mismos del iPhone) y el menú
// del clic derecho de cada gasto.
import * as C from './core.js';
import { S, esc, money, money0, fDate, fRel, cap, DIAS, MESES, cardBg, render } from './app.js';

export const CARD_STYLES = [
  ['carousel', 'Baraja', 'M7 5h10v14H7z M3 7v10 M21 7v10'],
  ['wallet', 'Cartera', 'M3 6h18v4H3z M3 10h18v9H3z M16 14h2'],
  ['list', 'Lista', 'M8 6h13 M8 12h13 M8 18h13 M3 6h1 M3 12h1 M3 18h1'],
  ['compact', 'Compacta', 'M3 5h18 M3 9h18 M3 13h18 M3 17h18 M3 21h18'],
  ['grid', 'Cuadrícula', 'M3 3h8v8H3z M13 3h8v8h-8z M3 13h8v8H3z M13 13h8v8h-8z'],
  ['bars', 'Barras', 'M3 5h14 M3 10h18 M3 15h9 M3 20h12'],
  ['mosaic', 'Mosaico', 'M3 3h11v11H3z M16 3h5v6h-5z M16 11h5v10h-5z M3 16h11v5H3z'],
  ['timeline', 'Línea de tiempo', 'M6 3v18 M6 7h3 M6 12h3 M6 17h3 M12 7h9 M12 12h7 M12 17h8'],
  ['deck', 'Mazo', 'M6 8h12v13H6z M8 5h8 M10 2h4'],
];
export const styleLabel = k => (CARD_STYLES.find(x => x[0] === k) || CARD_STYLES[4])[1];
export const styleIcon = (k, size = 16) => `<svg viewBox="0 0 24 24" width="${size}" height="${size}" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="${(CARD_STYLES.find(x => x[0] === k) || CARD_STYLES[4])[2]}"/></svg>`;

const L = () => new C.Ledger(S.data);
export const color = s => /^#[0-9a-f]{6}/i.test(s.colorHex || '') ? s.colorHex.slice(0, 7) : '#7C5CFF';
export const mono = s => {
  if (s.iconEmoji) return esc(s.iconEmoji);
  const w = (s.name || '?').trim().split(/\s+/);
  return esc((w[0]?.[0] || '?').toUpperCase() + (w[1]?.[0] && /[\p{L}\p{N}]/u.test(w[1][0]) ? w[1][0].toUpperCase() : ''));
};
/// Ícono del servicio: iniciales o emoji sobre su color.
export const icon = (s, size = 36) => `<span class="mono" style="width:${size}px;height:${size}px;border-radius:${Math.round(size * .3)}px;font-size:${Math.round(size * .4)}px;background:${color(s)};color:${C.textOn(color(s))};box-shadow:inset 0 0 0 1px rgba(255,255,255,.18)">${mono(s)}</span>`;

export function dueText(s) {
  const du = C.due(s);
  if (!du) return s.status === 'cancelled' ? 'Cancelada' : s.status === 'paused' ? 'En pausa' : 'Pagado';
  if (C.isPaid(s, du.date)) return 'Pagado';
  if (du.overdue) return 'Vencido';
  if (C.trialRunning(s)) return 'Prueba · ' + fRel(du.date);
  const n = C.daysUntil(du.date);
  return n <= 7 ? fRel(du.date) : fDate(du.date);
}
/// Color de la fecha según la urgencia (como en la Lista del iPhone).
export function dueColor(s) {
  const du = C.due(s); if (!du) return 'var(--muted)';
  if (C.isPaid(s, du.date)) return 'var(--ok)';
  if (du.overdue) return 'var(--bad)';
  const n = C.daysUntil(du.date);
  return n <= 3 ? 'var(--warn)' : 'var(--muted)';
}
/// Lo que se cobra la próxima vez (o el monto típico).
export function amountOf(s) { const du = C.due(s); return du ? C.chargeAmount(s, du.date) : C.typicalAmount(s); }
/// Monto en su moneda y, si es otra, el equivalente en tu moneda.
function amountStack(s, big = false) {
  const a = amountOf(s), home = S.data.settings.homeCurrency;
  return `<span class="amt${big ? ' big' : ''}"><b>${s.isVariable ? '≈ ' : ''}${money(a, s.currency)}</b>${s.currency !== home ? `<small>≈ ${money(C.toHome(S.data, a, s.currency))}</small>` : ''}</span>`;
}
const dim = s => s.status !== 'active' ? 'opacity:.55;' : '';
const PEOPLE = '<svg viewBox="0 0 24 24" width="13" height="13" fill="currentColor" aria-label="Compartido"><circle cx="9" cy="8" r="3.4"/><path d="M2.5 20c0-3.6 2.9-6 6.5-6s6.5 2.4 6.5 6z"/><circle cx="17" cy="9" r="2.6"/><path d="M16.5 14c3 0 5 2 5 5h-4c0-2-.5-3.6-1-5z"/></svg>';

// ================= Cuadrícula =================
function gridTile(s) {
  const du = C.due(s), d = du ? C.daysUntil(du.date) : null;
  const count = du && !C.isPaid(s, du.date) ? `<span class="cd"><b>${du.overdue ? '!' : Math.max(0, d)}</b><small>${du.overdue ? 'vencido' : d === 1 ? 'día' : 'días'}</small></span>` : `<span class="pill">${esc(dueText(s))}</span>`;
  return `<button class="card" data-act="sub" data-id="${s.id}" style="${dim(s)}${cardBg(s.colorHex)}">
    <div style="display:flex;justify-content:space-between;align-items:flex-start;gap:6px"><span class="mono">${mono(s)}</span>${count}</div>
    <div class="ell" style="font-weight:700">${esc(s.name || 'Sin nombre')}</div>
    <div style="display:flex;justify-content:space-between;align-items:baseline;gap:6px">${amountStack(s)}<span class="ell" style="font-size:11px;opacity:.85">${esc(C.cycleText(s))}${s.isShared ? ' · compartido' : ''}</span></div></button>`;
}
function vGrid(list) { return `<div class="grid" style="grid-template-columns:repeat(auto-fill,minmax(180px,1fr));gap:10px">${list.map(gridTile).join('')}</div>`; }

// ================= Lista =================
function vList(list) {
  const Lg = L();
  return `<div class="p scroll"><table class="t"><thead><tr><th scope="col" style="width:30%">Gasto</th><th scope="col" style="width:18%">Categoría</th><th scope="col" style="width:14%">Ciclo</th><th scope="col" style="width:14%">Próximo</th><th scope="col" style="width:12%" class="r">Monto</th><th scope="col" style="width:12%" class="r">Al mes</th></tr></thead><tbody>${list.map(s => `<tr class="click" data-act="sub" data-id="${s.id}" style="${dim(s)}"><th scope="row"><span style="display:flex;align-items:center;gap:10px">${icon(s, 28)}<span class="ell">${esc(s.name)}</span>${s.isShared ? `<span class="s">${PEOPLE}</span>` : ''}</span></th>
    <td>${esc(C.CATEGORIES[s.category]?.[0] || '')}</td><td>${esc(C.cycleText(s))}</td><td style="color:${dueColor(s)};font-weight:600">${esc(dueText(s))}</td><td class="r b">${money(amountOf(s), s.currency)}</td><td class="r">${money(Lg.monthly(s))}</td></tr>`).join('')}</tbody></table></div>`;
}

// ================= Compacta =================
function vCompact(list) {
  return `<div class="p" style="padding:6px 4px">${list.map(s => { const du = C.due(s); return `<button class="crow" data-act="sub" data-id="${s.id}" style="${dim(s)}">${icon(s, 26)}<span class="grow ell b">${esc(s.name)}</span>${du ? `<span style="font-size:12px;font-weight:600;color:${du.overdue && !C.isPaid(s, du.date) ? 'var(--bad)' : 'var(--muted)'}">${du.overdue && !C.isPaid(s, du.date) ? 'Vencido' : fDate(du.date)}</span>` : `<span class="s">${esc(dueText(s))}</span>`}<b class="num" style="min-width:90px;text-align:right">${money(amountOf(s), s.currency)}</b></button>`; }).join('')}</div>`;
}

// ================= Barras =================
function vBars(list) {
  const Lg = L(), total = Math.max(Lg.monthlyTotal, 0.01), mx = Math.max(0.01, ...list.map(s => Lg.monthly(s)));
  return `<div class="stack" style="gap:10px">${list.map(s => {
    const m = Lg.monthly(s), frac = s.kind === 'oneTime' ? 0.08 : Math.max(0.06, m / mx), c = color(s);
    return `<button class="brow" data-act="sub" data-id="${s.id}" style="${dim(s)}"><span class="bfill" style="width:${Math.min(100, frac * 100).toFixed(1)}%;background:linear-gradient(90deg, ${c}8C, ${c}40)"></span>${icon(s, 36)}<span class="grow" style="text-align:left;min-width:0"><span class="b ell" style="display:block">${esc(s.name)}</span><span style="font-size:12px;font-weight:600;color:${dueColor(s)}">${esc(dueText(s))}</span></span><span style="text-align:right">${amountStack(s)}${s.kind !== 'oneTime' ? `<small class="s" style="display:block">${Math.round(m / total * 100)}% del mes</small>` : ''}</span></button>`;
  }).join('')}</div>`;
}

// ================= Cartera =================
function walletCard(s, i) {
  const du = C.due(s);
  const when = du ? (du.overdue && !C.isPaid(s, du.date) ? `⚠ Vencido · ${fDate(du.date)}` : `${fRel(du.date)} · ${fDate(du.date)}`) : C.STATUS[s.status];
  return `<button class="wcard" data-act="sub" data-id="${s.id}" style="${dim(s)}${cardBg(s.colorHex)};z-index:${i + 1}">
    <span class="wtop"><span class="mono" style="width:40px;height:40px">${mono(s)}</span><span class="grow" style="min-width:0"><b class="ell" style="display:block;font-size:15px">${esc(s.name)}</b><small style="opacity:.8">${esc(C.cycleText(s))}</small></span>${amountStack(s)}</span>
    <span class="wbot"><span>${esc(when)}</span><span class="grow"></span>${C.trialRunning(s) ? '<span class="pill">PRUEBA</span>' : ''}${s.isShared ? PEOPLE : ''}<span class="ell" style="max-width:180px">${esc(s.paymentLabel || C.METHODS[s.paymentMethod] || '')}</span></span></button>`;
}
function vWallet(list) { return `<div class="wallet">${list.map(walletCard).join('')}</div>`; }

// ================= Mosaico (cada cuadro mide lo que pesa en tu gasto) =================
function treemap(values, rect) {
  const out = values.map(() => null);
  const split = (idx, r) => {
    if (!idx.length) return;
    if (idx.length === 1) { out[idx[0]] = r; return; }
    const total = idx.reduce((t, i) => t + values[i], 0);
    let acc = 0, cut = 1;
    for (let k = 0; k < idx.length; k++) { acc += values[idx[k]]; if (acc >= total / 2) { cut = Math.max(1, Math.min(idx.length - 1, k + 1)); break; } }
    const a = idx.slice(0, cut), b = idx.slice(cut), fa = a.reduce((t, i) => t + values[i], 0) / Math.max(total, 1e-4);
    if (r.w >= r.h) { const w = r.w * fa; split(a, { x: r.x, y: r.y, w, h: r.h }); split(b, { x: r.x + w, y: r.y, w: r.w - w, h: r.h }); }
    else { const h = r.h * fa; split(a, { x: r.x, y: r.y, w: r.w, h }); split(b, { x: r.x, y: r.y + h, w: r.w, h: r.h - h }); }
  };
  split(values.map((_, i) => i), rect);
  return out;
}
function vMosaic(list) {
  const Lg = L();
  const items = list.map(s => [s, Math.max(s.kind === 'oneTime' ? Lg.toHome(s.amount, s.currency) / 12 : Lg.monthly(s), 1e-4)]).sort((a, b) => b[1] - a[1]);
  const total = Math.max(items.reduce((t, x) => t + x[1], 0), 1e-4);
  const height = Math.min(620, Math.max(300, items.length * 52));
  const width = Math.max(420, ((document.getElementById('main')?.clientWidth || 1000) - 380) * 0.98);
  const min = total * 0.025;
  const rects = treemap(items.map(x => Math.max(x[1], min)), { x: 0, y: 0, w: width, h: height });
  const tiles = items.map(([s, m], i) => {
    const r = rects[i], w = r.w - 5, h = r.h - 5, big = w > 140 && h > 110, tiny = w < 70 || h < 56;
    return `<button class="mtile" data-act="sub" data-id="${s.id}" title="${esc(s.name)} · ${money(m)}/mes" style="left:${(r.x / width * 100).toFixed(3)}%;top:${(r.y + 2.5).toFixed(1)}px;width:calc(${(r.w / width * 100).toFixed(3)}% - 5px);height:${Math.max(0, h).toFixed(1)}px;${cardBg(s.colorHex)};padding:${tiny ? 6 : 10}px">
      ${tiny ? '' : `<span class="mono" style="width:${big ? 38 : 24}px;height:${big ? 38 : 24}px;font-size:${big ? 15 : 10}px">${mono(s)}</span>`}<span class="grow"></span>
      <b class="ell" style="font-size:${big ? 15 : 12}px">${tiny ? mono(s) : esc(s.name)}</b>${tiny ? '' : `<span class="ell" style="font-size:${big ? 13 : 11}px;font-weight:600">${money0(m)}/mes</span>${big ? `<small style="opacity:.8">${Math.round(m / total * 100)}% de tu gasto</small>` : ''}`}</button>`;
  }).join('');
  return `<div class="mosaic" style="height:${height}px">${tiles}</div><p class="s" style="text-align:right">Tamaño = gasto mensual (${money(total)})</p>`;
}

// ================= Línea de tiempo =================
function vTimeline(list) {
  const Lg = L(), today = C.sod(new Date()), horizon = C.addDays(today, 120), ids = new Set(list.map(s => s.id));
  const charges = Lg.charges(today, horizon).filter(c => ids.has(c.sub.id));
  const weekEnd = C.addDays(C.weekStart(today), 7), nextEnd = C.addDays(weekEnd, 7);
  const secs = []; const shown = new Set();
  for (const c of charges) {
    const t = c.date < weekEnd ? 'Esta semana' : c.date < nextEnd ? 'La próxima semana' : cap(MESES[c.date.getMonth()]) + (c.date.getFullYear() !== today.getFullYear() ? ' ' + c.date.getFullYear() : '');
    if (secs.length && secs[secs.length - 1].t === t) secs[secs.length - 1].list.push(c); else secs.push({ t, list: [c] });
    shown.add(c.sub.id);
  }
  // Lo que se cobra más adelante (anuales, por ejemplo) y lo vencido.
  const later = list.filter(s => !shown.has(s.id)).map(s => { const du = C.due(s); if (!du) return null; const a = C.chargeAmount(s, du.date); return { sub: s, date: du.date, amount: a, home: Lg.toHome(a, s.currency) }; }).filter(Boolean).sort((a, b) => a.date - b.date);
  const overdue = later.filter(c => c.date < today), after = later.filter(c => c.date >= today);
  if (overdue.length) secs.unshift({ t: 'Vencidos', list: overdue, bad: true });
  if (after.length) secs.push({ t: 'Más adelante', list: after });
  if (!secs.length) return `<div class="p"><p class="s">Nada por cobrar en los próximos meses con este filtro.</p></div>`;
  return `<div class="stack" style="gap:18px">${secs.map(sec => `<div class="stack" style="gap:8px"><div style="display:flex;justify-content:space-between;align-items:baseline"><h3 class="h"${sec.bad ? ' style="color:var(--bad)"' : ''}>${sec.t}</h3><span class="s b">${money(sec.list.reduce((t, c) => t + c.home, 0))}</span></div>
    <div class="p" style="padding:4px 6px">${sec.list.map(c => { const paid = C.isPaid(c.sub, c.date); return `<button class="crow" data-act="sub" data-id="${c.sub.id}"><span style="width:40px;text-align:center;line-height:1.05"><b style="font-size:18px;display:block">${c.date.getDate()}</b><small class="s">${DIAS[c.date.getDay()].slice(0, 3)}</small></span><span style="width:3px;align-self:stretch;border-radius:3px;background:${color(c.sub)}"></span>${icon(c.sub, 32)}<span class="grow" style="min-width:0;text-align:left"><b class="ell" style="display:block">${esc(c.sub.name)}</b><small style="color:${paid ? 'var(--ok)' : 'var(--muted)'}">${paid ? 'Pagado' : esc(C.cycleText(c.sub))}</small></span><b class="num">${money(c.amount, c.sub.currency)}</b></button>`; }).join('')}</div></div>`).join('')}</div>`;
}

// ================= Baraja (carrusel 3D con panel de detalle) =================
const CW = 220, CH = 300, STEP = CW * 0.44, SCALES = [1.08, 0.88, 0.76, 0.66, 0.58];
function scaleAt(dist) { const i = Math.min(Math.floor(dist), SCALES.length - 1), j = Math.min(i + 1, SCALES.length - 1); return SCALES[i] + (SCALES[j] - SCALES[i]) * Math.min(1, Math.max(0, dist - i)); }
function carTransform(k) {
  const dist = Math.abs(k), cl = Math.max(-1, Math.min(1, k));
  return { t: `translateX(${(k * STEP + cl * CW * 0.14).toFixed(1)}px) scale(${scaleAt(dist).toFixed(3)}) rotateY(${(cl * -18).toFixed(1)}deg)`, z: Math.round(100 - dist * 10), dim: Math.min(0.55, dist * 0.24), hide: dist > 4.5 };
}
function pillText(s) {
  const du = C.due(s);
  if (!du) return s.status === 'active' ? 'Pagado' : C.STATUS[s.status];
  if (C.isPaid(s, du.date)) return 'Pagado';
  if (du.overdue) return 'Vencido';
  if (C.trialRunning(s)) return 'Prueba · ' + fRel(du.date);
  return fRel(du.date);
}
function carCard(s, i, idx) {
  const tr = carTransform(i - idx), home = S.data.settings.homeCurrency;
  const sub = s.isShared && s.members.length ? `Compartida entre ${s.members.length + 1}` : C.cycleText(s);
  const extra = s.currency !== home ? ` · Se cobra en ${s.currency}` : '';
  return `<div class="cc${i === idx ? ' on' : ''}" data-act="car-card" data-ci="${i}" data-id="${s.id}" role="button" tabindex="-1" aria-label="${esc(s.name)}" style="transform:${tr.t};z-index:${tr.z};--dim:${tr.dim};${tr.hide ? 'visibility:hidden;' : ''}${cardBg(s.colorHex)}">
    <span class="cpill">${esc(pillText(s))}</span><span class="grow"></span>
    <span class="cicon" style="background:radial-gradient(circle at 30% 25%, #ffffff55, ${color(s)} 55%, ${C.isLight(color(s)) ? '#0003' : '#0006'})">${mono(s)}</span><span class="grow"></span>
    <b class="ell" style="font-size:21px;max-width:100%">${esc(s.name)}</b><small class="ell" style="opacity:.85;max-width:100%">${esc(sub + extra)}</small></div>`;
}
function owedOn(s) {
  const p = C.currentPeriod(s); if (!p) return 0;
  const k = C.dayKey(p);
  return s.members.filter(m => !(m.paidPeriods || []).includes(k)).reduce((t, m) => t + (Number(m.share) || 0), 0);
}
export function carDetail(s) {
  if (!s) return '';
  const Lg = L(), du = C.due(s), up = C.upcoming(s, 3);
  const amt = du ? C.chargeAmount(s, du.date) : C.typicalAmount(s), mine = s.isShared ? Math.max(0, amt - C.othersShare(s)) : amt;
  const who = s.isShared ? 'PAGAS TÚ' : 'PAGAS';
  const head = du ? `${du.overdue && !C.isPaid(s, du.date) ? 'VENCIDO' : who} · ${DIAS[du.date.getDay()].slice(0, 3)} ${fDate(du.date)} ${du.date.getFullYear()}`.toUpperCase() : who;
  const usage = `<select data-act-change="sub-usage" data-id="${s.id}" aria-label="¿Cuánto la usas?" style="width:auto;min-height:34px">${Object.entries(C.USAGE).map(([k, l]) => `<option value="${k}" ${s.usage === k ? 'selected' : ''}>${k === 'unknown' ? '¿Cuánto la usas?' : l}</option>`).join('')}</select>`;
  return `<div class="p stack" style="gap:12px">
    <div style="display:flex;justify-content:space-between;align-items:flex-start;gap:10px"><div><p class="s" style="letter-spacing:.08em;font-weight:700">${esc(head)}</p>
      <p style="margin:2px 0 0;font-size:30px;font-weight:800;letter-spacing:-.02em" class="num">${s.isVariable ? '≈ ' : ''}${money(mine, s.currency)} <span class="s b">${esc(s.currency)}</span></p>
      ${s.kind !== 'oneTime' ? `<p class="s">${money(Lg.monthly(s))} al mes en promedio · ${esc(C.cycleText(s).toLowerCase())}</p>` : ''}</div>
      <button class="btn" data-act="sub" data-id="${s.id}" style="border-radius:99px">Ver detalle ›</button></div>
    ${up.length > 1 ? `<div class="ctl"><div class="ctl-line">${up.map((d, i) => `<span style="left:${(i / up.length * 100).toFixed(1)}%;background:${i === 0 ? 'var(--ok)' : '#5A5A66'}"></span>`).join('')}</div><div style="display:flex">${up.map(d => `<span class="b" style="flex:1;font-size:12px">${d.getDate()} ${MESES[d.getMonth()].slice(0, 3)} ${d.getFullYear()}</span>`).join('')}</div></div>` : ''}
    ${s.isShared && s.members.length ? `<div class="line"><span class="grow s" style="font-size:13px">Compartida · ${s.members.length} ${s.members.length === 1 ? 'persona' : 'personas'}</span><b>Te deben ${money(owedOn(s), s.currency)}</b></div>` : ''}
    <div class="line"><span class="grow s" style="font-size:13px">Pagas con</span><b>${esc(s.paymentLabel || C.METHODS[s.paymentMethod] || '')}</b></div>
    <div class="chips">${du && !C.isPaid(s, du.date) ? `<button class="btn sm" data-act="${s.isVariable ? 'pay' : 'sub-quick-pay'}" data-id="${s.id}" style="background:#1F3B2A;color:#7EE2A0">✓ Marcar pagado</button>` : ''}${usage}</div></div>`;
}
function vCarousel(list) {
  let idx = list.findIndex(s => s.id === S.ui.carId); if (idx < 0) idx = 0;
  const win = 9, start = Math.max(0, Math.min(idx - Math.floor(win / 2), list.length - win)), end = Math.min(list.length, start + win);
  const dots = Array.from({ length: end - start }, (_, n) => `<span class="${start + n === idx ? 'on' : ''}"></span>`).join('');
  return `<div class="carousel" data-n="${list.length}"><div class="car-stage" data-carousel tabindex="0" aria-label="Baraja de gastos. Usa las flechas para pasar.">${list.map((s, i) => carCard(s, i, idx)).join('')}</div>
    <button class="car-nav" data-act="car-step" data-v="-1" aria-label="Anterior" style="left:6px">‹</button><button class="car-nav" data-act="car-step" data-v="1" aria-label="Siguiente" style="right:6px">›</button></div>
    <div class="car-dots" aria-hidden="true">${dots}</div><div id="car-detail">${carDetail(list[idx])}</div>`;
}
function carList() { return [...document.querySelectorAll('[data-carousel] .cc')]; }
function carLayout(pos) {
  for (const el of carList()) {
    const i = Number(el.dataset.ci), tr = carTransform(i - pos);
    el.style.transform = tr.t; el.style.zIndex = tr.z; el.style.setProperty('--dim', tr.dim); el.style.visibility = tr.hide ? 'hidden' : '';
    el.classList.toggle('on', i === Math.round(pos));
  }
}
export function carGo(i) {
  const cards = carList(); if (!cards.length) return;
  i = Math.max(0, Math.min(cards.length - 1, i));
  S.ui.carId = cards[i].dataset.id;
  carLayout(i);
  const s = S.data.subscriptions.find(x => x.id === S.ui.carId);
  const det = document.getElementById('car-detail'); if (det) det.innerHTML = carDetail(s);
  const n = cards.length, win = 9, start = Math.max(0, Math.min(i - Math.floor(win / 2), n - win)), end = Math.min(n, start + win);
  const dots = document.querySelector('.car-dots'); if (dots) dots.innerHTML = Array.from({ length: end - start }, (_, k) => `<span class="${start + k === i ? 'on' : ''}"></span>`).join('');
}
const carIndex = () => Math.max(0, carList().findIndex(el => el.dataset.id === S.ui.carId));

// Arrastrar con el mouse, la rueda y las flechas.
let drag = null;
document.addEventListener('pointerdown', e => {
  const st = e.target.closest('[data-carousel]');
  if (st && e.button === 0) { drag = { kind: 'car', x: e.clientX, dx: 0, idx: carIndex(), moved: false }; st.classList.add('dragging'); return; }
  const top = e.target.closest('.dcard.top');
  if (top && e.button === 0) drag = { kind: 'deck', x: e.clientX, y: e.clientY, dx: 0, dy: 0, el: top, moved: false };
});
document.addEventListener('pointermove', e => {
  if (!drag) return;
  drag.dx = e.clientX - drag.x;
  if (Math.abs(drag.dx) > 6) drag.moved = true;
  if (drag.kind === 'car' && drag.moved) carLayout(drag.idx - drag.dx / (STEP * 1.4));
  if (drag.kind === 'deck' && drag.moved) { drag.dy = e.clientY - drag.y; drag.el.style.transition = 'none'; drag.el.style.transform = `translate(${drag.dx}px, ${drag.dy * 0.2}px) rotate(${drag.dx / 18}deg)`; }
});
document.addEventListener('pointerup', () => {
  if (!drag) return;
  const d = drag; drag = null;
  document.querySelector('[data-carousel]')?.classList.remove('dragging');
  if (d.kind === 'car' && d.moved) { const jump = Math.round(-d.dx / (STEP * 1.4)); carGo(d.idx + Math.max(-3, Math.min(3, jump))); swallowClick(); }
  if (d.kind === 'deck' && d.moved) {
    if (Math.abs(d.dx) > 110) { deckAdvance(d.dx < 0, d.dx); swallowClick(); }
    else { d.el.style.transition = ''; d.el.style.transform = ''; swallowClick(); }
  }
});
// Después de arrastrar, el clic no abre la tarjeta.
function swallowClick() { const stop = e => { e.stopPropagation(); e.preventDefault(); }; document.addEventListener('click', stop, { capture: true, once: true }); setTimeout(() => document.removeEventListener('click', stop, { capture: true }), 50); }
let wheelAt = 0;
document.addEventListener('wheel', e => {
  if (!e.target.closest('[data-carousel]')) return;
  const d = Math.abs(e.deltaX) > Math.abs(e.deltaY) ? e.deltaX : e.deltaY;
  if (Math.abs(d) < 4) return;
  e.preventDefault();
  if (Date.now() - wheelAt < 160) return;
  wheelAt = Date.now(); carGo(carIndex() + (d > 0 ? 1 : -1));
}, { passive: false });
document.addEventListener('keydown', e => {
  if (e.defaultPrevented || S.route !== 'gastos' || document.querySelector('.modal') || document.getElementById('lightbox') || e.target.closest?.('input, select, textarea')) return;
  if (e.key !== 'ArrowLeft' && e.key !== 'ArrowRight') return;
  const fwd = e.key === 'ArrowRight';
  if (document.querySelector('[data-carousel]')) { e.preventDefault(); carGo(carIndex() + (fwd ? 1 : -1)); }
  else if (document.querySelector('.deck')) { e.preventDefault(); deckAdvance(fwd); }
});

// ================= Mazo (pasa la carta de arriba) =================
let deckIds = [];
function deckOrder(list) {
  const ids = list.map(s => s.id);
  const kept = (S.ui.deckOrder || []).filter(id => ids.includes(id));
  for (const id of ids) if (!kept.includes(id)) kept.push(id);
  S.ui.deckOrder = kept; deckIds = ids;
  return kept.map(id => list.find(s => s.id === id));
}
function deckCard(s, i) {
  const du = C.due(s);
  return `<div class="dcard${i === 0 ? ' top' : ''}" ${i === 0 ? `data-act="sub" data-id="${s.id}" tabindex="0" role="button" aria-label="${esc(s.name)}"` : ''} style="${cardBg(s.colorHex)};transform:translateY(${i * 16}px) scale(${(1 - i * 0.05).toFixed(2)});z-index:${10 - i};opacity:${i > 2 ? 0 : 1}">
    <span style="display:flex;justify-content:space-between;width:100%"><span class="cicon" style="width:62px;height:62px;font-size:24px;border-radius:18px;background:radial-gradient(circle at 30% 25%, #ffffff55, ${color(s)} 55%, #0005)">${mono(s)}</span><span class="pill">${esc(C.KINDS[s.kind])}</span></span><span class="grow"></span>
    <b class="ell" style="font-size:24px;max-width:100%">${esc(s.name)}</b>${amountStack(s, true)}
    <span style="display:flex;justify-content:space-between;width:100%;font-size:13px;font-weight:600;opacity:.9"><span>${du ? `${du.overdue && !C.isPaid(s, du.date) ? 'Vencido' : fRel(du.date)} · ${fDate(du.date)}` : esc(C.STATUS[s.status])}</span><span>${esc(C.cycleText(s))}</span></span></div>`;
}
function vDeck(list) {
  const ordered = deckOrder(list), first = ordered[0];
  const pos = first ? list.findIndex(s => s.id === first.id) + 1 : 0;
  return `<div class="deck-wrap"><div class="deck">${ordered.slice(0, 4).map(deckCard).reverse().join('')}</div>
    <div class="deck-ctl"><button class="btn ghost" data-act="deck-step" data-v="-1" aria-label="Anterior" ${list.length < 2 ? 'disabled' : ''}>‹</button><span class="s b">${pos} de ${list.length}</span><button class="btn ghost" data-act="deck-step" data-v="1" aria-label="Siguiente" ${list.length < 2 ? 'disabled' : ''}>›</button></div>
    <p class="s" style="text-align:center">Arrastra la carta de arriba a un lado o usa las flechas del teclado.</p></div>`;
}
export function deckAdvance(forward, dx) {
  const o = S.ui.deckOrder || []; if (o.length < 2) return;
  const top = document.querySelector('.dcard.top');
  const finish = () => {
    if (forward) o.push(o.shift()); else o.unshift(o.pop());
    const wrap = document.querySelector('.deck-wrap');
    const list = deckIds.map(id => S.data.subscriptions.find(s => s.id === id)).filter(Boolean);
    if (wrap) wrap.outerHTML = vDeck(list); else render();
  };
  if (top && forward) { top.style.transition = 'transform .22s ease, opacity .22s'; top.style.transform = `translateX(${(dx ?? -1) < 0 ? -520 : 520}px) rotate(${(dx ?? -1) < 0 ? -18 : 18}deg)`; top.style.opacity = '0'; setTimeout(finish, 200); }
  else finish();
}

// ================= Elegir estilo =================
export function renderStyle(style, list) {
  switch (style) {
    case 'carousel': return vCarousel(list);
    case 'wallet': return vWallet(list);
    case 'list': return vList(list);
    case 'compact': return vCompact(list);
    case 'bars': return vBars(list);
    case 'mosaic': return vMosaic(list);
    case 'timeline': return vTimeline(list);
    case 'deck': return vDeck(list);
    default: return vGrid(list);
  }
}
/// Selector de estilo (icono + nombre) para la barra de Gastos.
export function stylePicker(current) {
  return `<div class="stylepick" role="group" aria-label="Estilo de tarjetas">${CARD_STYLES.map(([k, l]) => `<button class="${k === current ? 'on' : ''}" data-act="card-style" data-v="${k}" title="${l}" aria-label="${l}" aria-pressed="${k === current}">${styleIcon(k, 17)}</button>`).join('')}<span class="s b" style="padding:0 8px 0 4px">${styleLabel(current)}</span></div>`;
}

// ================= Menú del clic derecho =================
export function closeMenu() { document.getElementById('ctx')?.remove(); }
function subMenu(s, x, y) {
  closeMenu();
  const du = C.due(s), items = [];
  if (du && !C.isPaid(s, du.date)) items.push(['sub-quick-pay', '✓ Marcar como pagado']);
  if (s.payments.length) items.push(['sub-undo-pay', '↶ Deshacer último pago']);
  items.push('-');
  if (s.status === 'active') { items.push(['sub-status:paused', 'Pausar']); items.push(['sub-status:cancelled', 'Marcar como cancelada']); }
  else items.push(['sub-status:active', 'Reactivar']);
  items.push('-');
  const usage = Object.entries(C.USAGE).filter(([k]) => k !== 'unknown').map(([k, l]) => `<button role="menuitemradio" aria-checked="${s.usage === k}" data-act="sub-usage-set" data-id="${s.id}" data-v="${k}">${s.usage === k ? '● ' : ''}${l}</button>`).join('');
  const html = items.map(it => it === '-' ? '<hr>' : (() => { const [act, v] = it[0].split(':'); return `<button role="menuitem" data-act="${act}" data-id="${s.id}"${v ? ` data-v="${v}"` : ''}>${it[1]}</button>`; })()).join('')
    + `<p class="ctx-h">¿Cuánto la usas?</p>${usage}<hr><button role="menuitem" data-act="sub-dup" data-id="${s.id}">Duplicar</button><button role="menuitem" data-act="sub-edit" data-id="${s.id}">Editar</button><button role="menuitem" class="bad" data-act="sub-del" data-id="${s.id}">Eliminar</button>`;
  const m = document.createElement('div');
  m.id = 'ctx'; m.setAttribute('role', 'menu'); m.innerHTML = `<p class="ctx-h" style="color:var(--text)">${esc(s.name)}</p>${html}`;
  document.body.appendChild(m);
  const r = m.getBoundingClientRect();
  m.style.left = Math.min(x, innerWidth - r.width - 8) + 'px';
  m.style.top = Math.min(y, innerHeight - r.height - 8) + 'px';
  m.querySelector('button')?.focus();
}
document.addEventListener('contextmenu', e => {
  const el = e.target.closest('[data-act="sub"][data-id], .cc[data-id], .dcard[data-id]');
  if (!el || document.querySelector('.modal')) return;
  const s = S.data.subscriptions.find(x => x.id === el.dataset.id); if (!s) return;
  e.preventDefault(); subMenu(s, e.clientX, e.clientY);
});
document.addEventListener('click', e => { if (document.getElementById('ctx') && (!e.target.closest('#ctx') || e.target.closest('#ctx button'))) closeMenu(); }, true);
document.addEventListener('keydown', e => { if (e.key === 'Escape' && document.getElementById('ctx')) { closeMenu(); e.stopImmediatePropagation(); } }, true);
window.addEventListener('blur', closeMenu);
document.addEventListener('scroll', closeMenu, true);
