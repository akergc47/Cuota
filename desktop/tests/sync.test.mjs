// Pruebas de la sincronización automática: node desktop/tests/sync.test.mjs
// Simula al iPhone con la misma regla (en un empate gana la PC) para revisar que los dos terminen iguales.
import * as C from '../ui/js/core.js';
import * as Y from '../ui/js/sync.js';
let fails = 0;
const eq = (a, b, msg) => { const ok = JSON.stringify(a) === JSON.stringify(b); if (!ok) { fails++; console.log('FALLA', msg, JSON.stringify(a), '!=', JSON.stringify(b)); } else console.log('ok', msg); };
const T = s => new Date(Date.UTC(2026, 11, 29, 12, 0, s));

// ---- Un «iPhone» de prueba: mismos registros, su propia libreta, gana la PC en empates ----
function phone(subs, jobs = []) {
  return { data: { subscriptions: subs, studio: { jobs, prices: { ...C.DEFAULT_PRICES }, frames: [] } }, ledger: {}, tomb: {}, init: false };
}
function precs(p) {
  const m = new Map();
  for (const s of p.data.subscriptions) m.set('s:' + s.id.toUpperCase(), s);
  for (const j of p.data.studio.jobs) m.set('j:' + j.id.toUpperCase(), j);
  m.set('m:prices', p.data.studio.prices); m.set('m:frames', p.data.studio.frames);
  return m;
}
function prefresh(p, now) {
  const first = !p.init; const at = Y.stamp(now);
  const r = precs(p);
  for (const [k, o] of r) {
    const h = Y.hash(Y.stable(o)); const e = p.ledger[k];
    if (!e) p.ledger[k] = { h, at: first ? '2000-01-01T00:00:02.000Z' : at };
    else if (e.h !== h) { e.h = h; e.at = at; }
  }
  for (const k of Object.keys(p.ledger)) if (!r.has(k)) { delete p.ledger[k]; p.tomb[k] = at; }
  p.init = true;
}
function pitems(p) {
  const out = [];
  for (const [k, o] of precs(p)) out.push({ id: k, at: p.ledger[k].at, data: JSON.parse(JSON.stringify(o)) });
  for (const [k, at] of Object.entries(p.tomb)) out.push({ id: k, at, deleted: true });
  return out;
}
function papply(p, items, now) {
  prefresh(p, now);
  for (const it of items) {
    const la = p.ledger[it.id]?.at ?? p.tomb[it.id];
    if (la && Date.parse(it.at) < Date.parse(la)) continue; // empate: gana la PC
    const [kind, id] = [it.id.slice(0, 2), it.id.slice(2)];
    const list = kind === 's:' ? p.data.subscriptions : kind === 'j:' ? p.data.studio.jobs : null;
    if (it.deleted) { if (list) { const i = list.findIndex(x => x.id.toUpperCase() === id); if (i >= 0) list.splice(i, 1); } delete p.ledger[it.id]; p.tomb[it.id] = it.at; continue; }
    // iOS no guarda los campos que solo usa la PC
    const data = JSON.parse(JSON.stringify(it.data));
    if (kind === 's:') delete data.business;
    if (kind === 'j:') for (const f of ['stage', 'style', 'materials', 'clientId']) delete data[f];
    if (list) { const i = list.findIndex(x => x.id.toUpperCase() === id); if (i >= 0) list[i] = data; else list.push(data); }
    else if (it.id === 'm:prices') p.data.studio.prices = data; else p.data.studio.frames = data;
    p.ledger[it.id] = { h: Y.hash(Y.stable(precs(p).get(it.id))), at: it.at };
    delete p.tomb[it.id];
  }
}
function sync(pc, p, now, device = 'iPhone') {
  prefresh(p, now);
  const r = Y.handle(pc, { kind: 'sync', key: pc.pc.sync.devices[0].key, body: JSON.stringify({ format: Y.FORMAT, device, items: pitems(p) }) }, { now });
  if (r.status !== 200) throw new Error(r.body.message);
  papply(p, JSON.parse(JSON.stringify(r.body.items)), now);
  return r;
}
const names = list => list.map(s => `${s.name}:${s.amount}`).sort();

// Huella estable sin importar el orden de las llaves
eq(Y.stable({ b: 1, a: [2, { d: 1, c: 2 }] }), Y.stable({ a: [2, { c: 2, d: 1 }], b: 1 }), 'huella sin orden de llaves');
eq(Y.hash('a') !== Y.hash('b'), true, 'huellas distintas');

