// Prepara los archivos de actualización de una versión de Cuota para PC y los
// prueba en Windows antes de publicar.
//
//   node desktop/tools/preparar-actualizacion.mjs VERSION EXE DIST REPO
//
// - DIST/Cuota-PC-completa-VERSION.zst: la app completa comprimida.
// - DIST/Cuota-PC-parche-ANTERIOR-a-VERSION.zst: solo los cambios desde cada una
//   de las 3 versiones de PC anteriores.
// - DIST/cuota-pc-actualizacion.json: versión, novedades, huellas y tamaños.
// - release-body.md: el texto de la versión en GitHub.
//
// Pruebas (fallan la compilación si algo sale mal):
// 1. La app nueva se reemplaza a sí misma con el paquete completo, se reabre y borra lo anterior.
// 2. Si una versión anterior ya trae actualización automática, se actualiza
//    desde ella con su parche, igual que lo haría en la PC de alguien.
import { spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { NOVEDADES } from '../ui/js/novedades.js';

const [version, exeArg, distArg, repo] = process.argv.slice(2);
if (!version || !exeArg || !distArg || !repo) { console.error('Uso: VERSION EXE DIST REPO'); process.exit(1); }
const exe = path.resolve(exeArg), dist = path.resolve(distArg);
const work = fs.mkdtempSync(path.join(os.tmpdir(), 'cuota-upd-'));
const sha = b => createHash('sha256').update(b).digest('hex');
const num = v => v.replace(/^pc-v/, '').split('.').map(n => parseInt(n) || 0);
const cmp = (a, b) => { const x = num(a), y = num(b); for (let i = 0; i < 3; i++) if ((x[i] || 0) !== (y[i] || 0)) return (x[i] || 0) - (y[i] || 0); return 0; };
function run(cmd, args, opts = {}) {
  const r = spawnSync(cmd, args, { encoding: 'utf8', timeout: 120_000, ...opts });
  if (r.status !== 0) throw new Error(`${path.basename(cmd)} ${args[0]} salió con ${r.status ?? r.signal}: ${r.stderr || r.error || ''}`);
  return r.stdout;
}
const gh = (...a) => run('gh', a);

const newExe = fs.readFileSync(exe);
const notes = NOVEDADES[0].version === '__VERSION__' || NOVEDADES[0].version === version ? NOVEDADES[0].cambios : [];

// App completa comprimida.
const fullName = `Cuota-PC-completa-${version}.zst`;
run(exe, ['--cuota-comprimir', exe, path.join(dist, fullName)]);
const full = fs.readFileSync(path.join(dist, fullName));

// Versiones anteriores publicadas.
const releases = JSON.parse(gh('api', `repos/${repo}/releases?per_page=50`))
  .filter(r => /^pc-v\d/.test(r.tag_name) && !r.draft && cmp(r.tag_name, version) < 0)
  .sort((a, b) => cmp(b.tag_name, a.tag_name))
  .slice(0, 3);

const patches = [], previous = [];
for (const r of releases) {
  const from = r.tag_name.replace(/^pc-v/, '');
  const asset = r.assets.find(a => /^Cuota-PC-portable-.*\.exe$/.test(a.name));
  if (!asset) continue;
  const dir = path.join(work, 'anterior', from);
  fs.mkdirSync(dir, { recursive: true });
  const oldPath = path.join(dir, asset.name);
  const dl = spawnSync('gh', ['api', '-H', 'Accept: application/octet-stream', `repos/${repo}/releases/assets/${asset.id}`], { maxBuffer: 512 * 1024 * 1024, timeout: 300_000 });
  if (dl.status !== 0 || dl.stdout.length !== asset.size) throw new Error(`No se pudo bajar ${asset.name}: ${dl.stderr}`);
  fs.writeFileSync(oldPath, dl.stdout);
  const old = fs.readFileSync(oldPath);
  const name = `Cuota-PC-parche-${from}-a-${version}.zst`;
  run(exe, ['--cuota-parche', oldPath, exe, path.join(dist, name)]);
  const p = fs.readFileSync(path.join(dist, name));
  patches.push({ from, from_sha256: sha(old), name, size: p.length, sha256: sha(p) });
  previous.push({ from, oldPath, auto: r.assets.some(a => a.name === 'cuota-pc-actualizacion.json') });
  console.log(`Parche desde ${from}: ${(p.length / 1048576).toFixed(2)} MB`);
}

const manifest = {
  version, notes, exe_sha256: sha(newExe), exe_size: newExe.length,
  full: { name: fullName, size: full.length, sha256: sha(full) }, patches,
};
fs.writeFileSync(path.join(dist, 'cuota-pc-actualizacion.json'), JSON.stringify(manifest, null, 2));
console.log(`App completa: ${(newExe.length / 1048576).toFixed(2)} MB, comprimida ${(full.length / 1048576).toFixed(2)} MB`);

// ---------- Pruebas en Windows ----------
async function tryUpdate(label, startExe, fileName, expectVia) {
  const dir = path.join(work, 'prueba-' + label);
  fs.mkdirSync(dir, { recursive: true });
  const app = path.join(dir, fileName);
  fs.copyFileSync(startExe, app);
  const log = path.join(work, `prueba-${label}.log`);
  run(app, ['--cuota-prueba', path.join(dist, 'cuota-pc-actualizacion.json'), dist, log]);
  // La app reabierta escribe en el registro cuando termina de limpiar.
  for (let i = 0; i < 120; i++) {
    const text = fs.existsSync(log) ? fs.readFileSync(log, 'utf8') : '';
    if (/reabierta version/.test(text) || /error:/.test(text)) break;
    await new Promise(r => setTimeout(r, 500));
  }
  const text = fs.existsSync(log) ? fs.readFileSync(log, 'utf8') : '(sin registro)';
  console.log(`--- Prueba ${label} ---\n${text.trim()}`);
  if (!text.includes(`reabierta version ${version}`)) throw new Error(`La prueba ${label} no reabrió la versión ${version}`);
  if (!text.includes(expectVia)) throw new Error(`La prueba ${label} no usó ${expectVia}`);
  if (sha(fs.readFileSync(app)) !== manifest.exe_sha256) throw new Error(`La prueba ${label} dejó un .exe distinto`);
  const left = fs.readdirSync(dir).filter(n => n !== fileName);
  if (left.length) throw new Error(`La prueba ${label} dejó archivos: ${left.join(', ')}`);
}

if (process.platform === 'win32' || process.env.CUOTA_PROBAR) {
  await tryUpdate('completa', exe, `Cuota-PC-portable-${version}.exe`, ': completa ');
  const prev = previous.find(p => p.auto);
  if (prev) await tryUpdate('parche', prev.oldPath, `Cuota-PC-portable-${prev.from}.exe`, ': parche ');
  else console.log('Ninguna versión anterior trae actualización automática; se omite la prueba con parche.');
  // Conexión real con GitHub desde Windows (no detiene la compilación: GitHub limita
  // las consultas sin cuenta y los servidores de compilación las comparten).
  const glog = path.join(work, 'buscar.log');
  spawnSync(exe, ['--cuota-buscar', glog], { timeout: 120_000 });
  console.log('--- Prueba de descarga desde GitHub ---\n' + (fs.existsSync(glog) ? fs.readFileSync(glog, 'utf8').trim() : '(sin registro)'));
}

const mb = n => `${(n / 1048576).toFixed(1)} MB`;
fs.writeFileSync('release-body.md', [
  'Cuota para Windows 10 y 11.',
  '',
  notes.length ? '**Novedades**\n' + notes.map(n => `- ${n}`).join('\n') + '\n' : '',
  '**Descargas**',
  `- **Instalador:** Cuota-PC-instalador-${version}.exe (se instala solo para tu usuario, sin permisos de administrador).`,
  `- **Portable:** Cuota-PC-portable-${version}.exe (no se instala; guarda tus datos en la carpeta CuotaDatos junto al archivo).`,
  `- Los archivos .zst y cuota-pc-actualizacion.json los usa la app para actualizarse sola (${mb(full.length)} completa${patches[0] ? `, ${mb(patches[0].size)} desde la ${patches[0].from}` : ''}); no hace falta bajarlos.`,
  '',
  'Windows puede mostrar «Windows protegió tu PC» porque la app no está firmada: elige «Más información» y luego «Ejecutar de todas formas».',
].join('\n'));
fs.rmSync(work, { recursive: true, force: true });
