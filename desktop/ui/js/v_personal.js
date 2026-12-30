// Pantallas personales: Gastos, Presupuestos, Calendario, Estadísticas, Ahorro y Configuración.
import * as C from './core.js';
import { S, pl, esc, money, money0, fDate, fTime, fRel, MESES, DIAS, cap, mesCorto, bar, stat, seg, chips, PLUS, head, empty, toast, commit, save, render, go, modal, closeModal, form, confirmBox, openUrl, saveFile, importBackup, exportBackup, linkPhone, unpairPhone, pairedPhones, refreshRates, checkUpdates, showNews, novedades, call, isApp, BG_LIST, restoreMenu, loadBackup, startSync, GCAL, gcalConnect, gcalDisconnect, gcalSync } from './app.js';
import { openJob, newJobForm, openConsumable, purchaseForm } from './v_studio.js';
import { color, mono, icon, dueText, renderStyle, stylePicker, CARD_STYLES, styleIcon, carGo, deckAdvance, closeMenu } from './tarjetas.js';
import { searchCatalog } from './catalogo.js';

const L = () => new C.Ledger(S.data);
const D = () => S.data;
const subById = id => D().subscriptions.find(s => s.id === id);
const STATE = { paid: ['Pagado', 'var(--ok)'], overdue: ['Vencido', 'var(--bad)'], pending: ['Pendiente', 'var(--muted)'], past: ['Anterior', 'var(--muted)'] };
const EYE = on => `<svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" aria-hidden="true"><path d="M2 12s3.6-7 10-7 10 7 10 7-3.6 7-10 7S2 12 2 12z"/><circle cx="12" cy="12" r="3"/>${on ? '<path d="M3 3l18 18"/>' : ''}</svg>`;

// ================= GASTOS =================
const FILTERS = [['all', 'Todas'], ['foreign', 'Otra moneda'], ['trials', 'Pruebas'], ['shared', 'Compartidas'], ['bills', 'Hogar'], ['oneTime', 'Únicos'], ['lowUse', 'Poco uso'], ['overdue', 'Vencidos']];
function filteredSubs() {
  const d = D(), f = S.ui.gFilter || 'all', home = d.settings.homeCurrency;
  let list = d.subscriptions.filter(s => d.settings.showCancelled !== false || s.status !== 'cancelled');
  const q = (S.ui.gSearch || '').trim().toLowerCase();
  if (q) list = list.filter(s => s.name.toLowerCase().includes(q) || (s.notes || '').toLowerCase().includes(q));
  list = list.filter(s => ({
    all: true, foreign: s.currency !== home, trials: C.trialRunning(s), shared: s.isShared, bills: s.kind === 'bill',
    oneTime: s.kind === 'oneTime', lowUse: s.usage === 'low' || s.usage === 'medium', overdue: !!C.due(s)?.overdue,
  })[f]);
  const sort = S.ui.gSort || d.settings.sortMode || 'date';
  const key = s => { const du = C.due(s); return du ? +du.date : Infinity; };
  const L0 = L();
  list.sort({
    date: (a, b) => { const act = (b.status === 'active') - (a.status === 'active'); if (act) return act; const ka = key(a), kb = key(b); return ka === kb ? a.name.localeCompare(b.name, 'es') : ka - kb; },
    alphabetical: (a, b) => a.name.localeCompare(b.name, 'es'),
    price: (a, b) => L0.monthly(b) - L0.monthly(a),
    category: (a, b) => a.category.localeCompare(b.category) || a.name.localeCompare(b.name, 'es'),
    manual: (a, b) => (a.sortIndex || 0) - (b.sortIndex || 0),
  }[sort] || (() => 0));
  return list;
}
function trackPanel() {
  const mode = S.ui.gTrack || 'month', now = new Date(), Lg = L();
  let start, end, buckets, label;
  if (mode === 'week') { start = C.weekStart(now); end = C.addDays(start, 7); label = `Semana del ${fDate(start)}`; buckets = [...Array(7)].map((_, i) => [C.addDays(start, i), C.addDays(start, i + 1), ['L', 'M', 'M', 'J', 'V', 'S', 'D'][i]]); }
  else if (mode === 'year') { start = C.yearStart(now); end = C.addYears(start, 1); label = String(now.getFullYear()); buckets = [...Array(12)].map((_, i) => [C.addMonths(start, i), C.addMonths(start, i + 1), cap(mesCorto(i))]); }
  else { start = C.monthStart(now); end = C.addMonths(start, 1); label = cap(MESES[now.getMonth()]) + ' ' + now.getFullYear(); buckets = []; for (let w = 0; C.addDays(start, w * 7) < end; w++) buckets.push([C.addDays(start, w * 7), new Date(Math.min(+C.addDays(start, w * 7 + 7), +end)), `Sem ${w + 1}`]); }
  const ch = Lg.charges(start, end);
  const total = ch.reduce((t, c) => t + c.home, 0), paid = ch.filter(c => c.state === 'paid').reduce((t, c) => t + c.home, 0);
  const sums = buckets.map(([a, b, l]) => { const x = ch.filter(c => c.date >= a && c.date < b); return { l, t: x.reduce((t, c) => t + c.home, 0), done: x.length && x.every(c => c.state === 'paid'), cur: now >= a && now < b }; });
  const mx = Math.max(1, ...sums.map(s => s.t));
  const bars = `<div style="display:flex;align-items:flex-end;gap:${mode === 'year' ? 4 : 8}px;height:96px;margin:14px 0 6px" role="img" aria-label="Pagos por periodo">${sums.map(s => `<div style="flex:1;display:flex;flex-direction:column;align-items:center;gap:4px;min-width:0"><div title="${money(s.t)}" style="width:100%;height:${Math.max(3, s.t / mx * 74)}px;border-radius:7px;background:${s.done ? 'var(--accent)' : s.cur ? '#6B5BB8' : '#3A3A44'}"></div><span class="s" style="font-size:11px">${s.l}</span></div>`).join('')}</div>`;
  const rows = ch.slice(0, 9).map(c => { const [t, col] = c.state === 'pending' && C.daysUntil(c.date) <= 3 ? [fRel(c.date), 'var(--warn)'] : STATE[c.state]; return `<button class="line" data-act="pay" data-id="${c.sub.id}" data-date="${C.dayKey(c.date)}" style="width:100%;background:none;border-left:0;border-right:0;border-top:0;color:inherit;cursor:pointer;text-align:left"><span class="dot" style="background:${col}"></span><span class="grow ell b">${esc(c.sub.name)}</span><span class="s">${fDate(c.date)}</span><span class="b" style="width:84px;text-align:right">${money(c.home)}</span><span style="width:70px;text-align:right;font-size:11px;font-weight:700;color:${col}">${t}</span></button>`; }).join('');
  return `<section class="p stack" style="flex:2 1 340px">
    <div style="display:flex;justify-content:space-between;align-items:center;gap:8px;flex-wrap:wrap"><h2 class="h">Seguimiento de pagos</h2>${seg('gTrack', [['week', 'Semanal'], ['month', 'Mensual'], ['year', 'Anual']], mode)}</div>
    <p class="s">${label} · pagado ${money(paid)} de ${money(total)}</p>${bar(total ? paid / total * 100 : 0)}${bars}
    <div>${rows || empty('Sin cobros en este periodo', 'Agrega gastos para verlos aquí.')}${ch.length > 9 ? `<p class="s" style="padding-top:8px">y ${ch.length - 9} cobros más</p>` : ''}</div>
    <p class="s">Toca un cobro para marcarlo como pagado.</p></section>`;
}
function vGastos() {
  const d = D(), Lg = L(), list = filteredSubs();
  const pend = Lg.thisMonth.filter(c => c.date >= C.sod(new Date()) && !C.isPaid(c.sub, c.date));
  const style = CARD_STYLES.some(x => x[0] === d.settings.cardStyle) ? d.settings.cardStyle : 'grid';
  const low = Lg.recurringActive.filter(s => s.usage === 'low' || s.usage === 'medium').length;
  const stats = `<div class="grid g4">${stat('Gasto al mes', money(Lg.monthlyTotal), 'Al año ' + money(Lg.yearlyTotal), true)}${stat('Falta este mes', money(Lg.remainingThisMonth), `${pend.length} ${pend.length === 1 ? 'cobro pendiente' : 'cobros pendientes'}`)}${stat('Te deben', money(Lg.owedToMe), 'En planes compartidos', false, 'var(--mint)')}${stat('Podrías ahorrar', money0(Lg.potentialSavingsPerYear) + ' al año', `${low} de poco uso o uso ocasional`, false, '#FFC069')}</div>`;
  const tools = `<div class="chips">${FILTERS.map(([v, l]) => `<button class="chip${(S.ui.gFilter || 'all') === v ? ' on' : ''}" data-act="ui" data-k="gFilter" data-v="${v}">${l}</button>`).join('')}</div>
    <div class="chips"><input type="search" data-search="gSearch" value="${esc(S.ui.gSearch || '')}" placeholder="Buscar gasto" aria-label="Buscar gasto" style="max-width:220px">
    <select aria-label="Orden" data-act-change="gSort" style="width:auto">${[['date', 'Fecha de cobro'], ['alphabetical', 'A–Z'], ['price', 'Precio'], ['category', 'Categoría']].map(([v, l]) => `<option value="${v}" ${(S.ui.gSort || d.settings.sortMode || 'date') === v ? 'selected' : ''}>Orden: ${l}</option>`).join('')}</select>${stylePicker(style)}</div>`;
  let body;
  if (!d.subscriptions.length) body = `<div class="p">${empty('Todavía no tienes gastos', 'Agrega tu primera suscripción o importa el respaldo de tu iPhone.')}<div class="chips" style="justify-content:center"><button class="btn ghost" data-act="import">Importar del iPhone</button><button class="btn" data-act="sub-catalog">${PLUS}Agregar gasto</button></div></div>`;
  else if (!list.length) body = `<div class="p">${empty('Nada con este filtro', 'Prueba con «Todas».')}</div>`;
  else body = renderStyle(style, list) + (style !== 'carousel' && style !== 'deck' ? '<p class="s">Clic derecho en un gasto para marcarlo como pagado, pausarlo, duplicarlo y más.</p>' : '');
  const hidden = !!d.settings.hideAmounts;
  return head('Personal', 'Gastos', `<button class="btn ghost" data-act="toggle" data-path="settings.hideAmounts" aria-pressed="${hidden}" aria-label="${hidden ? 'Mostrar montos' : 'Ocultar montos'}" title="${hidden ? 'Mostrar montos' : 'Modo privado: ocultar montos'}">${EYE(hidden)}</button><button class="btn ghost" data-act="import">Importar del iPhone</button><button class="btn" data-act="sub-catalog">${PLUS}Agregar gasto</button>`)
    + stats + `<div class="row"><div class="stack" style="flex:3 1 440px">${tools}${body}</div>${trackPanel()}</div>`;
}

