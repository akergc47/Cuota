// Pruebas de Google Calendar: node desktop/tests/gcal.test.mjs
// Un «Google» de prueba en memoria y dos equipos con los mismos datos (como el iPhone y la PC
// después de sincronizar) para revisar que nunca se dupliquen ni se reescriban los eventos.
import * as C from '../ui/js/core.js';
import * as Y from '../ui/js/sync.js';
import * as G from '../ui/js/gcal.js';
let fails = 0;
const eq = (a, b, msg) => { const ok = JSON.stringify(a) === JSON.stringify(b); if (!ok) { fails++; console.log('FALLA', msg, JSON.stringify(a), '!=', JSON.stringify(b)); } else console.log('ok', msg); };
const yes = (v, msg) => eq(!!v, true, msg);

// ---- Formato (igual que en el iPhone, ver tests/main.swift) ----
const gid = '3F2A1B4C-5D6E-4F70-8A9B-0C1D2E3F4A5B';
eq(G.jobEventId(gid), 'cuotaj3f2a1b4c5d6e4f708a9b0c1d2e3f4a5b', 'id fijo del encargo');
eq(G.chargeEventId(gid, new Date(2027, 0, 5, 12)), 'cuotas3f2a1b4c5d6e4f708a9b0c1d2e3f4a5b20270105', 'id fijo del cobro');
yes(/^[a-v0-9]{5,1024}$/.test(G.chargeEventId(gid, new Date(2027, 0, 5))), 'id válido para Google');
eq([G.money(1250), G.money(1250.5), G.money(0), G.money(1_000_000)], ['$1,250', '$1,250.50', '$0', '$1,000,000'], 'formato de dinero');
const j = C.normJob({ id: gid, kind: 'drawing', client: 'Ana', channel: 'instagram', handle: '@ana.art', faces: 2, color: false, frameSize: '30 × 40 cm', total: 850, payments: [{ id: 'p1', date: C.iso(new Date(2027, 0, 5, 12)), amount: 300 }] });
eq(G.jobSummary(j), '🎨 Dibujo · Ana · $850 · Anticipo $300', 'título del dibujo');
const desc = G.jobDescription(j);
yes(['Contacto: Instagram · @ana.art', 'Rostros: 2', 'Blanco y negro', 'Cuadro 30 × 40 cm', 'Falta: $550', 'Pagos: 05/01/2027 $300'].every(x => desc.includes(x)), 'detalles del dibujo');
Object.assign(j, { kind: 'tattoo', size: 2, color: true, materials: 200 });
j.payments.push({ id: 'p2', date: C.iso(new Date(2027, 0, 6, 12)), amount: 550 });
eq(G.jobSummary(j), '🖋️ Tatuaje · Ana · $850 · Pagado', 'título del tatuaje pagado');
const tdesc = G.jobDescription(j);
yes(['Tamaño: Grande 20 cm', 'Ganancia: $650', 'Pagado: $850 (completo)'].every(x => tdesc.includes(x)), 'detalles del tatuaje');

// ---- Google de prueba ----
function fakeGoogle() {
  const g = { cals: [], events: new Map(), writes: 0, deletes: 0 };
  g.call = async (method, url, body) => {
    const u = new URL(url);
    const path = decodeURIComponent(u.pathname.replace('/calendar/v3', ''));
    const b = body ? JSON.parse(body) : null;
    const ok = x => ({ status: 200, body: JSON.stringify(x) });
    if (method === 'GET' && path === '/users/me/calendarList') return ok({ items: g.cals });
    if (method === 'POST' && path === '/calendars') { const c = { id: `cal${g.cals.length}@group`, ...b }; g.cals.push(c); return ok(c); }
    let m = path.match(/^\/calendars\/([^/]+)$/);
    if (method === 'GET' && m) return g.cals.some(c => c.id === m[1]) ? ok({ id: m[1] }) : { status: 404, body: '{}' };
    m = path.match(/^\/calendars\/([^/]+)\/events$/);
    if (m && method === 'GET') {
      const want = u.searchParams.get('privateExtendedProperty');
      const items = [...g.events.values()].filter(e => e.status !== 'cancelled' && (!want || e.extendedProperties?.private?.cuota === '1'));
      return ok({ items });
    }
    if (m && method === 'POST') {
      if (g.events.has(b.id)) return { status: 409, body: JSON.stringify({ error: { message: 'duplicate' } }) };
      g.events.set(b.id, b); g.writes++; return ok(b);
    }
    m = path.match(/^\/calendars\/([^/]+)\/events\/([^/]+)$/);
    if (m && method === 'PUT') { g.events.set(m[2], b); g.writes++; return ok(b); }
    if (m && method === 'DELETE') {
      const e = g.events.get(m[2]);
      if (!e || e.status === 'cancelled') return { status: 410, body: '{}' };
      e.status = 'cancelled'; g.deletes++; return { status: 204, body: '' };
    }
    return { status: 400, body: '{}' };
  };
  g.live = () => [...g.events.values()].filter(e => e.status !== 'cancelled');
  return g;
}