// ---- Vincular ----
const pc = C.normalize({ subscriptions: [{ id: 'aaa', name: 'Netflix', amount: 219, business: true }, { id: 'PPP', name: 'Solo PC', amount: 50 }] });
Y.refresh(pc, T(0));
const pair = Y.handle(pc, { kind: 'pair', body: JSON.stringify({ device: 'iPhone de Nestor' }) }, { pcName: 'ESCRITORIO', now: T(1) });
eq(pair.status, 200, 'vincular responde 200');
eq(pair.body.key.length, 48, 'clave larga');
eq(Y.handle(pc, { kind: 'rev', key: 'mala' }).status, 401, 'clave equivocada no entra');
eq(Y.handle(pc, { kind: 'rev', key: pair.body.key }).status, 200, 'clave buena entra');

// ---- Primera vez: lo del iPhone gana en lo que existe en los dos; se suman los que solo están en uno ----
const ph = phone([{ id: 'AAA', name: 'Netflix', amount: 249 }, { id: 'BBB', name: 'Luz', amount: 400 }]);
sync(pc, ph, T(2));
eq(names(pc.subscriptions), ['Luz:400', 'Netflix:249', 'Solo PC:50'], 'PC tras la primera vez');
eq(names(ph.data.subscriptions), names(pc.subscriptions), 'iPhone igual a la PC');
eq(pc.subscriptions.find(s => s.name === 'Netflix').business, true, 'conserva «gasto del estudio» de la PC');

// ---- Cambio en la PC pasa al iPhone ----
pc.subscriptions.find(s => s.name === 'Luz').amount = 450;
pc.subscriptions.push(C.normSub({ id: 'NEW1', name: 'Gym', amount: 500 }));
Y.refresh(pc, T(10));
const r0 = Y.handle(pc, { kind: 'rev', key: pair.body.key }).body.rev;
sync(pc, ph, T(11));
eq(names(ph.data.subscriptions), ['Gym:500', 'Luz:450', 'Netflix:249', 'Solo PC:50'], 'nuevo y editado en PC llegan al iPhone');

// ---- Cambio en el iPhone pasa a la PC ----
ph.data.subscriptions.find(s => s.name === 'Gym').amount = 550;
ph.data.subscriptions.push({ id: 'NEW2', name: 'Spotify', amount: 129 });
const res = sync(pc, ph, T(20));
eq(res.changes.subs, 2, 'la PC cuenta 2 cambios');
eq(names(pc.subscriptions), ['Gym:550', 'Luz:450', 'Netflix:249', 'Solo PC:50', 'Spotify:129'], 'editado y nuevo en iPhone llegan a la PC');

// ---- Sin cambios: nada se mueve y la revisión no cambia ----
const rA = Y.rev(pc);
const res2 = sync(pc, ph, T(25));
eq(res2.changes.subs, 0, 'sin cambios no aplica nada');
eq(Y.rev(pc), rA, 'revisión igual sin cambios');
eq(r0 !== rA, true, 'revisión cambia con cambios');

// ---- Borrar en un lado borra en el otro ----
pc.subscriptions = pc.subscriptions.filter(s => s.name !== 'Solo PC');
Y.refresh(pc, T(30));
sync(pc, ph, T(31));
eq(ph.data.subscriptions.some(s => s.name === 'Solo PC'), false, 'borrado en PC se borra en iPhone');
ph.data.subscriptions = ph.data.subscriptions.filter(s => s.name !== 'Spotify');
sync(pc, ph, T(40));
eq(pc.subscriptions.some(s => s.name === 'Spotify'), false, 'borrado en iPhone se borra en PC');

// ---- Lo mismo editado en los dos: gana el cambio más reciente ----
pc.subscriptions.find(s => s.name === 'Luz').amount = 480;
Y.refresh(pc, T(50));
prefresh(ph, T(49));
ph.data.subscriptions.find(s => s.name === 'Luz').amount = 470;
prefresh(ph, T(55));
sync(pc, ph, T(60));
eq([pc.subscriptions.find(s => s.name === 'Luz').amount, ph.data.subscriptions.find(s => s.name === 'Luz').amount], [470, 470], 'gana la edición más reciente (iPhone)');
ph.data.subscriptions.find(s => s.name === 'Luz').amount = 490;
prefresh(ph, T(61));
pc.subscriptions.find(s => s.name === 'Luz').amount = 495;
Y.refresh(pc, T(62));
sync(pc, ph, T(63));
eq([pc.subscriptions.find(s => s.name === 'Luz').amount, ph.data.subscriptions.find(s => s.name === 'Luz').amount], [495, 495], 'gana la edición más reciente (PC)');