function subForm(s, isNew) {
  const preset = C.PRESETS.find(p => p[2] === s.cycleUnit && p[3] === s.cycleCount)?.[0] || 'custom';
  const original = isNew ? null : structuredClone(s);
  const v = { ...s, preset, firstChargeDate: C.dayKey(C.parse(s.firstChargeDate)), endDate: s.endDate ? C.dayKey(C.parse(s.endDate)) : '', trialEndDate: s.trialEndDate ? C.dayKey(C.parse(s.trialEndDate)) : '', business: !!s.business,
    useCustomDays: Array.isArray(s.customReminderDays), customDays: (s.customReminderDays || D().settings.reminderDays || [7, 3, 1]).join(', '), recordChange: undefined, changeNote: '' };
  const cycleOf = x => { const p = C.PRESETS.find(p => p[0] === x.preset); return p ? { cycleUnit: p[2], cycleCount: p[3] } : { cycleUnit: x.cycleUnit, cycleCount: Math.max(1, parseInt(x.cycleCount) || 1) }; };
  // Como en el iPhone: si bajas el monto o cambias la frecuencia, el ahorro se puede registrar.
  const monthlyOld = () => original.kind === 'oneTime' ? 0 : C.typicalAmount(original) * C.monthlyFactor(original);
  const newAmount = x => x.isVariable && Number(x.amount) === original.amount ? C.typicalAmount(original) : (Number(x.amount) || 0);
  const diff = x => {
    if (!original || x.kind === 'oneTime' || original.kind === 'oneTime') return 0;
    const d = monthlyOld() - newAmount(x) * C.monthlyFactor({ ...cycleOf(x) });
    return Math.abs(d) < 0.01 ? 0 : d;
  };
  form({
    title: isNew ? 'Nuevo gasto' : 'Editar gasto', values: v, wide: true,
    fields: [
      { k: 'name', label: 'Nombre', placeholder: 'Netflix, luz, renta…' },
      { k: 'kind', label: 'Tipo', type: 'select', options: Object.entries(C.KINDS) },
      { k: 'amount', label: 'Monto', type: 'money', min: 0 },
      { k: 'currency', label: 'Moneda', type: 'select', options: CURRENCIES.map(c => [c, c]) },
      { k: 'preset', label: 'Ciclo', type: 'select', options: [...C.PRESETS.map(p => [p[0], p[1]]), ['custom', 'Personalizado']], show: x => x.kind !== 'oneTime' },
      { k: 'cycleCount', label: 'Cada cuántos', type: 'int', min: 1, show: x => x.kind !== 'oneTime' && x.preset === 'custom' },
      { k: 'cycleUnit', label: 'Unidad', type: 'select', options: [['day', 'Días'], ['week', 'Semanas'], ['month', 'Meses'], ['year', 'Años']], show: x => x.kind !== 'oneTime' && x.preset === 'custom' },
      { k: 'firstChargeDate', label: 'Fecha del cobro (primero o próximo)', type: 'date' },
      { k: 'category', label: 'Categoría', type: 'select', options: Object.entries(C.CATEGORIES).map(([k, [l]]) => [k, l]) },
      { k: 'paymentMethod', label: 'Forma de pago', type: 'select', options: Object.entries(C.METHODS) },
      { k: 'paymentLabel', label: 'Detalle del pago', placeholder: 'Ej. Visa 1234' },
      { k: 'usage', label: 'Uso', type: 'select', options: Object.entries(C.USAGE) },
      { k: 'colorHex', label: 'Color', type: 'color' },
      { k: 'iconEmoji', label: 'Emoji (opcional)', placeholder: 'Ej. 🎬' },
      { k: 'endDate', label: 'Termina el (opcional)', type: 'date', show: x => x.kind !== 'oneTime' },
      { k: 'trialEndDate', label: 'La prueba termina el', type: 'date', show: x => x.isTrial },
      { k: 'url', label: 'Página (opcional)', type: 'url', placeholder: 'https://' },
      { k: 'customDays', label: 'Avisarme estos días antes', placeholder: 'Ej. 7, 3, 1', show: x => x.useCustomDays && x.remindersEnabled },
      { k: 'notes', label: 'Notas', type: 'textarea', full: true },
      { k: 'autoPay', label: 'Se cobra solo (cargo automático)', type: 'check' },
      { k: 'isVariable', label: 'El monto cambia cada vez (recibo variable)', type: 'check' },
      { k: 'isTrial', label: 'Es periodo de prueba', type: 'check' },
      { k: 'isShared', label: 'Lo comparto con otras personas', type: 'check' },
      { k: 'business', label: 'Es gasto del estudio (cuenta en Costos y ganancias)', type: 'check' },
      { k: 'remindersEnabled', label: 'Avisarme antes del cobro', type: 'check' },
      { k: 'useCustomDays', label: 'Días de aviso propios para este gasto', type: 'check', show: x => x.remindersEnabled },
      { k: 'recordChange', label: 'Registrar este cambio en Ahorro', type: 'check', show: x => diff(x) !== 0 },
      { k: 'changeNote', label: 'Nota del cambio (opcional)', placeholder: 'Ej. cambié al plan básico', full: true, show: x => diff(x) !== 0 && x.recordChange },
    ],
    live: x => { if (diff(x) !== 0 && x.recordChange === undefined) x.recordChange = diff(x) > 0 || original.changes.length > 0; },
    extra: x => { const d = diff(x); if (!d) return ''; const cur = x.currency; return `<p class="b" style="margin:0;color:${d > 0 ? 'var(--ok)' : 'var(--warn)'}">${d > 0 ? `Ahorras ${money(d, cur)} al mes (${money(d * 12, cur)} al año)` : `Gastas ${money(-d, cur)} más al mes (${money(-d * 12, cur)} al año)`}</p>`; },
    onSave: x => {
      if (!x.name.trim()) { toast('Ponle un nombre'); return false; }
      const cyc = cycleOf(x), d = diff(x);
      const target = isNew ? s : subById(s.id);
      if (!target) { toast('Ese gasto ya no existe'); return; }
      if (!isNew && !target.isVariable && Number(x.amount) !== target.amount) target.priceHistory.push({ id: C.uuid(), date: C.iso(new Date()), oldAmount: target.amount, newAmount: Number(x.amount) });
      const days = String(x.customDays || '').split(/[^\d]+/).map(Number).filter(n => n >= 0 && n <= 90);
      Object.assign(target, {
        name: x.name.trim(), kind: x.kind, amount: Number(x.amount) || 0, currency: x.currency, category: x.category,
        cycleUnit: cyc.cycleUnit, cycleCount: cyc.cycleCount,
        firstChargeDate: C.iso(C.noon(C.fromKey(x.firstChargeDate || C.dayKey(new Date())))),
        endDate: x.endDate ? C.iso(C.noon(C.fromKey(x.endDate))) : null,
        trialEndDate: x.isTrial && x.trialEndDate ? C.iso(C.noon(C.fromKey(x.trialEndDate))) : null,
        paymentMethod: x.paymentMethod, paymentLabel: x.paymentLabel, usage: x.usage, colorHex: x.colorHex, iconEmoji: x.iconEmoji.trim(),
        url: x.url.trim(), notes: x.notes, autoPay: x.autoPay, isVariable: x.isVariable, isTrial: x.isTrial, isShared: x.isShared,
        business: x.business, remindersEnabled: x.remindersEnabled, customReminderDays: x.useCustomDays && days.length ? [...new Set(days)].sort((a, b) => b - a) : null,
      });
      if (target.endDate === null) delete target.endDate;
      if (target.trialEndDate === null) delete target.trialEndDate;
      if (target.customReminderDays === null) delete target.customReminderDays;
      if (d !== 0 && (x.recordChange ?? (d > 0 || original.changes.length > 0))) {
        target.amount = newAmount(x);
        const today = C.iso(C.noon(new Date()));
        if (target.isVariable) target.averageSince = today;
        target.changes.push({ id: C.uuid(), date: today, oldMonthly: monthlyOld(), newMonthly: target.amount * C.monthlyFactor(target),
          oldText: `${money(C.typicalAmount(original), original.currency)} ${C.cycleText(original).toLowerCase()}`, newText: `${money(target.amount, target.currency)} ${C.cycleText(target).toLowerCase()}`,
          note: (x.changeNote || '').trim(), currency: target.currency });
      }
      if (isNew) D().subscriptions.push(target);
      toast(isNew ? `${target.name} agregado` : 'Cambios guardados');
    },
    onDelete: isNew ? null : () => { D().subscriptions = D().subscriptions.filter(z => z.id !== s.id); closeModal(); toast('Gasto eliminado'); },
  });
}
/// Agregar desde el catálogo de servicios (el mismo del iPhone) o uno propio.
function catalogPicker(q = '') {
  const list = searchCatalog(q).slice(0, 60);
  const m = modal(`<h2>Agregar gasto</h2><input type="search" id="cat-q" value="${esc(q)}" placeholder="Buscar Netflix, Spotify, Telmex, CFE…" aria-label="Buscar servicio">
    <div class="catgrid">${list.map(([name, cat, col, , x]) => `<button class="catitem" data-act="cat-pick" data-v="${esc(name)}"><span class="mono" style="width:34px;height:34px;font-size:13px;background:${col};color:${C.textOn(col)}">${esc(name.split(/\s+/).map(w => w[0]).join('').slice(0, 2).toUpperCase())}</span><span class="grow ell" style="text-align:left"><b>${esc(name)}</b><small class="s" style="display:block">${esc(C.CATEGORIES[cat]?.[0] || '')}${x?.k === 'bill' ? ' · recibo' : ''}</small></span></button>`).join('') || '<p class="s">No está en el catálogo; créalo como gasto propio.</p>'}</div>
    <div class="foot"><button class="btn ghost" data-act="close">Cancelar</button><button class="btn" data-act="sub-new">${PLUS}${q ? `Crear «${esc(q)}»` : 'Gasto propio'}</button></div>`, { wide: true });
  const inp = m.querySelector('#cat-q');
  inp.focus(); inp.setSelectionRange(q.length, q.length);
  inp.addEventListener('input', () => catalogPicker(inp.value));
  m.querySelector('[data-act=sub-new]').dataset.name = q;
}
function fromCatalog(name) {
  const it = searchCatalog('').find(x => x[0] === name); if (!it) return;
  const [n, cat, col, url, x = {}] = it;
  const s = C.newSub();
  const p = C.PRESETS.find(p => p[0] === (x.c || 'monthly'));
  Object.assign(s, { name: n, category: cat, colorHex: col, url, kind: x.k || 'subscription', isVariable: !!x.v, cycleUnit: p[2], cycleCount: p[3], currency: D().settings.homeCurrency || 'MXN' });
  if (s.kind === 'bill') s.autoPay = false;
  subForm(s, true);
}
export const CURRENCIES = ['MXN', 'USD', 'EUR', 'CAD', 'GBP', 'COP', 'ARS', 'CLP', 'PEN', 'BRL', 'GTQ', 'JPY'];

