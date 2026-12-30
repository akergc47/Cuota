// Pruebas de la lógica: node desktop/tests/core.test.mjs
import * as C from '../ui/js/core.js';
let fails = 0;
const eq = (a, b, msg) => { const ok = JSON.stringify(a) === JSON.stringify(b); if (!ok) { fails++; console.log('FALLA', msg, a, '!=', b); } else console.log('ok', msg); };
const d = (y, m, dd) => new Date(y, m - 1, dd, 12);

// El 31 no se vuelve 28 para siempre
const s = C.normSub({ name: 'Renta', amount: 100, firstChargeDate: C.iso(d(2026, 1, 31)), cycleUnit: 'month', cycleCount: 1, createdAt: C.iso(d(2026, 1, 1)) });
const occ = C.occurrences(s, new Date(2026, 0, 1), new Date(2026, 5, 1)).map(C.dayKey);
eq(occ, ['2026-01-31', '2026-02-28', '2026-03-31', '2026-04-30', '2026-05-31'], 'mensual desde el 31');
eq(C.dayKey(C.nextCharge(s, d(2026, 3, 1))), '2026-03-31', 'siguiente cobro');
// Pago manual vencido
s.autoPay = false;
eq(C.due(s, d(2026, 4, 5)).overdue, true, 'manual vencido');
s.payments.push({ id: C.uuid(), date: C.iso(d(2026, 4, 5)), dueDate: C.iso(d(2026, 3, 31)), amount: 100, currency: 'MXN', note: '' });
eq(C.dayKey(C.due(s, d(2026, 4, 5)).date), '2026-04-30', 'tras pagar pasa al siguiente');
// Factor mensual
eq(Math.round(C.monthlyFactor({ cycleUnit: 'week', cycleCount: 1 }) * 100) / 100, 4.35, 'semanal 4.35 al mes');
// Cotizador como iOS: 3 rostros a color, 2 días → 500 + 200 + 30%
const j = C.normJob({ kind: 'drawing', faces: 3, color: true, date: C.iso(C.addDays(new Date(), 2)) });
eq(C.quote(j, C.DEFAULT_PRICES).total, 910, 'cotización con urgencia');
const t = C.normJob({ kind: 'tattoo', size: 1, hours: 2, color: true });
eq(C.quote(t, C.DEFAULT_PRICES).total, 1690, 'tatuaje mediano 2 h a color');
// Fechas sin milisegundos para iOS
eq(/\.\d{3}Z$/.test(C.iso(new Date())), false, 'iso sin milisegundos');
// Respaldo de iPhone: conserva campos desconocidos y crea clientes
const raw = { subscriptions: [], studio: { jobs: [{ id: 'A', client: 'Laura', channel: 'whatsapp', total: 450, payments: [{ amount: 225, date: C.iso(new Date()) }], extraIOS: 1 }] }, futuro: { x: 1 } };
const n = C.normalize(raw);
eq(n.pc.clients.length, 1, 'cliente creado desde encargo');
eq(n.studio.jobs[0].stage, 'progress', 'etapa derivada');
eq(n.studio.jobs[0].extraIOS, 1, 'conserva campos de iOS');
eq(n.futuro.x, 1, 'conserva llaves nuevas');
// Ahorro
const sv = { entries: [{ date: C.iso(new Date()), amount: 500, account: 'personal' }], goals: [], weeklyWork: 250 };
eq(C.balance(sv), 500, 'saldo');
eq(C.weeklyPace(sv) > 0, true, 'ritmo semanal');
// Conexión por QR
const cur = C.normalize({ subscriptions: [{ id: 'X', name: 'Vieja', business: true }], studio: { jobs: [{ id: 'J', client: 'Ana', total: 100, stage: 'ready', style: 'Línea fina', materials: 20 }] } });
const env = { format: 'cuota-sync-1', device: 'iPhone', data: { subscriptions: [{ id: 'X', name: 'Netflix', amount: 299 }, { id: 'Y', name: 'Luz', amount: 400 }], settings: { homeCurrency: 'MXN' }, studio: { jobs: [{ id: 'J', client: 'Ana', total: 120 }, { id: 'K', client: 'Beto', total: 300 }] } } };
const res = C.mergeSync(cur, env);
eq([res.subs, res.added, res.updated], [2, 1, 1], 'resumen de lo recibido');
eq(cur.subscriptions[0].business, true, 'conserva gasto del estudio');
eq([cur.studio.jobs[0].total, cur.studio.jobs[0].stage, cur.studio.jobs[0].style], [120, 'ready', 'Línea fina'], 'conserva etapa y estilo de la PC');
eq(cur.pc.clients.length, 2, 'crea cliente del pedido nuevo');

// Las fotos de la PC no se pierden cuando el iPhone manda el pedido (el iPhone no las conoce).
{
  const pc = C.normalize({ studio: { jobs: [{ id: 'J1', kind: 'drawing', total: 500, pcPhotos: ['A.jpg', 'B.jpg'], stage: 'progress' }] } });
  C.mergeSync(pc, { data: { subscriptions: [], studio: { jobs: [{ id: 'J1', kind: 'drawing', total: 650, photos: ['iphone.jpg'] }] } } });
  eq([pc.studio.jobs[0].total, pc.studio.jobs[0].pcPhotos, pc.studio.jobs[0].photos], [650, ['A.jpg', 'B.jpg'], ['iphone.jpg']], 'conserva fotos de la PC');
  eq(C.normalize({}).pc.portfolio, [], 'portafolio vacío por defecto');
  eq([C.isLight('#F5D90A'), C.isLight('#1C1C1E'), C.textOn('#FFFFFF')], [true, false, 'rgba(0,0,0,.85)'], 'texto legible sobre colores claros');
}
if (fails) { console.log(`${fails} pruebas fallaron`); process.exit(1); }
console.log('Todas las pruebas pasaron');