// ---- Editar en un lado lo que se borró en el otro: gana lo más reciente ----
ph.data.subscriptions = ph.data.subscriptions.filter(s => s.name !== 'Gym');
prefresh(ph, T(70));
pc.subscriptions.find(s => s.name === 'Gym').amount = 600;
Y.refresh(pc, T(71));
sync(pc, ph, T(72));
eq(ph.data.subscriptions.find(s => s.name === 'Gym')?.amount, 600, 'edición posterior al borrado lo recupera');

// ---- Pedidos: etapa de la PC se conserva y entregado manda ----
pc.studio.jobs.push(C.normJob({ id: 'J1', client: 'Ana', total: 500, stage: 'progress', style: 'Línea fina', payments: [{ amount: 200, date: C.iso(T(0)) }] }));
Y.refresh(pc, T(80));
sync(pc, ph, T(81));
eq(ph.data.studio.jobs.length, 1, 'pedido de la PC llega al iPhone');
eq(ph.data.studio.jobs[0].style, undefined, 'el iPhone no guarda el estilo');
ph.data.studio.jobs[0].total = 650;
sync(pc, ph, T(90));
eq([pc.studio.jobs[0].total, pc.studio.jobs[0].style, pc.studio.jobs[0].stage], [650, 'Línea fina', 'progress'], 'pedido editado en iPhone conserva datos de la PC');
ph.data.studio.jobs[0].delivered = true;
sync(pc, ph, T(100));
eq(pc.studio.jobs[0].stage, 'delivered', 'entregado en iPhone queda entregado en la PC');

// ---- Precios del estudio ----
ph.data.studio.prices = { ...ph.data.studio.prices, faceBW: 400 };
sync(pc, ph, T(110));
eq(pc.studio.prices.faceBW, 400, 'precios del iPhone llegan a la PC');

// ---- Formato viejo y peticiones dañadas ----
eq(Y.handle(pc, { kind: 'sync', key: pair.body.key, body: JSON.stringify({ format: 'cuota-sync-1' }) }).status, 400, 'formato viejo se rechaza');
eq(Y.handle(pc, { kind: 'sync', key: pair.body.key, body: '{roto' }).status, 400, 'JSON dañado se rechaza');
// Registros con fecha inválida se ignoran
const before = names(pc.subscriptions);
Y.apply(pc, [{ id: 's:ZZZ', at: 'nada', data: { id: 'ZZZ', name: 'X' } }, { id: 'x:1', at: Y.stamp(T(200)), data: {} }], T(120));
eq(names(pc.subscriptions), before, 'ignora registros inválidos');

// ---- Al final los dos tienen exactamente lo mismo ----
sync(pc, ph, T(130));
const strip = s => { const x = { ...s }; delete x.business; return Y.stable(x); };
eq(pc.subscriptions.map(strip).sort(), ph.data.subscriptions.map(s => Y.stable(C.normSub({ ...s }))).map(x => x).sort().map(x => strip(JSON.parse(x))), 'PC e iPhone terminan iguales');

// Fotos de la PC: el iPhone devuelve el pedido sin ellas y la PC las conserva.
{
  const pc = C.normalize({ studio: { jobs: [{ id: 'F1', kind: 'tattoo', total: 900, pcPhotos: ['REF.jpg'] }] } });
  Y.refresh(pc, T(1));
  const sent = JSON.parse(JSON.stringify(Y.payload(pc).find(x => x.id === 'j:F1').data));
  delete sent.pcPhotos; sent.total = 950;
  Y.apply(pc, [{ id: 'j:F1', at: Y.stamp(T(30)), data: sent }], T(31));
  eq([pc.studio.jobs[0].total, pc.studio.jobs[0].pcPhotos], [950, ['REF.jpg']], 'sincronizar conserva las fotos de la PC');
}
if (fails) { console.log(`\n${fails} pruebas fallaron`); process.exit(1); }
console.log('\nTodas las pruebas de sincronización pasaron');