function subDetail(id) {
  const s = subById(id); if (!s) return;
  const up = C.upcoming(s, 6), period = s.isShared ? C.currentPeriod(s) : null, pk = period ? C.dayKey(period) : '';
  const pays = [...s.payments].sort((a, b) => C.parse(b.dueDate) - C.parse(a.dueDate));
  const paidTotal = s.payments.reduce((t, p) => t + C.toHome(D(), Number(p.amount) || 0, p.currency || s.currency), 0);
  const du = C.due(s), left = du ? C.daysUntil(du.date) : null;
  const countdown = !du ? esc(dueText(s)) : C.isPaid(s, du.date) ? 'Pagado' : du.overdue ? `Vencido hace ${pl(-left, 'día', 'días')}` : left === 0 ? 'Hoy' : `Faltan ${pl(left, 'día', 'días')}`;
  const prices = [...(s.priceHistory || [])].sort((a, b) => C.parse(b.date) - C.parse(a.date));
  const changes = [...(s.changes || [])].sort((a, b) => C.parse(b.date) - C.parse(a.date));
  const memberRow = (mb, i) => { const paid = (mb.paidPeriods || []).includes(pk); return `<div class="line"><span class="grow"><b>${esc(mb.name || 'Persona')}</b>${mb.phone ? `<span class="s"> · ${esc(mb.phone)}</span>` : ''}</span><span>${money(mb.share, s.currency)}</span><button class="btn sm ${paid ? '' : 'ghost'}" data-act="member-paid" data-id="${s.id}" data-i="${i}" data-p="${pk}">${paid ? 'Ya pagó' : 'Marcar que pagó'}</button>${!paid ? `<button class="btn sm ghost" data-act="member-remind" data-id="${s.id}" data-i="${i}" title="Mensaje de lo que te debe">Recordar</button>` : ''}<button class="link" data-act="member-del" data-id="${s.id}" data-i="${i}" aria-label="Quitar a ${esc(mb.name)}">Quitar</button></div>`; };
  const m = modal(`<div style="display:flex;gap:14px;align-items:center">${icon(s, 52)}
    <div class="grow"><h2>${esc(s.name)}</h2><p class="s">${esc(C.KINDS[s.kind])} · ${esc(C.CATEGORIES[s.category]?.[0] || '')} · ${esc(C.STATUS[s.status])}</p></div><span class="b" style="font-size:22px">${money(C.typicalAmount(s), s.currency)}</span></div>
    <div class="grid g4">${stat('Próximo', countdown, du && !C.isPaid(s, du.date) ? fDate(du.date) : '', false, du?.overdue ? 'var(--bad)' : '')}${stat('Ciclo', esc(C.cycleText(s)))}${stat('Al mes', money(L().monthly(s)), 'Al año ' + money(L().monthly(s) * 12))}${stat('Llevas pagado', money(paidTotal), pl(s.payments.length, 'pago registrado', 'pagos registrados'))}</div>
    <div><p class="k" style="margin-bottom:6px">Próximos cobros</p>${up.length ? up.map(dt => `<div class="line"><span class="grow">${cap(DIAS[dt.getDay()])} ${fDate(dt)} ${dt.getFullYear() !== new Date().getFullYear() ? dt.getFullYear() : ''}</span><span class="b">${money(C.chargeAmount(s, dt), s.currency)}</span>${C.isPaid(s, dt) ? '<span class="tag" style="background:#30D15826;color:var(--ok)">Pagado</span>' : `<button class="link" data-act="pay" data-id="${s.id}" data-date="${C.dayKey(dt)}">Marcar</button>`}</div>`).join('') : '<p class="s">Sin cobros próximos.</p>'}</div>
    ${s.isShared ? `<div><p class="k" style="margin-bottom:6px">Compartido · periodo del ${fDate(period)}</p>${s.members.map(memberRow).join('') || '<p class="s">Agrega a las personas con las que lo compartes.</p>'}
      <div class="chips" style="margin-top:8px"><input type="text" id="mb-name" placeholder="Nombre" style="max-width:160px" aria-label="Nombre"><input type="number" id="mb-share" placeholder="Te paga por cobro" step="0.01" style="max-width:160px" aria-label="Te paga por cobro"><input type="tel" id="mb-phone" placeholder="WhatsApp (opcional)" style="max-width:170px" aria-label="Teléfono de WhatsApp"><button class="btn sm ghost" data-act="member-add" data-id="${s.id}">Agregar persona</button>${s.members.length ? `<button class="btn sm ghost" data-act="member-split" data-id="${s.id}" title="Cada quien paga lo mismo, tú incluido">Dividir en partes iguales</button>` : ''}</div></div>` : ''}
    <div><p class="k" style="margin-bottom:6px">Pagos registrados</p>${pays.length ? pays.slice(0, 12).map(p => `<div class="line"><span class="grow">Cobro del ${fDate(p.dueDate)} <span class="s">· pagado el ${fDate(p.date)}${p.note ? ' · ' + esc(p.note) : ''}</span></span><span class="b">${money(p.amount, p.currency)}</span><button class="link" data-act="pay-del" data-id="${s.id}" data-p="${p.id}">Quitar</button></div>`).join('') + (pays.length > 12 ? `<p class="s">y ${pays.length - 12} pagos más</p>` : '') : '<p class="s">Aún no registras pagos.</p>'}</div>
    ${prices.length ? `<div><p class="k" style="margin-bottom:6px">Cambios de precio</p>${prices.map(p => `<div class="line"><span class="grow">${fDate(p.date)} ${C.parse(p.date).getFullYear()}</span><span class="s">${money(p.oldAmount, s.currency)} →</span><b style="color:${p.newAmount > p.oldAmount ? 'var(--warn)' : 'var(--ok)'}">${money(p.newAmount, s.currency)}</b></div>`).join('')}</div>` : ''}
    ${changes.length ? `<div><p class="k" style="margin-bottom:6px">Ajustes para gastar menos</p>${changes.map(c => `<div class="line"><span class="grow">${esc(c.oldText)} → ${esc(c.newText)}${c.note ? ` <span class="s">· ${esc(c.note)}</span>` : ''}</span><span class="s">${fDate(c.date)}</span><b style="color:${c.oldMonthly >= c.newMonthly ? 'var(--ok)' : 'var(--warn)'}">${c.oldMonthly >= c.newMonthly ? '−' : '+'}${money(Math.abs(c.oldMonthly - c.newMonthly), c.currency)}/mes</b></div>`).join('')}</div>` : ''}
    ${s.notes ? `<p class="s" style="white-space:pre-wrap">${esc(s.notes)}</p>` : ''}
    <div class="foot" style="justify-content:space-between"><div class="chips">${s.url ? `<button class="btn ghost sm" data-act="open-url" data-url="${esc(s.url)}">Abrir página</button>` : ''}<button class="btn ghost sm" data-act="sub-copy" data-id="${s.id}">Copiar resumen</button><button class="btn ghost sm" data-act="sub-ics" data-id="${s.id}">Agregar al calendario</button></div>
      <div class="chips">${s.status === 'active' ? `<button class="btn ghost" data-act="sub-status" data-id="${s.id}" data-v="paused">Pausar</button><button class="btn ghost" data-act="sub-status" data-id="${s.id}" data-v="cancelled">Cancelar</button>` : `<button class="btn ghost" data-act="sub-status" data-id="${s.id}" data-v="active">Reactivar</button>`}
      <button class="btn ghost" data-act="sub-edit" data-id="${s.id}">Editar</button><button class="btn" data-act="pay" data-id="${s.id}">Marcar pago</button></div></div>`, { wide: true });
  return m;
}
function subSummary(s) {
  const du = C.due(s), lines = [`${s.name} · ${C.KINDS[s.kind]}`, `${money(C.typicalAmount(s), s.currency)} ${C.cycleText(s).toLowerCase()}`];
  if (du) lines.push(`${du.overdue && !C.isPaid(s, du.date) ? 'Vencido desde el' : 'Próximo cobro:'} ${DIAS[du.date.getDay()]} ${du.date.getDate()} de ${MESES[du.date.getMonth()]}`);
  if (s.kind !== 'oneTime') lines.push(`Al mes: ${money(L().monthly(s))} · al año: ${money(L().monthly(s) * 12)}`);
  if (s.isShared && s.members.length) lines.push(`Compartido con ${s.members.map(m => `${m.name} (${money(m.share, s.currency)})`).join(', ')}`);
  lines.push(`Se paga con ${s.paymentLabel || C.METHODS[s.paymentMethod]}`);
  return lines.join('\n');
}
/// Archivo .ics con los cobros de los próximos 12 meses (Outlook, Google Calendar, Calendario de Windows).
function icsFor(subs) {
  const now = new Date(), end = C.addMonths(now, 12), Lg = L();
  const esc2 = t => String(t).replace(/[\\;,]/g, m => '\\' + m).replace(/\n/g, '\\n');
  const d8 = d => C.dayKey(d).replace(/-/g, '');
  const stamp = C.iso(now).replace(/[-:]/g, '');
  const ev = [];
  for (const c of Lg.charges(C.sod(now), end)) {
    if (!subs.some(s => s.id === c.sub.id)) continue;
    ev.push(['BEGIN:VEVENT', `UID:${c.sub.id}-${d8(c.date)}@cuota-pc`, `DTSTAMP:${stamp}`, `DTSTART;VALUE=DATE:${d8(c.date)}`, `DTEND;VALUE=DATE:${d8(C.addDays(c.date, 1))}`,
      `SUMMARY:${esc2(`${c.sub.name} · ${money(c.amount, c.sub.currency)}`)}`, `DESCRIPTION:${esc2(`Cobro de ${c.sub.name} (${C.cycleText(c.sub).toLowerCase()}). Registrado en Cuota.`)}`,
      'BEGIN:VALARM', 'ACTION:DISPLAY', `DESCRIPTION:${esc2(c.sub.name + ' se cobra mañana')}`, 'TRIGGER:-P1D', 'END:VALARM', 'END:VEVENT'].join('\r\n'));
  }
  return ['BEGIN:VCALENDAR', 'VERSION:2.0', 'PRODID:-//Cuota//Cuota para PC//ES', 'CALSCALE:GREGORIAN', 'X-WR-CALNAME:Cuota', ...ev, 'END:VCALENDAR'].join('\r\n');
}
function payForm(id, dateKey) {
  const s = subById(id); if (!s) return;
  let date = dateKey ? C.fromKey(dateKey) : (C.due(s)?.date || new Date());
  if (!dateKey && C.isPaid(s, date)) date = C.upcoming(s, 24).find(x => !C.isPaid(s, x)) || date;
  const existing = s.payments.find(p => C.sameDay(C.parse(p.dueDate), date));
  form({
    title: `${existing ? 'Pago de' : 'Marcar pago de'} ${esc(s.name)}`,
    values: { amount: existing?.amount ?? C.chargeAmount(s, date), paidOn: C.dayKey(existing ? C.parse(existing.date) : new Date()), note: existing?.note || '' },
    extra: `<p class="s">Cobro del ${cap(DIAS[date.getDay()])} ${fDate(date)}${s.isVariable ? ' · recibo variable: anota el monto real' : ''}.</p>`,
    fields: [{ k: 'amount', label: `Monto (${s.currency})`, type: 'money' }, { k: 'paidOn', label: 'Pagado el', type: 'date' }, { k: 'note', label: 'Nota', full: true }],
    saveLabel: existing ? 'Guardar' : 'Marcar como pagado',
    onSave: x => {
      s.payments = s.payments.filter(p => !C.sameDay(C.parse(p.dueDate), date));
      s.payments.push({ id: existing?.id || C.uuid(), date: C.iso(C.noon(C.fromKey(x.paidOn))), dueDate: C.iso(C.noon(date)), amount: Number(x.amount) || 0, currency: s.currency, note: x.note });
      toast('Pago registrado');
    },
    onDelete: existing ? () => { s.payments = s.payments.filter(p => p.id !== existing.id); closeModal(); toast('Pago quitado'); } : null, deleteLabel: 'Quitar pago',
  });
}