const now = new Date(2026, 11, 30, 12);
const T = s => new Date(+now + s * 1000);
function device() {
  const d = C.emptyData();
  d.subscriptions.push(C.normSub({ id: 'AAAAAAAA-0000-0000-0000-000000000001', name: 'Netflix', amount: 219, firstChargeDate: C.iso(new Date(2026, 11, 5, 12)), createdAt: C.iso(new Date(2026, 0, 1)) }));
  d.studio.jobs.push(C.normJob({ id: 'BBBBBBBB-0000-0000-0000-000000000002', kind: 'tattoo', client: 'Luis', channel: 'whatsapp', handle: '8771234567', size: 1, hours: 3, total: 1500, date: C.iso(new Date(2027, 0, 10, 16)) }));
  Y.refresh(d, T(0));
  return d;
}
/// Copia los datos y la libreta de sincronización (como quedan los dos después de sincronizar).
const copyFrom = (to, from) => { const g = to.pc.gcal; Object.assign(to, JSON.parse(JSON.stringify(from))); to.pc.gcal = g; };

const google = fakeGoogle();
const pc = device(), phone = device();
copyFrom(phone, pc);

let n = await G.sync(pc, google.call, { now });
const firstWrites = google.writes;
yes(n > 1 && google.live().length === firstWrites, 'la PC manda el encargo y los cobros');
eq(google.cals.length, 1, 'se crea un solo calendario Cuota');
yes(google.live().some(e => e.id === G.jobEventId('BBBBBBBB-0000-0000-0000-000000000002')), 'el encargo tiene su id fijo');

n = await G.sync(phone, google.call, { now });
eq([n, google.writes, google.cals.length], [0, firstWrites, 1], 'el otro equipo con los mismos datos no reescribe ni duplica');

// El «iPhone» registra un anticipo: solo ese evento se actualiza.
phone.studio.jobs[0].payments.push({ id: 'x', date: C.iso(T(60)), amount: 500 });
Y.refresh(phone, T(60));
n = await G.sync(phone, google.call, { now });
eq(n, 1, 'un anticipo actualiza solo su evento');
const ev = google.events.get(G.jobEventId('BBBBBBBB-0000-0000-0000-000000000002'));
yes(ev.summary.includes('Anticipo $500') && ev.description.includes('Falta: $1,000'), 'el evento muestra el anticipo y lo que falta');

// La PC todavía no recibe el anticipo: no debe pisarlo con lo viejo.
pc.studio.jobs[0].notes = 'cambio local sin sincronizar';
Y.refresh(pc, T(30));
n = await G.sync(pc, google.call, { now });
yes(google.events.get(G.jobEventId('BBBBBBBB-0000-0000-0000-000000000002')).summary.includes('Anticipo $500'), 'datos viejos no pisan los nuevos');

// Después de sincronizar, la PC tiene lo mismo: no reescribe.
copyFrom(pc, phone);
const w = google.writes;
n = await G.sync(pc, google.call, { now });
eq([n, google.writes], [0, w], 'tras sincronizar, la PC no lo vuelve a mandar');

// Cambia la fecha de cobro: los cobros futuros viejos se borran y se ponen los nuevos.
const before = google.live().filter(e => e.id.startsWith('cuotas')).length;
pc.subscriptions[0].firstChargeDate = C.iso(new Date(2026, 11, 20, 12));
Y.refresh(pc, T(120));
await G.sync(pc, google.call, { now });
const charges = google.live().filter(e => e.id.startsWith('cuotas'));
yes(charges.length === before && charges.every(e => new Date(e.start.dateTime).getDate() === 20), 'al mover la fecha no quedan cobros repetidos');

// Los cobros van de 10:00 a 12:00, no de todo el día.
const c0 = charges[0];
yes(!c0.start.date && new Date(c0.start.dateTime).getHours() === 10 && new Date(c0.end.dateTime) - new Date(c0.start.dateTime) === 2 * 3600_000, 'cobro de 10:00 a 12:00');

// Pagar un cobro lo marca como pagado.
const day = G.chargeDates(pc.subscriptions[0], now)[0];
pc.subscriptions[0].payments.push({ id: 'pp', date: C.iso(day), dueDate: C.iso(day), amount: 219, currency: 'MXN', note: '' });
Y.refresh(pc, T(180));
await G.sync(pc, google.call, { now });
yes(google.events.get(G.chargeEventId(pc.subscriptions[0].id, day)).summary.includes('Pagado'), 'cobro pagado se marca');

// Borrar el encargo lo quita del calendario.
pc.studio.jobs = [];
Y.refresh(pc, T(240));
await G.sync(pc, google.call, { now });
yes(!google.live().some(e => e.id.startsWith('cuotaj')), 'borrar el encargo lo quita del calendario');

// Un día después se agregan cobros nuevos sin repetir los que ya están.
const ids = new Set(google.live().map(e => e.id));
await G.sync(pc, google.call, { now: new Date(+now + 40 * C.DAY) });
eq(google.live().length, new Set(google.live().map(e => e.id)).size, 'nunca hay dos eventos con el mismo id');
yes([...ids].every(id => google.events.has(id)), 'los eventos anteriores siguen');

if (fails) { console.log(`\n${fails} pruebas fallaron`); process.exit(1); }
console.log('\nTodas las pruebas de Google Calendar pasaron');