// ================= PRESUPUESTOS =================
const BUDGET_SUGGEST = [
  ['personal', 'Streaming y música', ['streaming', 'music']], ['personal', 'Comida y delivery', ['food']], ['personal', 'Transporte', ['transport']],
  ['personal', 'Servicios del hogar', ['home', 'utilities', 'phone']], ['personal', 'Compras', ['shopping']],
  ['studio', 'Tintas y agujas', ['Tintas', 'Agujas']], ['studio', 'Papel, dibujo y cuadros', ['Papel', 'Dibujo', 'Cuadros']], ['studio', 'Higiene y desechables', ['Higiene']],
  ['studio', 'Publicidad', ['Publicidad']], ['studio', 'Software y apps', ['Software']],
];
function periodRange(p, now = new Date()) {
  if (p === 'week') { const s = C.weekStart(now); return [s, C.addDays(s, 7), 7 / 30.436875]; }
  if (p === 'year') { const s = C.yearStart(now); return [s, C.addYears(s, 1), 12]; }
  const s = C.monthStart(now); return [s, C.addMonths(s, 1), 1];
}
export function budgetSpent(b, start, end) {
  const d = D(); let t = 0;
  if (b.scope === 'personal') {
    for (const c of L().charges(start, end, true)) if (b.keys.includes(c.sub.category) && !c.sub.business && c.state !== 'past') t += c.home;
  } else {
    for (const p of d.pc.purchases) { const x = C.parse(p.date); if (x >= start && x < end && b.keys.includes(p.type)) t += Number(p.cost) || 0; }
    if (b.keys.includes('Software')) for (const c of L().charges(start, end, true)) if (c.sub.business && c.state !== 'past') t += c.home;
  }
  return t;
}
function vPresupuestos() {
  const d = D(), per = S.ui.bPeriod || 'month', [start, end, scale] = periodRange(per);
  const daysLeft = Math.max(0, C.daysUntil(end) - 1);
  const list = d.pc.budgets;
  const rows = scope => list.filter(b => b.scope === scope).map(b => {
    const lim = b.limit * scale, used = budgetSpent(b, start, end), pct = lim > 0 ? Math.round(used / lim * 100) : 0;
    const col = pct >= 100 ? 'var(--bad)' : pct >= 80 ? 'var(--warn)' : (scope === 'studio' ? 'var(--pink)' : 'var(--accent)');
    const note = pct >= 100 ? `Te pasaste por ${money(used - lim)}` : pct >= 80 ? `${pct}% usado y faltan ${daysLeft} ${daysLeft === 1 ? 'día' : 'días'}` : `${pct}% usado`;
    return `<button class="stack" data-act="budget" data-id="${b.id}" style="gap:6px;background:none;border:0;color:inherit;text-align:left;cursor:pointer;padding:0"><div style="display:flex;justify-content:space-between;font-size:13px;width:100%;gap:8px"><b class="ell">${esc(b.name)}</b><span style="white-space:nowrap"><b>${money(used)}</b><span class="s"> de ${money(lim)}</span></span></div><div style="width:100%">${bar(pct, col)}</div><p class="s" style="color:${pct >= 80 ? col : ''}">${note}</p></button>`;
  }).join('') || '<p class="s">Sin partidas todavía.</p>';
  const all = list.map(b => b.limit * scale).reduce((a, b) => a + b, 0), spent = list.reduce((t, b) => t + budgetSpent(b, start, end), 0);
  const pl = list.filter(b => b.scope === 'personal').reduce((t, b) => t + b.limit * scale, 0), stl = all - pl;
  const title = per === 'week' ? `Semana del ${fDate(start)}` : per === 'year' ? String(start.getFullYear()) : cap(MESES[start.getMonth()]) + ' ' + start.getFullYear();
  const body = !list.length ? `<div class="p">${empty('Aún no tienes presupuestos', 'Crea partidas para saber cuánto puedes gastar en cada cosa.')}<div class="chips" style="justify-content:center"><button class="btn ghost" data-act="budget-suggest">Crear partidas sugeridas</button><button class="btn" data-act="budget-new">${PLUS}Nueva partida</button></div></div>`
    : `<div class="grid g3">${stat(`Presupuesto · ${title}`, money(all), `Personal ${money(pl)} · Estudio ${money(stl)}`, true)}${stat('Gastado', money(spent), all ? Math.round(spent / all * 100) + '% del total' : '')}${stat('Disponible', money(Math.max(0, all - spent)), `faltan ${daysLeft} ${daysLeft === 1 ? 'día' : 'días'}`, false, 'var(--mint)')}</div>
      <div class="row"><section class="p stack" style="flex:1 1 360px;gap:16px"><h2 class="h">Personal</h2>${rows('personal')}<p class="s">Se llena con tus cobros de Gastos según su categoría.</p></section>
      <section class="p stack" style="flex:1 1 360px;gap:16px"><h2 class="h">Estudio</h2>${rows('studio')}<p class="s">Lo que compras en Consumibles se descuenta solo de estas partidas.</p></section></div>`;
  return head('Personal y Estudio', 'Presupuestos', seg('bPeriod', [['week', 'Semanal'], ['month', 'Mensual'], ['year', 'Anual']], per) + `<button class="btn" data-act="budget-new">${PLUS}Nueva partida</button>`) + body;
}
function budgetForm(b) {
  const isNew = !b; b = b || { id: C.uuid(), name: '', scope: 'personal', limit: 0, keys: [] };
  const v = { name: b.name, scope: b.scope, limit: b.limit };
  for (const k of Object.keys(C.CATEGORIES)) v['c_' + k] = b.keys.includes(k);
  for (const k of C.SUPPLY_TYPES) v['t_' + k] = b.keys.includes(k);
  form({
    title: isNew ? 'Nueva partida' : 'Editar partida', values: v, wide: true,
    fields: [
      { k: 'name', label: 'Nombre' }, { k: 'scope', label: 'De', type: 'select', options: [['personal', 'Personal'], ['studio', 'Estudio']] },
      { k: 'limit', label: 'Límite al mes', type: 'money', help: 'En semanal y anual se calcula solo.' },
      ...Object.entries(C.CATEGORIES).map(([k, [l]]) => ({ k: 'c_' + k, label: l, type: 'check', show: x => x.scope === 'personal' })),
      ...C.SUPPLY_TYPES.map(k => ({ k: 't_' + k, label: k === 'Software' ? 'Software (y gastos marcados como del estudio)' : k, type: 'check', show: x => x.scope === 'studio' })),
    ],
    onSave: x => {
      if (!x.name.trim()) { toast('Ponle un nombre'); return false; }
      b.name = x.name.trim(); b.scope = x.scope; b.limit = Number(x.limit) || 0;
      b.keys = x.scope === 'personal' ? Object.keys(C.CATEGORIES).filter(k => x['c_' + k]) : C.SUPPLY_TYPES.filter(k => x['t_' + k]);
      if (isNew) D().pc.budgets.push(b);
    },
    onDelete: isNew ? null : () => { D().pc.budgets = D().pc.budgets.filter(z => z.id !== b.id); closeModal(); },
  });
}

// ================= CALENDARIO =================
const EVC = { cobro: '#7C5CFF', cita: '#FF7AB6', entrega: '#64D2FF', restock: '#FF9F0A', clase: '#5EE0A0', meta: '#30D158' };
export function eventsBetween(start, end) {
  const d = D(), out = [];
  for (const c of L().charges(start, end)) out.push({ t: 'cobro', date: c.date, title: c.sub.name, sub: money(c.home) + (c.state === 'paid' ? ' · pagado' : c.state === 'overdue' ? ' · vencido' : ''), act: 'sub', id: c.sub.id });
  for (const j of d.studio.jobs) { const x = C.parse(j.date); if (x >= start && x < end && j.stage !== 'quote') out.push({ t: j.kind === 'tattoo' ? 'cita' : 'entrega', date: x, title: `${j.kind === 'tattoo' ? '' : 'Entrega · '}${j.client || 'Cliente'}${j.kind === 'tattoo' ? ' · ' + fTime(x) : ''}`, sub: C.jobTitle(j) + (C.remaining(j) > 0 ? ` · faltan ${money(C.remaining(j))}` : ''), act: 'job', id: j.id }); }
  for (const c of d.pc.consumables) { const x = C.parse(c.nextRestock); if (x && x >= start && x < end) out.push({ t: 'restock', date: x, title: c.name, sub: c.cost ? 'Restock · ' + money(c.cost) : 'Restock', act: 'supply', id: c.id }); }
  for (const s of d.pc.sales) { const x = C.parse(s.date); const p = d.pc.products.find(p => p.id === s.productId); if (x >= start && x < end && p?.kind === 'clase') out.push({ t: 'clase', date: x, title: `${p.name} · ${fTime(x)}`, sub: money((s.price || 0) * (s.qty || 1)), act: 'sale', id: s.id }); }
  for (const g of d.savings.goals) { const x = C.parse(g.deadline); if (x >= start && x < end) out.push({ t: 'meta', date: x, title: 'Meta: ' + g.name, sub: money(g.target), act: 'goal', id: g.id }); }
  return out.sort((a, b) => a.date - b.date);
}
function vCalendario() {
  const now = new Date();
  const mk = S.ui.calMonth || C.dayKey(C.monthStart(now)).slice(0, 7);
  const [y, m] = mk.split('-').map(Number);
  const first = new Date(y, m - 1, 1), gridStart = C.weekStart(first);
  const last = C.addMonths(first, 1);
  const weeks = Math.ceil((last - gridStart) / C.DAY / 7);
  const ev = eventsBetween(gridStart, C.addDays(gridStart, weeks * 7));
  const selKey = S.ui.calDay || C.dayKey(now);
  let cells = '';
  for (let i = 0; i < weeks * 7; i++) {
    const day = C.addDays(gridStart, i), k = C.dayKey(day), list = ev.filter(e => C.sameDay(e.date, day));
    const cls = ['day', day.getMonth() !== m - 1 ? 'out' : '', C.sameDay(day, now) ? 'today' : '', k === selKey ? 'sel' : ''].join(' ');
    cells += `<button class="${cls}" data-act="cal-day" data-v="${k}" aria-label="${day.getDate()} de ${MESES[day.getMonth()]}, ${list.length} eventos"><span style="font-size:12px;font-weight:700">${day.getDate()}</span>${list.slice(0, 3).map(e => `<span class="ev" style="background:${EVC[e.t]}33;color:${EVC[e.t]}">${esc(e.title)}</span>`).join('')}${list.length > 3 ? `<span class="s" style="font-size:10px">+${list.length - 3} más</span>` : ''}</button>`;
  }
  const sel = C.fromKey(selKey), dayEv = ev.filter(e => C.sameDay(e.date, sel));
  const legend = [['cobro', 'Cobros'], ['cita', 'Citas'], ['entrega', 'Entregas'], ['restock', 'Restock'], ['clase', 'Clases'], ['meta', 'Metas']].map(([k, l]) => `<span class="chip static"><span class="dot" style="background:${EVC[k]};width:8px;height:8px"></span>${l}</span>`).join('');
  const prev = C.dayKey(C.addMonths(first, -1)).slice(0, 7), next = C.dayKey(C.addMonths(first, 1)).slice(0, 7);
  return head('Todo junto', 'Calendario', `<button class="btn ghost" data-act="cal-today">Hoy</button>`) + `<div class="row">
    <section class="p stack" style="flex:3 1 560px">
      <div style="display:flex;justify-content:space-between;align-items:center;gap:8px;flex-wrap:wrap"><div class="chips"><button class="btn ghost sm" data-act="cal-month" data-v="${prev}" aria-label="Mes anterior">‹</button><h2 class="h" style="font-size:18px;min-width:150px;text-align:center">${cap(MESES[m - 1])} ${y}</h2><button class="btn ghost sm" data-act="cal-month" data-v="${next}" aria-label="Mes siguiente">›</button></div><div class="chips">${legend}</div></div>
      <div class="cal">${['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'].map(x => `<div class="wd">${x}</div>`).join('')}${cells}</div></section>
    <section class="p stack" style="flex:1 1 260px;align-self:flex-start"><h2 class="h">${cap(DIAS[sel.getDay()])} ${sel.getDate()} de ${MESES[sel.getMonth()]}</h2>
      ${dayEv.length ? dayEv.map(e => `<button data-act="${e.act === 'sub' ? 'sub' : e.act === 'job' ? 'job' : e.act === 'supply' ? 'supply' : e.act === 'goal' ? 'goal' : 'sale'}" data-id="${e.id}" style="display:flex;gap:10px;padding:10px;border-radius:12px;background:var(--panel2);border:0;color:inherit;text-align:left;cursor:pointer"><span style="width:4px;border-radius:4px;background:${EVC[e.t]}"></span><span class="grow"><span class="b" style="display:block;font-size:13px">${esc(e.title)}</span><span class="s">${esc(e.sub)}</span></span></button>`).join('') : '<p class="s">Nada este día.</p>'}
      <div class="chips"><button class="btn sm" data-act="job-new" data-date="${selKey}">${PLUS}Pedido o cita</button><button class="btn sm ghost" data-act="sub-new" data-date="${selKey}">${PLUS}Gasto</button></div>
      <p class="s">Windows te avisa un día antes de cada cita o entrega y una hora antes de las citas de tatuaje.</p></section></div>`;
}

// ================= ESTADÍSTICAS =================
export function monthsBack(n, now = new Date()) { const out = []; const s = C.monthStart(now); for (let i = n - 1; i >= 0; i--) out.push(C.addMonths(s, -i)); return out; }
function lineChart(points, labels, color = 'var(--accent)', h = 170) {
  const W = 520, mx = Math.max(1, ...points), n = points.length;
  const xy = points.map((v, i) => [24 + i * (W - 48) / Math.max(1, n - 1), h - 24 - v / mx * (h - 44)]);
  return `<svg viewBox="0 0 ${W} ${h}" style="width:100%;height:auto" role="img" aria-label="Gráfica de línea"><polyline points="${xy.map(p => p.map(Math.round).join(',')).join(' ')}" fill="none" stroke="${color}" stroke-width="3" stroke-linejoin="round" stroke-linecap="round"/>${xy.map(([x, y], i) => `<circle cx="${x.toFixed(0)}" cy="${y.toFixed(0)}" r="4" fill="${color}"><title>${labels[i]}: ${money(points[i])}</title></circle><text x="${x.toFixed(0)}" y="${h - 4}" fill="#A1A1AA" font-size="11" text-anchor="middle">${labels[i]}</text>`).join('')}</svg>`;
}
export function hbars(items, col) {
  if (!items.length) return '<p class="s">Sin datos todavía.</p>';
  const mx = Math.max(1, ...items.map(i => i[1]));
  return items.map(([n, v, label]) => `<div style="display:grid;grid-template-columns:minmax(0,1.3fr) minmax(0,1fr) auto;gap:10px;align-items:center;font-size:13px"><span class="ell">${esc(n)}</span>${bar(v / mx * 100, col)}<b style="text-align:right;min-width:28px">${label ?? v}</b></div>`).join('');
}
export function salesCounts(start, end) {
  const d = D(), m = {};
  for (const j of d.studio.jobs) { const x = C.parse(j.deliveredDate) || C.parse(j.date); if (j.delivered && x >= start && x < end) { const k = C.jobProduct(j); m[k] = (m[k] || 0) + 1; if (j.frameSize) m['Cuadro ' + j.frameSize] = (m['Cuadro ' + j.frameSize] || 0) + 1; } }
  for (const s of d.pc.sales) { const x = C.parse(s.date); if (x >= start && x < end && x <= new Date()) { const p = d.pc.products.find(p => p.id === s.productId); const k = p?.name || s.name || 'Venta'; m[k] = (m[k] || 0) + (Number(s.qty) || 1); } }
  return Object.entries(m).sort((a, b) => b[1] - a[1]);
}
export function styleCounts(start, end) {
  const m = {};
  for (const j of D().studio.jobs) { const x = C.parse(j.date); if (j.kind === 'tattoo' && j.stage !== 'quote' && x >= start && x < end) { const k = j.style || 'Sin estilo'; m[k] = (m[k] || 0) + 1; } }
  return Object.entries(m).sort((a, b) => b[1] - a[1]);
}
const STYLE_COLORS = ['#FF7AB6', '#B9A8FF', '#64D2FF', '#FFB224', '#5EE0A0', '#FF9F0A', '#0091FF', '#E5484D', '#AD7F58', '#8B8D98', '#6B6B76'];
export function donut(items) {
  const tot = items.reduce((t, i) => t + i[1], 0) || 1; let acc = 0;
  const segs = items.map(([n, v], i) => { const s = `<circle cx="60" cy="60" r="46" fill="none" stroke="${STYLE_COLORS[i % STYLE_COLORS.length]}" stroke-width="18" stroke-dasharray="${(v / tot * 289).toFixed(1)} 289" stroke-dashoffset="${(-acc / tot * 289).toFixed(1)}" transform="rotate(-90 60 60)"><title>${esc(n)}: ${v}</title></circle>`; acc += v; return s; }).join('');
  return `<svg width="120" height="120" viewBox="0 0 120 120" role="img" aria-label="Dona de tipos de tatuaje" style="flex:none"><circle cx="60" cy="60" r="46" fill="none" stroke="#2A2A32" stroke-width="18"/>${segs}<text x="60" y="66" text-anchor="middle" fill="#fff" font-size="20" font-weight="800">${items.reduce((t, i) => t + i[1], 0)}</text></svg>`;
}
function vEstadisticas() {
  const d = D(), Lg = L(), n = Number(S.ui.stRange || 6), now = new Date();
  const months = monthsBack(n), start = months[0], end = C.addMonths(C.monthStart(now), 1);
  const inc = months.map(m => C.studioIncome(d, m, C.addMonths(m, 1)));
  const ys = C.yearStart(now), yIncome = C.studioIncome(d, ys, C.addYears(ys, 1));
  const delivered = d.studio.jobs.filter(j => j.delivered && (C.parse(j.deliveredDate) || C.parse(j.date)) >= ys);
  const avg = delivered.length ? delivered.reduce((t, j) => t + j.total, 0) / delivered.length : 0;
  const firstNZ = inc.find(v => v > 0) || 0, lastV = inc[inc.length - 1];
  const change = firstNZ > 0 ? Math.round((lastV - firstNZ) / firstNZ * 100) : null;
  const best = inc.indexOf(Math.max(...inc));
  const sc = salesCounts(start, end), top = sc.slice(0, 5), bottom = sc.length > 5 ? sc.slice(-3).reverse() : [];
  const styles = styleCounts(start, end);
  const next12 = [...Array(12)].map((_, i) => { const a = C.addMonths(C.monthStart(now), i); return Lg.charges(a, C.addMonths(a, 1)).reduce((t, c) => t + c.home, 0); });
  return head('Personal y Estudio', 'Estadísticas', seg('stRange', [['3', '3 meses'], ['6', '6 meses'], ['12', 'Año']], String(n)))
    + `<div class="grid g4">${stat('Ingresos del año', money(yIncome), 'Estudio', true)}${stat('Pedidos entregados', delivered.length, `${delivered.filter(j => j.kind === 'tattoo').length} tatuajes · ${delivered.filter(j => j.kind === 'drawing').length} dibujos`)}${stat('Ticket promedio', money0(avg), 'por pedido', false, '#B9A8FF')}${stat('Gasto personal al mes', money(Lg.monthlyTotal), 'Gastos', false, 'var(--sky)')}</div>
    <div class="row"><section class="p stack" style="flex:3 1 460px;gap:8px"><h2 class="h">¿Voy mejorando?</h2><p class="s">Ingresos del estudio por mes</p>${lineChart(inc, months.map(m => cap(mesCorto(m.getMonth()))))}
      <div class="chips">${change !== null && inc.indexOf(firstNZ) < inc.length - 1 ? `<span class="chip static" style="color:${change >= 0 ? 'var(--mint)' : 'var(--bad)'}">${change >= 0 ? '+' : ''}${change}% desde ${mesCorto(months[inc.indexOf(firstNZ)].getMonth())}</span>` : ''}${Math.max(...inc) > 0 ? `<span class="chip static">Mejor mes: ${MESES[months[best].getMonth()]}</span>` : ''}<span class="chip static">${pl(sc.reduce((t, x) => t + x[1], 0), 'venta', 'ventas')} en el periodo</span></div></section>
      <section class="p stack" style="flex:2 1 300px;gap:10px"><h2 class="h">Lo que más vendes</h2>${hbars(top, 'var(--accent)')}${bottom.length ? `<h2 class="h" style="margin-top:8px">Lo que menos</h2>${hbars(bottom, '#6B6B76')}` : ''}</section></div>
    <div class="row"><section class="p stack" style="flex:2 1 300px;gap:10px"><h2 class="h">Tipos de tatuaje</h2>${styles.length ? `<p class="s">Más hecho: ${esc(styles[0][0].toLowerCase())}${styles.length > 1 ? ' · menos hecho: ' + esc(styles[styles.length - 1][0].toLowerCase()) : ''}</p><div style="display:flex;gap:16px;align-items:center">${donut(styles)}<div class="grow stack" style="gap:8px">${styles.map(([s, v], i) => `<div style="display:flex;align-items:center;gap:8px;font-size:13px"><span class="dot" style="background:${STYLE_COLORS[i % STYLE_COLORS.length]};border-radius:3px"></span><span class="grow">${esc(s)}</span><b>${v}</b></div>`).join('')}</div></div>` : '<p class="s">Elige el estilo en cada tatuaje para ver cuál haces más.</p>'}</section>
      <section class="p stack" style="flex:3 1 360px;gap:10px"><h2 class="h">Gastos personales por categoría</h2>${hbars(Lg.byCategory.map(([k, v]) => [C.CATEGORIES[k]?.[0] || k, v, money(v)]), 'var(--sky)')}
      <h2 class="h" style="margin-top:8px">Cobros de los próximos 12 meses</h2><div style="display:flex;align-items:flex-end;gap:5px;height:90px" role="img" aria-label="Cobros por mes">${next12.map((v, i) => `<div style="flex:1;display:flex;flex-direction:column;align-items:center;gap:4px" title="${money(v)}"><div style="width:100%;height:${Math.max(3, v / Math.max(1, ...next12) * 64)}px;border-radius:6px;background:var(--accent)"></div><span class="s" style="font-size:10px">${cap(mesCorto(C.addMonths(now, i).getMonth()))}</span></div>`).join('')}</div></section></div>`
    + spendStats(Lg);
}

/// Lo mismo que muestra Estadísticas en el iPhone: presupuesto, método de pago, los más caros y subidas de precio.
function spendStats(Lg) {
  const d = D(), budget = Number(d.settings.monthlyBudget) || 0, used = Lg.monthlyTotal;
  const byMethod = {}; for (const s of Lg.recurringActive) byMethod[s.paymentMethod] = (byMethod[s.paymentMethod] || 0) + Lg.monthly(s);
  const methods = Object.entries(byMethod).filter(x => x[1] > 0).sort((a, b) => b[1] - a[1]).map(([k, v]) => [C.METHODS[k] || k, v, money(v)]);
  const top = [...Lg.recurringActive].sort((a, b) => Lg.monthly(b) - Lg.monthly(a)).slice(0, 5);
  const yearAgo = C.addMonths(new Date(), -12);
  const ups = d.subscriptions.map(s => { const r = (s.priceHistory || []).filter(p => C.parse(p.date) >= yearAgo && p.newAmount > p.oldAmount).sort((a, b) => C.parse(b.date) - C.parse(a.date))[0]; return r ? [s, r] : null; }).filter(Boolean);
  const pct = budget > 0 ? used / budget * 100 : 0, col = pct >= 100 ? 'var(--bad)' : pct >= 85 ? 'var(--warn)' : 'var(--ok)';
  return `<div class="row"><section class="p stack" style="flex:1 1 300px;gap:10px"><div style="display:flex;justify-content:space-between;align-items:center"><h2 class="h">Presupuesto mensual de gastos</h2><button class="btn ghost sm" data-act="monthly-budget">${budget ? 'Cambiar' : 'Poner presupuesto'}</button></div>
      ${budget ? `<p class="s"><b style="color:var(--text);font-size:20px">${money(used)}</b> de ${money(budget)} al mes</p>${bar(pct, col)}<p class="s" style="color:${col}">${pct >= 100 ? `Te pasas por ${money(used - budget)} al mes` : `Te quedan ${money(budget - used)} al mes`}</p>` : '<p class="s">Pon un límite para tus gastos fijos y te digo si te pasas.</p>'}
      <h2 class="h" style="margin-top:6px">Por método de pago</h2>${hbars(methods, 'var(--accent)')}
      <p class="s">Ahorro por cambios y cancelaciones: <b style="color:var(--mint)">${money(Lg.changeSavingsMonthly)} al mes</b></p></section>
    <section class="p stack" style="flex:1 1 300px;gap:8px"><h2 class="h">Los 5 que más te cuestan</h2>${top.map(s => `<button class="line" data-act="sub" data-id="${s.id}" style="width:100%;background:none;border-left:0;border-right:0;border-top:0;color:inherit;cursor:pointer;text-align:left">${icon(s, 28)}<span class="grow ell b">${esc(s.name)}</span><span class="s">${Math.round(Lg.monthly(s) / Math.max(used, 0.01) * 100)}%</span><b>${money(Lg.monthly(s))}</b></button>`).join('') || '<p class="s">Sin gastos activos.</p>'}
      <h2 class="h" style="margin-top:8px">Subieron de precio</h2>${ups.length ? ups.map(([s, r]) => `<button class="line" data-act="sub" data-id="${s.id}" style="width:100%;background:none;border-left:0;border-right:0;border-top:0;color:inherit;cursor:pointer;text-align:left"><span class="grow ell b">${esc(s.name)}</span><span class="s">${fDate(r.date)}</span><span class="s">${money(r.oldAmount, s.currency)} →</span><b style="color:var(--warn)">${money(r.newAmount, s.currency)}</b></button>`).join('') : '<p class="s">Ninguno subió en los últimos 12 meses.</p>'}</section></div>`;
}

// ================= AHORRO =================
function vAhorro() {
  const sv = D().savings, now = new Date(), Lg = L();
  const bal = C.balance(sv), work = C.balance(sv, 'work'), pers = C.balance(sv, 'personal'), pace = C.weeklyPace(sv);
  const ms = C.milestones(now);
  const goals = sv.goals.map(g => {
    const pct = g.target > 0 ? Math.min(100, bal / g.target * 100) : 0, arr = C.arrival(sv, g.target), plan = C.savingsPlan(sv, g).slice(0, 3);
    const note = bal >= g.target ? '¡Meta cumplida!' : arr ? (arr <= C.parse(g.deadline) ? `Al ritmo actual llegas el ${fDate(arr)}` : `Al ritmo actual llegas el ${fDate(arr)}, después de la fecha`) : 'Aún no hay ritmo de ahorro para calcular';
    return `<button data-act="goal" data-id="${g.id}" class="stack" style="gap:8px;padding:14px;border-radius:16px;background:var(--panel2);border:0;color:inherit;text-align:left;cursor:pointer"><div style="display:flex;justify-content:space-between;gap:8px"><b>${esc(g.name)}</b><span class="s">${fDate(g.deadline)}</span></div><div style="font-size:13px"><b>${money(Math.min(bal, g.target))}</b><span class="s"> de ${money(g.target)}</span></div>${bar(pct, 'var(--ok)')}<p class="s">${note}</p>${plan.length ? `<div class="chips">${plan.map(p => `<span class="chip static">${p.title}: ${money(p.amount)}</span>`).join('')}</div>` : ''}</button>`;
  }).join('') || '<p class="s">Agrega una meta para ver cuánto apartar.</p>';
  // Historial de 12 semanas + proyección a junio y diciembre.
  const pts = [...Array(13)].map((_, i) => { const at = C.addDays(now, -(12 - i) * 7); return sv.entries.filter(e => C.parse(e.date) <= at).reduce((t, e) => t + e.amount, 0); });
  const pMid = C.projected(sv, ms.mid), pEnd = C.projected(sv, ms.end);
  const W = 480, H = 160, all = [...pts, pMid, pEnd], mx = Math.max(1, ...all), mn = Math.min(0, ...all);
  const X = i => 20 + i * (W - 40) / 16, Y = v => H - 16 - (v - mn) / (mx - mn || 1) * (H - 36);
  const hist = pts.map((v, i) => `${X(i).toFixed(0)},${Y(v).toFixed(0)}`).join(' ');
  const proj = `${X(12).toFixed(0)},${Y(pts[12]).toFixed(0)} ${X(14.5).toFixed(0)},${Y(pMid).toFixed(0)} ${X(16).toFixed(0)},${Y(pEnd).toFixed(0)}`;
  const moves = [...sv.entries].sort((a, b) => C.parse(b.date) - C.parse(a.date)).slice(0, 15).map(e => `<div class="line"><span class="chip static" style="padding:4px 8px">${e.account === 'work' ? 'Trabajo' : 'Personal'}</span><span class="grow ell">${esc(e.note || (e.amount >= 0 ? 'Ingreso' : 'Retiro'))}</span><span class="s">${fDate(e.date)}</span><b style="width:90px;text-align:right;color:${e.amount >= 0 ? 'var(--mint)' : '#FF8A8A'}">${e.amount >= 0 ? '+' : '−'}${money(Math.abs(e.amount))}</b><button class="link" data-act="saving-del" data-id="${e.id}">Quitar</button></div>`).join('') || '<p class="s">Sin movimientos.</p>';
  return head('Personal', 'Ahorro', `<button class="btn ghost" data-act="saving-weekly">Ahorro semanal fijo</button>`)
    + `<div class="grid g3">${stat('Ahorrado', money(bal), `Trabajo ${money(work)} · Personal ${money(pers)}`, true)}${stat('Ritmo semanal', money(pace), sv.weeklyWork > 0 ? `Trabajo fijo ${money(sv.weeklyWork)}` : 'Promedio de 12 semanas', false, 'var(--mint)')}${stat('Ahorro por reducir gastos', money(Lg.changeSavingsMonthly) + ' al mes', 'Cambios y cancelaciones en Gastos', false, 'var(--sky)')}</div>
    <div class="row"><section class="p stack" style="flex:1 1 340px"><div style="display:flex;justify-content:space-between;align-items:center"><h2 class="h">Metas</h2><button class="btn ghost sm" data-act="goal-new">${PLUS}Meta</button></div>${goals}</section>
      <section class="p stack" style="flex:1 1 360px;gap:8px"><h2 class="h">Proyección</h2><p class="s">Al ritmo de ${money(pace)} por semana</p>
      <svg viewBox="0 0 ${W} ${H}" style="width:100%;height:auto" role="img" aria-label="Ahorro de las últimas 12 semanas y proyección"><polyline points="${hist}" fill="none" stroke="var(--ok)" stroke-width="3" stroke-linejoin="round"/><polyline points="${proj}" fill="none" stroke="var(--ok)" stroke-width="3" stroke-dasharray="6 6" opacity=".7"/></svg>
      <div class="chips"><span class="chip static">${fDate(ms.mid)}: ${money(pMid)}</span><span class="chip static">${fDate(ms.end)}: ${money(pEnd)}</span></div></section></div>
    <section class="p stack"><div style="display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap;gap:8px"><h2 class="h">Movimientos</h2><div class="chips"><button class="btn ghost" data-act="saving-add" data-v="out">Retiro</button><button class="btn" data-act="saving-add" data-v="in">${PLUS}Ingreso</button></div></div>${moves}</section>`;
}
function savingForm(dir) {
  form({
    title: dir === 'in' ? 'Nuevo ingreso al ahorro' : 'Retiro del ahorro', values: { amount: '', account: 'personal', date: C.dayKey(new Date()), note: '' },
    fields: [{ k: 'amount', label: 'Monto', type: 'money', min: 0 }, { k: 'account', label: 'Cuenta', type: 'select', options: [['personal', 'Personal'], ['work', 'Trabajo']] }, { k: 'date', label: 'Fecha', type: 'date' }, { k: 'note', label: 'Nota' }],
    onSave: x => {
      const a = Math.abs(Number(x.amount) || 0); if (!a) { toast('Escribe el monto'); return false; }
      D().savings.entries.push({ id: C.uuid(), date: C.iso(C.noon(C.fromKey(x.date))), amount: dir === 'in' ? a : -a, account: x.account, note: x.note });
    },
  });
}
function goalForm(g) {
  const isNew = !g; g = g || { id: C.uuid(), name: '', target: 0, deadline: C.iso(C.milestones().mid) };
  form({
    title: isNew ? 'Nueva meta' : 'Editar meta', values: { name: g.name, target: g.target, deadline: C.dayKey(C.parse(g.deadline)) },
    fields: [{ k: 'name', label: 'Para qué', placeholder: 'Ej. máquina rotativa nueva' }, { k: 'target', label: 'Cuánto', type: 'money' }, { k: 'deadline', label: 'Para cuándo', type: 'date' }],
    onSave: x => { if (!x.name.trim()) { toast('Ponle un nombre'); return false; } Object.assign(g, { name: x.name.trim(), target: Number(x.target) || 0, deadline: C.iso(C.noon(C.fromKey(x.deadline))) }); if (isNew) D().savings.goals.push(g); },
    onDelete: isNew ? null : () => { D().savings.goals = D().savings.goals.filter(z => z.id !== g.id); closeModal(); },
  });
}

// ================= CONFIGURACIÓN =================
const sw = (path, on, label) => `<button class="switch" role="switch" aria-checked="${!!on}" aria-label="${label}" data-act="toggle" data-path="${path}"></button>`;
const crow = (t, s, ctrl) => `<div class="line" style="padding:12px 0"><div class="grow"><div class="b" style="font-size:13px">${t}</div><p class="s">${s}</p></div>${ctrl}</div>`;
function syncRows() {
  const phones = pairedPhones();
  const when = p => p.lastSync ? `Última sincronización: ${fDate(p.lastSync)}, ${fTime(p.lastSync)}` : 'Aún no se sincroniza: abre Cuota en el iPhone con el mismo Wi-Fi';
  const rows = phones.map(p => crow(`Sincroniza con ${esc(p.name || 'iPhone')}`, when(p), `<button class="btn sm ghost" data-act="unpair" data-id="${esc(p.id)}">Quitar</button>`)).join('');
  const help = phones.length
    ? 'Gastos, pagos, dibujos y tatuajes se pasan solos cuando cambian, si los dos están en el mismo Wi-Fi y Cuota está abierta en la PC.'
    : 'Vincula una vez y cada gasto o pedido que agregues o cambies en uno aparece solo en el otro (mismo Wi-Fi).';
  return crow(phones.length ? 'Sincronizar con iPhone' : 'Vincular tu iPhone', help, `<button class="btn sm" data-act="link-pc">${phones.length ? 'Vincular otro' : 'Mostrar código'}</button>`) + rows;
}
function gcalRows() {
  const st = GCAL.status;
  if (!st) return '';
  if (!st.configured) return crow('Google Calendar', 'Llega en la próxima actualización, con la clave de Google', '');
  if (!st.connected) return crow('Google Calendar', 'Crea el calendario “Cuota” en tu Google con tus cobros, dibujos y tatuajes, y lo mantiene al día', '<button class="btn sm" data-act="gcal-connect">Conectar</button>');
  const g = D().pc.gcal || {};
  const line = GCAL.working ? 'Enviando…' : GCAL.error ? esc(GCAL.error) : g.lastSync ? `Al día · ${fDate(g.lastSync)}, ${fTime(g.lastSync)}` : 'Conectado';
  return crow(`Google Calendar${st.email ? ' · ' + esc(st.email) : ''}`, line, `<div class="chips" style="flex-wrap:nowrap"><button class="btn sm ghost" data-act="gcal-sync" ${GCAL.working ? 'disabled' : ''}>Revisar todo</button><button class="btn sm ghost" data-act="gcal-off">Desconectar</button></div>`);
}
const newsHtml = items => `<ul class="news">${items.map(t => `<li>${esc(t)}</li>`).join('')}</ul>`;
function vConfig() {
  const d = D(), st = d.settings;
  const accents = ['#7C5CFF', '#0A84FF', '#30D158', '#FF9F0A', '#FF375F', '#BF5AF2', '#64D2FF', '#FFD60A', '#AC8E68'];
  const bgs = [['system', 'Oscuro'], ['midnight', 'Medianoche'], ['aurora', 'Aurora'], ['sunset', 'Atardecer'], ['ocean', 'Océano'], ['forest', 'Bosque'], ['graphite', 'Grafito'], ['candy', 'Caramelo'], ['mesh', 'Malla viva']];
  const cs = CARD_STYLES.some(x => x[0] === st.cardStyle) ? st.cardStyle : 'grid';
  const days = st.reminderDays || [7, 3, 1];
  return head('Ajustes', 'Configuración') + `<div class="row">
    <section class="p" style="flex:1 1 360px"><h2 class="h">Apariencia</h2><p class="k" style="margin:14px 0 8px">Color principal</p><div class="chips">${accents.map(c => `<button class="swatch${st.accentHex === c ? ' on' : ''}" style="background:${c}" data-act="set" data-path="settings.accentHex" data-v="${c}" aria-label="Color ${c}"></button>`).join('')}</div>
      <p class="k" style="margin:16px 0 8px">Estilo de tarjetas en Gastos</p><div class="styletiles">${CARD_STYLES.map(([k, l]) => `<button class="${cs === k ? 'on' : ''}" data-act="card-style" data-v="${k}" aria-pressed="${cs === k}">${styleIcon(k, 22)}<span>${l}</span></button>`).join('')}</div>
      <p class="k" style="margin:16px 0 8px">Acabado de las tarjetas</p>${seg('surface', [['solid', 'Sólido'], ['gradient', 'Degradado'], ['glass', 'Vidrio']], st.surface || 'gradient').replaceAll('data-act="ui" data-k="surface"', 'data-act="set" data-path="settings.surface"')}
      <p class="k" style="margin:16px 0 8px">Fondo</p><div class="chips">${bgs.map(([k, l]) => `<button class="chip${(st.background || 'system') === k ? ' on' : ''}" data-act="set" data-path="settings.background" data-v="${k}"><span class="dot" style="background:linear-gradient(180deg,${(BG_LIST[k] || ['#1A1A20', '#0E0E12']).slice(0, 2).join(',')})"></span>${l}</button>`).join('')}</div>
      ${crow('Ocultar montos', 'Modo privado en toda la app', sw('settings.hideAmounts', st.hideAmounts, 'Ocultar montos'))}${crow('Mostrar centavos', 'Montos con dos decimales', sw('settings.showCents', st.showCents !== false, 'Mostrar centavos'))}${crow('Mostrar canceladas', 'En la lista de Gastos', sw('settings.showCancelled', st.showCancelled !== false, 'Mostrar canceladas'))}</section>
    <section class="p" style="flex:1 1 360px"><h2 class="h">Datos y respaldo</h2>
      ${syncRows()}
      ${crow('Importar respaldo del iPhone', 'Archivo .json de Cuota: gastos, estudio y ahorro pasan tal cual', '<button class="btn sm ghost" data-act="import-file">Importar</button>')}
      ${crow('Exportar para el iPhone', 'El mismo formato; tu iPhone lo abre sin perder nada', '<button class="btn sm ghost" data-act="export">Exportar</button>')}
      ${crow('Exportar a Excel', 'Gastos, pagos, pedidos y consumibles en CSV', `<select aria-label="Qué exportar" data-act-change="csv" style="width:auto"><option value="">Elegir…</option><option value="subs">Gastos</option><option value="pays">Pagos</option><option value="jobs">Pedidos</option><option value="supplies">Consumibles</option></select>`)}
      ${crow('Respaldo automático', 'Una copia de cómo estaban tus datos antes del primer cambio de cada día (las últimas 10)', `<div class="chips" style="flex-wrap:nowrap"><button class="btn sm ghost" data-act="restore">Restaurar</button><button class="btn sm ghost" data-act="open-folder">Abrir carpeta</button></div>`)}
      ${gcalRows()}
      ${crow('Cobros en tu calendario', 'Archivo .ics con los cobros de los próximos 12 meses para Outlook o Google Calendar, con aviso un día antes', '<button class="btn sm ghost" data-act="ics-all">Exportar</button>')}
      ${crow('Fotos del estudio', 'Referencias de los pedidos y tu portafolio, guardadas en esta PC', '<button class="btn sm ghost" data-act="photos-folder">Abrir carpeta</button>')}</section></div>
    <div class="row"><section class="p" style="flex:1 1 360px"><h2 class="h">Avisos de Windows</h2>
      ${crow('Antes de cada cobro', `${days.join(', ')} días antes, a las ${st.reminderHour ?? 9}:00`, sw('settings.notificationsEnabled', st.notificationsEnabled !== false, 'Avisos de cobros'))}
      <div class="chips" style="padding:4px 0 8px">${[1, 2, 3, 5, 7, 14].map(n => `<button class="chip${days.includes(n) ? ' on' : ''}" data-act="rem-day" data-v="${n}">${n} ${n === 1 ? 'día' : 'días'}</button>`).join('')}<select aria-label="Hora del aviso" data-act-change="rem-hour" style="width:auto">${[7, 8, 9, 10, 12, 18, 20].map(h => `<option value="${h}" ${(st.reminderHour ?? 9) === h ? 'selected' : ''}>${h}:00</option>`).join('')}</select></div>
      ${crow('Citas y entregas', 'Un día antes, y una hora antes de cada tatuaje', sw('pc.notifyStudio', d.pc.notifyStudio !== false, 'Avisos de citas'))}${crow('Restock de consumibles', 'Cuando algo baja del mínimo o toca comprar', sw('pc.notifyRestock', d.pc.notifyRestock !== false, 'Avisos de restock'))}
      ${isApp ? crow('Iniciar con Windows', 'Abre Cuota al prender la PC para que lleguen los avisos', `<button class="switch" role="switch" aria-checked="${!!S.ui.autostart}" aria-label="Iniciar con Windows" data-act="autostart"></button>`) : ''}
      <button class="btn ghost sm" data-act="test-notify" style="margin-top:8px">Probar un aviso</button></section>
    <section class="p" style="flex:1 1 360px"><h2 class="h">General</h2>
      ${crow('Moneda principal', 'Todo se suma en esta moneda', `<select aria-label="Moneda principal" data-act-change="home-cur" style="width:auto">${CURRENCIES.map(c => `<option ${st.homeCurrency === c ? 'selected' : ''}>${c}</option>`).join('')}</select>`)}
      ${crow('Tipo de cambio', d.rates.updated ? `Actualizado el ${fDate(d.rates.updated)}` : 'Aún no se descarga', '<button class="btn sm ghost" data-act="rates">Actualizar</button>')}
      ${crow('Contar solo mi parte', 'En gastos compartidos, resta lo que te pagan', sw('settings.countOnlyMyShare', st.countOnlyMyShare, 'Contar solo mi parte'))}
      ${crow('Precios del Estudio', 'Rostro, extras, tamaños de tatuaje y recargos', '<button class="btn sm ghost" data-act="prices">Editar</button>')}
      ${crow('Cuadros en stock', 'Medidas y existencias para los dibujos', '<button class="btn sm ghost" data-act="frames">Editar</button>')}
      </section></div>
    <div class="row"><section class="p" style="flex:1 1 360px"><h2 class="h">Actualizaciones</h2>
      ${crow(`Cuota para PC ${esc(S.version)}`, 'Descarga solo lo que cambió, se instala encima y se vuelve a abrir sola', '<button class="btn sm" data-act="updates">Buscar ahora</button>')}
      ${crow('Buscar al abrir', 'Revisa GitHub al abrir la app y cada 6 horas', sw('pc.autoUpdates', d.pc.autoUpdates !== false, 'Buscar actualizaciones al abrir'))}</section>
    <section class="p" style="flex:1 1 360px"><h2 class="h">Novedades</h2><p class="s" style="margin:4px 0 10px">Lo que trajo la versión ${esc(S.version)}</p>${newsHtml(novedades.current(S.version).cambios)}
      ${novedades.NOVEDADES.length > 1 ? '<button class="btn ghost sm" data-act="news-all" style="margin-top:12px">Ver versiones anteriores</button>' : ''}</section></div>`;
}

// ================= ACCIONES =================
function setPath(path, v) { const ks = path.split('.'); let o = D(); for (const k of ks.slice(0, -1)) o = o[k]; o[ks[ks.length - 1]] = v; }
function getPath(path) { return path.split('.').reduce((o, k) => o?.[k], D()); }

export const personalViews = { gastos: vGastos, presupuestos: vPresupuestos, calendario: vCalendario, estadisticas: vEstadisticas, ahorro: vAhorro, configuracion: () => { if (isApp && S.ui.autostart === undefined) { S.ui.autostart = false; call('get_autostart').then(v => { S.ui.autostart = v; render(); }).catch(() => {}); } return vConfig(); } };
export const personalActions = {
  'sub-new': el => { closeModal(); const s = C.newSub(); s.currency = D().settings.homeCurrency || 'MXN'; if (el.dataset.name) s.name = el.dataset.name; if (el.dataset.date) { s.firstChargeDate = C.iso(C.noon(C.fromKey(el.dataset.date))); s.kind = 'oneTime'; } subForm(s, true); },
  'sub-catalog': () => catalogPicker(''),
  'cat-pick': el => { closeModal(); fromCatalog(el.dataset.v); },
  'card-style': el => { D().settings.cardStyle = el.dataset.v; commit(); },
  'car-step': el => carGo(Math.max(0, [...document.querySelectorAll('[data-carousel] .cc')].findIndex(x => x.dataset.id === S.ui.carId)) + Number(el.dataset.v)),
  'car-card': el => { if (el.dataset.id === S.ui.carId || (!S.ui.carId && el.dataset.ci === '0')) subDetail(el.dataset.id); else carGo(Number(el.dataset.ci)); },
  'deck-step': el => deckAdvance(el.dataset.v === '1'),
  'sub-quick-pay': el => {
    const s = subById(el.dataset.id), du = s && C.due(s); if (!du || C.isPaid(s, du.date)) return;
    if (s.isVariable) { payForm(s.id); return; }
    s.payments.push({ id: C.uuid(), date: C.iso(new Date()), dueDate: C.iso(C.noon(du.date)), amount: C.chargeAmount(s, du.date), currency: s.currency, note: '' });
    commit(); toast(`${s.name}: pago registrado`);
  },
  'sub-undo-pay': el => {
    const s = subById(el.dataset.id); if (!s?.payments.length) return;
    const last = [...s.payments].sort((a, b) => C.parse(b.date) - C.parse(a.date))[0];
    s.payments = s.payments.filter(p => p.id !== last.id); commit(); toast(`Se quitó el pago del ${fDate(last.dueDate)}`);
  },
  'sub-usage-set': el => { const s = subById(el.dataset.id); if (s) { s.usage = el.dataset.v; commit(); toast(`${s.name}: ${C.USAGE[s.usage].toLowerCase()}`); } },
  'sub-dup': el => {
    const s = subById(el.dataset.id); if (!s) return;
    const dup = structuredClone(s);
    Object.assign(dup, { id: C.uuid(), name: s.name + ' (copia)', payments: [], priceHistory: [], changes: [], pauses: [], createdAt: C.iso(new Date()) });
    delete dup.averageSince;
    D().subscriptions.push(dup); commit(); toast('Gasto duplicado');
  },
  'sub-del': el => { const s = subById(el.dataset.id); if (s) confirmBox(`¿Eliminar ${esc(s.name)}? Se borran también sus pagos registrados.`, () => { D().subscriptions = D().subscriptions.filter(z => z.id !== s.id); commit(); toast('Gasto eliminado'); }, 'Eliminar'); },
  'sub-copy': el => { const s = subById(el.dataset.id); if (s) navigator.clipboard?.writeText(subSummary(s)).then(() => toast('Resumen copiado'), () => toast('No se pudo copiar')); },
  'sub-ics': el => { const s = subById(el.dataset.id); if (s) saveFile(`cuota-${s.name.replace(/[^\p{L}\p{N}]+/gu, '-').toLowerCase()}.ics`, icsFor([s])); },
  'ics-all': () => saveFile('cuota-cobros.ics', icsFor(L().active)),
  'photos-folder': () => isApp ? call('photos_folder').catch(e => toast(String(e))) : toast('Disponible en la app de Windows'),
  restore: () => isApp ? restoreMenu() : toast('Disponible en la app de Windows'),
  'backup-load': el => { closeModal(); loadBackup(el.dataset.v); },
  'start-empty': () => confirmBox('Cuota empezará sin datos. El archivo dañado se queda en la carpeta Respaldos por si lo necesitas.', () => { S.loadFailed = false; S.data = C.emptyData(); commit(); startSync(); toast('Listo, empezaste de cero'); }, 'Empezar de cero'),
  'monthly-budget': () => form({ title: 'Presupuesto mensual de gastos', values: { b: D().settings.monthlyBudget || 0 }, fields: [{ k: 'b', label: `Límite al mes (${D().settings.homeCurrency})`, type: 'money', help: 'Pon 0 para quitarlo.' }], onSave: x => { D().settings.monthlyBudget = Math.max(0, Number(x.b) || 0); } }),
  'member-remind': el => {
    const s = subById(el.dataset.id), m = s?.members[Number(el.dataset.i)]; if (!m) return;
    const p = C.currentPeriod(s), msg = `Hola ${m.name}, te recuerdo tu parte de ${s.name}${p ? ` del ${p.getDate()} de ${MESES[p.getMonth()]}` : ''}: ${money(m.share, s.currency)}. ¡Gracias!`;
    const digits = (m.phone || '').replace(/\D/g, '');
    if (digits.length >= 8) openUrl(`https://wa.me/${digits.length === 10 ? '52' + digits : digits}?text=${encodeURIComponent(msg)}`);
    else navigator.clipboard?.writeText(msg).then(() => toast('Mensaje copiado; pégalo en el chat'), () => toast(msg));
  },
  'member-split': el => {
    const s = subById(el.dataset.id); if (!s?.members.length) return;
    const each = Math.round(C.typicalAmount(s) / (s.members.length + 1) * 100) / 100;
    for (const m of s.members) m.share = each;
    save(); subDetail(s.id); render(); toast(`Cada quien paga ${money(each, s.currency)}`);
  },
  sub: el => subDetail(el.dataset.id),
  'sub-edit': el => { closeModal(); subForm(subById(el.dataset.id), false); },
  'sub-status': el => {
    const s = subById(el.dataset.id), v = el.dataset.v, now = C.iso(new Date());
    if (v === 'active' && s.status === 'paused' && s.pausedDate) s.pauses.push({ start: s.pausedDate, end: now });
    if (v === 'active') { delete s.pausedDate; delete s.cancelledDate; }
    if (v === 'paused') s.pausedDate = now;
    if (v === 'cancelled') s.cancelledDate = now;
    s.status = v; closeModal(); commit(); toast({ active: 'Reactivado', paused: 'En pausa', cancelled: 'Cancelado' }[v]);
  },
  pay: el => { closeModal(); payForm(el.dataset.id, el.dataset.date); },
  'pay-del': el => { const s = subById(el.dataset.id); s.payments = s.payments.filter(p => p.id !== el.dataset.p); save(); subDetail(s.id); render(); },
  'member-add': el => {
    const s = subById(el.dataset.id), name = document.getElementById('mb-name').value.trim(), share = Number(document.getElementById('mb-share').value) || 0;
    if (!name) { toast('Escribe el nombre'); return; }
    const phone = (document.getElementById('mb-phone')?.value || '').trim();
    s.members.push({ id: C.uuid(), name, share, paidPeriods: [], phone }); save(); subDetail(s.id); render();
  },
  'member-del': el => { const s = subById(el.dataset.id); s.members.splice(Number(el.dataset.i), 1); save(); subDetail(s.id); render(); },
  'member-paid': el => {
    const s = subById(el.dataset.id), m = s.members[Number(el.dataset.i)], p = el.dataset.p;
    m.paidPeriods = m.paidPeriods || [];
    m.paidPeriods = m.paidPeriods.includes(p) ? m.paidPeriods.filter(x => x !== p) : [...m.paidPeriods, p];
    save(); subDetail(s.id); render();
  },
  'open-url': el => openUrl(el.dataset.url),
  import: () => modal(`<h2>Traer datos del iPhone</h2><div class="stack"><button class="btn" data-act="link-pc">Vincular con código QR (misma red Wi-Fi)</button><p class="s">El iPhone escanea el código una vez y desde ahí tus gastos, pagos y pedidos se sincronizan solos.</p><button class="btn ghost" data-act="import-file">Desde un archivo de respaldo (.json)</button><p class="s">Reemplaza gastos, estudio y ahorro con los del respaldo.</p></div><div class="foot"><button class="btn ghost" data-act="close">Cancelar</button></div>`),
  'import-file': () => { closeModal(); importBackup(); },
  'link-pc': () => { closeModal(); linkPhone(); },
  unpair: el => confirmBox('Ese iPhone dejará de sincronizarse con esta PC. Tus datos se quedan como están en los dos.', () => unpairPhone(el.dataset.id), 'Quitar'),
  export: () => exportBackup(),
  budget: el => budgetForm(D().pc.budgets.find(b => b.id === el.dataset.id)),
  'budget-new': () => budgetForm(null),
  'budget-suggest': () => {
    const Lg = L();
    for (const [scope, name, keys] of BUDGET_SUGGEST) {
      let lim = scope === 'personal' ? Lg.recurringActive.filter(s => keys.includes(s.category)).reduce((t, s) => t + Lg.monthly(s), 0) : 0;
      lim = Math.max(scope === 'personal' ? 500 : 300, Math.ceil(lim * 1.15 / 100) * 100);
      D().pc.budgets.push({ id: C.uuid(), name, scope, limit: lim, keys });
    }
    commit(); toast('Listo. Ajusta los límites tocando cada partida');
  },
  'cal-day': el => { S.ui.calDay = el.dataset.v; render(); },
  'cal-month': el => { S.ui.calMonth = el.dataset.v; render(); },
  'cal-today': () => { S.ui.calMonth = C.dayKey(new Date()).slice(0, 7); S.ui.calDay = C.dayKey(new Date()); render(); },
  goal: el => goalForm(D().savings.goals.find(g => g.id === el.dataset.id)),
  'goal-new': () => goalForm(null),
  'saving-add': el => savingForm(el.dataset.v),
  'saving-del': el => confirmBox('¿Quitar este movimiento del ahorro?', () => { D().savings.entries = D().savings.entries.filter(e => e.id !== el.dataset.id); commit(); }, 'Quitar'),
  'saving-weekly': () => form({ title: 'Ahorro semanal fijo del trabajo', values: { w: D().savings.weeklyWork || 0 }, fields: [{ k: 'w', label: 'Cuánto apartas cada semana', type: 'money', help: 'Pon 0 para usar tu promedio real.' }], onSave: x => { D().savings.weeklyWork = Number(x.w) || 0; } }),
  'gcal-connect': () => gcalConnect(),
  'gcal-sync': () => gcalSync(true),
  'gcal-off': () => confirmBox('Esta PC dejará de mandar cambios a Google Calendar. Los eventos que ya están en tu calendario “Cuota” se quedan.', () => gcalDisconnect(), 'Desconectar'),
  toggle: el => { setPath(el.dataset.path, !getPath(el.dataset.path)); commit(); },
  set: el => { setPath(el.dataset.path, el.dataset.v); commit(); },
  'rem-day': el => { const st = D().settings, n = Number(el.dataset.v); const days = st.reminderDays || []; st.reminderDays = days.includes(n) ? days.filter(x => x !== n) : [...days, n].sort((a, b) => b - a); commit(); },
  'open-folder': () => isApp ? call('open_data_folder').catch(e => toast(String(e))) : toast('Disponible en la app de Windows'),
  'test-notify': () => { import('./app.js').then(m => m.notify('Cuota', 'Así se verán tus avisos.')); },
  autostart: () => call('set_autostart', { enabled: !S.ui.autostart }).then(v => { S.ui.autostart = v; render(); toast(v ? 'Cuota abrirá al iniciar Windows' : 'Ya no abrirá al iniciar Windows'); }).catch(e => toast(String(e))),
  rates: () => refreshRates(true),
  updates: () => checkUpdates(true),
  'news-all': () => showNews([novedades.current(S.version), ...novedades.NOVEDADES.slice(1)], 'Novedades de Cuota para PC'),
};
export const personalChange = {
  gSort: el => { S.ui.gSort = el.value; D().settings.sortMode = el.value; commit(); },
  'sub-usage': el => { const s = subById(el.dataset.id); if (s) { s.usage = el.value; commit(); } },
  'home-cur': el => { D().settings.homeCurrency = el.value; commit(); refreshRates(true); },
  'rem-hour': el => { D().settings.reminderHour = Number(el.value); commit(); },
  csv: el => {
    const d = D(), k = el.value; el.value = ''; if (!k) return;
    const Lg = L(), day = C.dayKey(new Date());
    if (k === 'subs') saveFile(`gastos-${day}.csv`, C.csv([['Nombre', 'Tipo', 'Categoría', 'Estado', 'Monto', 'Moneda', 'Ciclo', 'Próximo cobro', `Al mes (${Lg.home})`, `Al año (${Lg.home})`, 'Forma de pago', 'Cobro automático', 'Compartida con', 'Uso', 'Notas'],
      ...d.subscriptions.map(s => [s.name, C.KINDS[s.kind], C.CATEGORIES[s.category]?.[0], C.STATUS[s.status], s.amount.toFixed(2), s.currency, C.cycleText(s), C.due(s) ? C.dayKey(C.due(s).date) : '', Lg.monthly(s).toFixed(2), (Lg.monthly(s) * 12).toFixed(2), C.METHODS[s.paymentMethod], s.autoPay ? 'Sí' : 'No', s.members.map(m => m.name).join(' / '), C.USAGE[s.usage], s.notes])]), true);
    if (k === 'pays') saveFile(`pagos-${day}.csv`, C.csv([['Fecha del cobro', 'Pagado el', 'Servicio', 'Monto', 'Moneda', 'Nota'], ...d.subscriptions.flatMap(s => s.payments.map(p => [C.dayKey(C.parse(p.dueDate)), C.dayKey(C.parse(p.date)), s.name, Number(p.amount).toFixed(2), p.currency, p.note]))]), true);
    if (k === 'jobs') saveFile(`pedidos-${day}.csv`, C.csv([['Pedido', 'Tipo', 'Cliente', 'Fecha', 'Etapa', 'Total', 'Recibido', 'Falta', 'Materiales', 'Estilo'], ...d.studio.jobs.map(j => [C.jobTitle(j), j.kind === 'tattoo' ? 'Tatuaje' : 'Dibujo', j.client, C.dayKey(C.parse(j.date)), C.STAGES.find(s => s[0] === j.stage)?.[1], j.total, C.received(j), C.remaining(j), j.materials || 0, j.style])]), true);
    if (k === 'supplies') saveFile(`consumibles-${day}.csv`, C.csv([['Producto', 'Tipo', 'Existencia', 'Mínimo', 'Costo', 'Proveedor', 'Próximo restock'], ...d.pc.consumables.map(c => [c.name, c.type, c.qty, c.min, c.cost, c.supplier, c.nextRestock ? C.dayKey(C.parse(c.nextRestock)) : ''])]), true);
  },
};
