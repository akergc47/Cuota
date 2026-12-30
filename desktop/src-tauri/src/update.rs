// Actualizaciones de Cuota para PC.
//
// Cada versión publicada en GitHub trae un archivo `cuota-pc-actualizacion.json`
// con la versión, las novedades, la app completa comprimida y "parches" que solo
// contienen lo que cambió desde las versiones anteriores. La app descarga el
// parche que le toca (o la app completa comprimida si no hay parche para su
// versión), arma el .exe nuevo junto al actual, comprueba que sea idéntico al
// publicado, cambia uno por otro y se vuelve a abrir.
//
// Windows no deja borrar un .exe que está abierto, pero sí cambiarle el nombre.
// Por eso el .exe actual pasa a llamarse `<nombre>.anterior`, el nuevo toma su
// lugar y, al volver a abrir, la app borra el anterior y lo que haya sobrado.

use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use std::fs;
use std::io::{Read, Write};
use std::path::{Path, PathBuf};
use std::time::Duration;

pub const REPO: &str = "akergc47/Cuota";
pub const MANIFEST_NAME: &str = "cuota-pc-actualizacion.json";
pub const VERSION: &str = env!("CARGO_PKG_VERSION");
/// Ventana de zstd para los parches: alcanza para un .exe de hasta 128 MB.
const WINDOW_LOG: u32 = 27;
const OLD_SUFFIX: &str = "anterior";
const NEW_SUFFIX: &str = "nuevo";

#[derive(Serialize, Deserialize, Clone, Debug)]
pub struct Manifest {
    pub version: String,
    #[serde(default)]
    pub notes: Vec<String>,
    /// Huella y tamaño del .exe final.
    pub exe_sha256: String,
    pub exe_size: u64,
    /// La app completa comprimida con zstd.
    pub full: Asset,
    #[serde(default)]
    pub patches: Vec<Patch>,
}

#[derive(Serialize, Deserialize, Clone, Debug)]
pub struct Asset {
    pub name: String,
    pub size: u64,
    pub sha256: String,
}

#[derive(Serialize, Deserialize, Clone, Debug)]
pub struct Patch {
    pub from: String,
    pub from_sha256: String,
    pub name: String,
    pub size: u64,
    pub sha256: String,
}

/// Lo que se le muestra a la interfaz.
#[derive(Serialize, Clone, Debug, Default)]
pub struct Check {
    pub available: bool,
    pub current: String,
    pub version: String,
    pub notes: Vec<String>,
    /// "parche", "completa" o "pagina" (versión vieja sin actualización automática).
    pub kind: String,
    pub size: u64,
    pub page: String,
}

/// Lo que se va a descargar.
#[derive(Clone, Debug)]
pub struct Plan {
    pub manifest: Manifest,
    pub url: String,
    pub asset: Asset,
    pub is_patch: bool,
}

// ---------- Versiones ----------

pub fn parse_version(v: &str) -> Vec<u64> {
    v.trim().trim_start_matches("pc-v").trim_start_matches('v').split('.').map(|p| p.parse().unwrap_or(0)).collect()
}

pub fn is_newer(candidate: &str, current: &str) -> bool {
    let (a, b) = (parse_version(candidate), parse_version(current));
    for i in 0..a.len().max(b.len()) {
        let (x, y) = (a.get(i).copied().unwrap_or(0), b.get(i).copied().unwrap_or(0));
        if x != y {
            return x > y;
        }
    }
    false
}

// ---------- Huellas y parches ----------

pub fn sha256_hex(bytes: &[u8]) -> String {
    let mut h = Sha256::new();
    h.update(bytes);
    h.finalize().iter().map(|b| format!("{b:02x}")).collect()
}

/// Crea un parche: el .exe nuevo comprimido usando el anterior como referencia.
pub fn make_patch(old: &[u8], new: &[u8]) -> Result<Vec<u8>, String> {
    let mut out = Vec::new();
    {
        let mut enc = zstd::stream::write::Encoder::with_ref_prefix(&mut out, 19, old).map_err(|e| e.to_string())?;
        enc.window_log(WINDOW_LOG).map_err(|e| e.to_string())?;
        enc.long_distance_matching(true).map_err(|e| e.to_string())?;
        enc.include_checksum(true).map_err(|e| e.to_string())?;
        enc.write_all(new).map_err(|e| e.to_string())?;
        enc.finish().map_err(|e| e.to_string())?;
    }
    Ok(out)
}

pub fn apply_patch(old: &[u8], patch: &[u8]) -> Result<Vec<u8>, String> {
    let mut dec = zstd::stream::read::Decoder::with_ref_prefix(patch, old).map_err(|e| e.to_string())?;
    dec.window_log_max(WINDOW_LOG).map_err(|e| e.to_string())?;
    let mut out = Vec::new();
    dec.read_to_end(&mut out).map_err(|e| format!("El parche no se pudo aplicar: {e}"))?;
    Ok(out)
}

pub fn compress_full(exe: &[u8]) -> Result<Vec<u8>, String> {
    let mut out = Vec::new();
    {
        let mut enc = zstd::stream::write::Encoder::new(&mut out, 19).map_err(|e| e.to_string())?;
        enc.window_log(WINDOW_LOG).map_err(|e| e.to_string())?;
        enc.long_distance_matching(true).map_err(|e| e.to_string())?;
        enc.include_checksum(true).map_err(|e| e.to_string())?;
        enc.write_all(exe).map_err(|e| e.to_string())?;
        enc.finish().map_err(|e| e.to_string())?;
    }
    Ok(out)
}

pub fn decompress_full(data: &[u8]) -> Result<Vec<u8>, String> {
    let mut dec = zstd::stream::read::Decoder::new(data).map_err(|e| e.to_string())?;
    dec.window_log_max(WINDOW_LOG).map_err(|e| e.to_string())?;
    let mut out = Vec::new();
    dec.read_to_end(&mut out).map_err(|e| format!("La descarga llegó dañada: {e}"))?;
    Ok(out)
}

/// Elige el parche para el .exe actual; si no hay, la app completa.
pub fn choose(manifest: &Manifest, current_version: &str, current_sha: &str) -> (Asset, bool) {
    if let Some(p) = manifest.patches.iter().find(|p| p.from == current_version && p.from_sha256.eq_ignore_ascii_case(current_sha)) {
        let a = Asset { name: p.name.clone(), size: p.size, sha256: p.sha256.clone() };
        if a.size < manifest.full.size {
            return (a, true);
        }
    }
    (manifest.full.clone(), false)
}

/// Arma el .exe nuevo y comprueba que sea exactamente el publicado.
pub fn build_new_exe(manifest: &Manifest, current_exe: &[u8], download: &[u8], is_patch: bool, asset: &Asset) -> Result<Vec<u8>, String> {
    if !sha256_hex(download).eq_ignore_ascii_case(&asset.sha256) {
        return Err("La descarga llegó incompleta. Intenta de nuevo.".into());
    }
    let new = if is_patch { apply_patch(current_exe, download)? } else { decompress_full(download)? };
    if new.len() as u64 != manifest.exe_size || !sha256_hex(&new).eq_ignore_ascii_case(&manifest.exe_sha256) {
        return Err("La versión nueva no coincide con la publicada; no se instaló nada.".into());
    }
    Ok(new)
}

// ---------- Archivos ----------

fn sibling(exe: &Path, suffix: &str) -> PathBuf {
    let name = exe.file_name().map(|n| n.to_string_lossy().to_string()).unwrap_or_else(|| "cuota.exe".into());
    exe.with_file_name(format!("{name}.{suffix}"))
}

/// Pone el .exe nuevo en lugar del actual. Si algo falla, deja el actual como estaba.
pub fn swap_in(exe: &Path, new_bytes: &[u8]) -> Result<(), String> {
    let new_path = sibling(exe, NEW_SUFFIX);
    let old_path = sibling(exe, OLD_SUFFIX);
    let _ = fs::remove_file(&new_path);
    if old_path.exists() && fs::remove_file(&old_path).is_err() {
        // Un .anterior que sigue en uso: se aparta con otro nombre y se borra después.
        let _ = fs::rename(&old_path, sibling(exe, &format!("{OLD_SUFFIX}{}", std::process::id())));
    }
    let write = || -> std::io::Result<()> {
        let mut f = fs::File::create(&new_path)?;
        f.write_all(new_bytes)?;
        f.sync_all()?;
        drop(f);
        // Los mismos permisos que el actual (en Linux, que siga siendo ejecutable).
        fs::set_permissions(&new_path, fs::metadata(exe)?.permissions())
    };
    write().map_err(|e| format!("No se pudo escribir en la carpeta de Cuota ({e}). Si está en una carpeta protegida, muévela a Documentos."))?;
    if let Err(e) = fs::rename(exe, &old_path) {
        let _ = fs::remove_file(&new_path);
        return Err(format!("No se pudo reemplazar la app ({e})."));
    }
    if let Err(e) = fs::rename(&new_path, exe) {
        let _ = fs::rename(&old_path, exe);
        let _ = fs::remove_file(&new_path);
        return Err(format!("No se pudo reemplazar la app ({e})."));
    }
    Ok(())
}

/// Borra lo que dejó una actualización: el .exe anterior y descargas a medias.
/// El anterior sigue bloqueado unos segundos mientras la versión vieja termina
/// de cerrarse, así que se reintenta durante `wait`.
pub fn cleanup(exe: &Path, wait: Duration) -> usize {
    let dir = match exe.parent() { Some(d) => d.to_path_buf(), None => return 0 };
    let base = exe.file_name().map(|n| n.to_string_lossy().to_string()).unwrap_or_default();
    let leftovers = || -> Vec<PathBuf> {
        fs::read_dir(&dir)
            .map(|it| {
                it.filter_map(|e| e.ok().map(|e| e.path()))
                    .filter(|p| {
                        let n = p.file_name().map(|n| n.to_string_lossy().to_string()).unwrap_or_default();
                        n.starts_with(&format!("{base}.{OLD_SUFFIX}")) || n == format!("{base}.{NEW_SUFFIX}")
                    })
                    .collect()
            })
            .unwrap_or_default()
    };
    let start = std::time::Instant::now();
    let mut removed = 0;
    loop {
        let left = leftovers();
        for p in &left {
            if fs::remove_file(p).is_ok() {
                removed += 1;
            }
        }
        if leftovers().is_empty() || start.elapsed() >= wait {
            return removed;
        }
        std::thread::sleep(Duration::from_millis(250));
    }
}

// ---------- Descargas ----------

fn agent() -> ureq::Agent {
    let mut b = ureq::AgentBuilder::new();
    // HTTPS con el propio Windows (Schannel): usa los certificados del sistema y no infla la app.
    if let Ok(tls) = native_tls::TlsConnector::new() {
        b = b.tls_connector(std::sync::Arc::new(tls));
    }
    b
        .timeout_connect(Duration::from_secs(15))
        .timeout_read(Duration::from_secs(60))
        .user_agent(&format!("Cuota-PC/{VERSION}"))
        .try_proxy_from_env(true)
        .build()
}

fn net_error(e: ureq::Error) -> String {
    match e {
        ureq::Error::Status(403 | 429, _) => "GitHub está limitando las consultas por ahora. Intenta de nuevo en un rato.".into(),
        ureq::Error::Status(code, _) => format!("GitHub respondió con el código {code}."),
        ureq::Error::Transport(t) => format!("Sin conexión con GitHub ({t})."),
    }
}

fn get_json(url: &str) -> Result<serde_json::Value, String> {
    agent()
        .get(url)
        .set("Accept", "application/vnd.github+json")
        .call()
        .map_err(net_error)?
        .into_string()
        .map_err(|e| e.to_string())
        .and_then(|t| serde_json::from_str(&t).map_err(|e| e.to_string()))
}

pub fn download(url: &str, expected: u64, mut progress: impl FnMut(u64, u64)) -> Result<Vec<u8>, String> {
    let res = agent().get(url).call().map_err(net_error)?;
    let total = res.header("Content-Length").and_then(|v| v.parse().ok()).unwrap_or(expected);
    let mut reader = res.into_reader().take(256 * 1024 * 1024);
    let mut out = Vec::with_capacity(total as usize);
    let mut buf = vec![0u8; 64 * 1024];
    let mut last = 0u64;
    loop {
        let n = reader.read(&mut buf).map_err(|e| format!("Se cortó la descarga: {e}"))?;
        if n == 0 {
            break;
        }
        out.extend_from_slice(&buf[..n]);
        let got = out.len() as u64;
        if got - last >= 32 * 1024 || got == total {
            progress(got, total);
            last = got;
        }
    }
    progress(out.len() as u64, total.max(out.len() as u64));
    Ok(out)
}

/// La versión de PC más nueva publicada (las de iPhone se ignoran).
fn newest_release() -> Result<Option<serde_json::Value>, String> {
    // CUOTA_RELEASES_URL solo sirve para probar con un servidor local.
    let url = std::env::var("CUOTA_RELEASES_URL").unwrap_or_else(|_| format!("https://api.github.com/repos/{REPO}/releases?per_page=30"));
    let list = get_json(&url)?;
    let mut best: Option<serde_json::Value> = None;
    for r in list.as_array().cloned().unwrap_or_default() {
        let tag = r["tag_name"].as_str().unwrap_or("");
        if !tag.starts_with("pc-v") || r["draft"].as_bool().unwrap_or(false) {
            continue;
        }
        if best.as_ref().map(|b| is_newer(tag, b["tag_name"].as_str().unwrap_or(""))).unwrap_or(true) {
            best = Some(r);
        }
    }
    Ok(best)
}

fn asset_url(release: &serde_json::Value, name: &str) -> Option<String> {
    release["assets"].as_array()?.iter().find(|a| a["name"].as_str() == Some(name)).and_then(|a| a["browser_download_url"].as_str().map(String::from))
}

/// Busca si hay versión nueva y qué haría falta descargar.
pub fn check(current_exe: &Path) -> Result<(Check, Option<Plan>), String> {
    let mut c = Check { current: VERSION.into(), ..Default::default() };
    let Some(rel) = newest_release()? else { return Ok((c, None)) };
    let tag = rel["tag_name"].as_str().unwrap_or("");
    c.version = tag.trim_start_matches("pc-v").to_string();
    c.page = rel["html_url"].as_str().unwrap_or("").to_string();
    if !is_newer(&c.version, VERSION) {
        return Ok((c, None));
    }
    c.available = true;
    let Some(murl) = asset_url(&rel, MANIFEST_NAME) else {
        c.kind = "pagina".into();
        return Ok((c, None));
    };
    let manifest: Manifest = serde_json::from_value(get_json(&murl)?).map_err(|e| format!("La información de la versión nueva no se pudo leer: {e}"))?;
    let exe = fs::read(current_exe).map_err(|e| e.to_string())?;
    let (asset, is_patch) = choose(&manifest, VERSION, &sha256_hex(&exe));
    let Some(url) = asset_url(&rel, &asset.name) else {
        c.kind = "pagina".into();
        return Ok((c, None));
    };
    c.notes = manifest.notes.clone();
    c.kind = if is_patch { "parche" } else { "completa" }.into();
    c.size = asset.size;
    Ok((c, Some(Plan { manifest, url, asset, is_patch })))
}

/// Descarga, arma y deja instalado el .exe nuevo. No reinicia.
pub fn install(plan: &Plan, current_exe: &Path, progress: impl FnMut(u64, u64)) -> Result<(), String> {
    let data = download(&plan.url, plan.asset.size, progress)?;
    let exe = fs::read(current_exe).map_err(|e| e.to_string())?;
    let new = build_new_exe(&plan.manifest, &exe, &data, plan.is_patch, &plan.asset)?;
    swap_in(current_exe, &new)?;
    set_installed_version(current_exe, &plan.manifest.version);
    Ok(())
}

/// Instalación hecha con el instalador: actualiza la versión que muestra
/// Windows en "Aplicaciones instaladas". La portable no tiene registro.
#[cfg(windows)]
pub fn set_installed_version(exe: &Path, version: &str) {
    use winreg::enums::{HKEY_CURRENT_USER, KEY_READ, KEY_WRITE};
    let Ok(key) = winreg::RegKey::predef(HKEY_CURRENT_USER).open_subkey_with_flags(r"Software\Microsoft\Windows\CurrentVersion\Uninstall\Cuota", KEY_READ | KEY_WRITE) else { return };
    let loc: String = key.get_value("InstallLocation").unwrap_or_default();
    let loc = loc.trim_matches('"').trim_end_matches('\\').to_lowercase();
    let dir = exe.parent().map(|d| d.to_string_lossy().trim_end_matches('\\').to_lowercase()).unwrap_or_default();
    if !loc.is_empty() && loc == dir {
        let _ = key.set_value("DisplayVersion", &version.to_string());
    }
}

#[cfg(not(windows))]
pub fn set_installed_version(_exe: &Path, _version: &str) {}

/// Abre el .exe (ya actualizado) y avisa que viene de una actualización.
pub fn relaunch(exe: &Path, extra: &[String]) -> Result<(), String> {
    std::process::Command::new(exe).arg("--actualizado").args(extra).spawn().map(|_| ()).map_err(|e| e.to_string())
}

// ---------- Herramientas para la compilación y las pruebas ----------

/// Modos de línea de comandos (sin ventana). Devuelve Some(código) si se usó uno.
///   --cuota-parche VIEJO NUEVO SALIDA        crea un parche
///   --cuota-comprimir EXE SALIDA             comprime la app completa
///   --cuota-version ARCHIVO                  escribe la versión y sale
///   --cuota-prueba MANIFIESTO CARPETA LOG    instala desde archivos locales y reabre
///   --cuota-buscar LOG                       revisa GitHub y baja la versión publicada (sin instalar)
pub fn cli(args: &[String]) -> Option<i32> {
    let a = |i: usize| args.get(i).cloned().unwrap_or_default();
    let log = |path: &str, text: &str| {
        let _ = fs::OpenOptions::new().create(true).append(true).open(path).and_then(|mut f| writeln!(f, "{text}"));
    };
    match args.get(1).map(String::as_str) {
        Some("--cuota-parche") => {
            let r = (|| -> Result<(), String> {
                let old = fs::read(a(2)).map_err(|e| e.to_string())?;
                let new = fs::read(a(3)).map_err(|e| e.to_string())?;
                let p = make_patch(&old, &new)?;
                if apply_patch(&old, &p)? != new {
                    return Err("el parche no reproduce el exe".into());
                }
                fs::write(a(4), p).map_err(|e| e.to_string())
            })();
            Some(if r.is_ok() { 0 } else { 2 })
        }
        Some("--cuota-comprimir") => {
            let r = (|| -> Result<(), String> {
                let exe = fs::read(a(2)).map_err(|e| e.to_string())?;
                let z = compress_full(&exe)?;
                if decompress_full(&z)? != exe {
                    return Err("no reproduce el exe".into());
                }
                fs::write(a(3), z).map_err(|e| e.to_string())
            })();
            Some(if r.is_ok() { 0 } else { 2 })
        }
        Some("--cuota-version") => {
            log(&a(2), &format!("version {VERSION}"));
            Some(0)
        }
        Some("--actualizado") if args.get(2).map(String::as_str) == Some("--cuota-version") => {
            // La prueba de actualización reabre así: limpia como en un arranque normal y reporta.
            let exe = std::env::current_exe().unwrap_or_default();
            let removed = cleanup(&exe, Duration::from_secs(20));
            log(&a(3), &format!("reabierta version {VERSION}, archivos borrados {removed}"));
            Some(0)
        }
        Some("--cuota-buscar") => {
            let r = (|| -> Result<(), String> {
                let rel = newest_release()?.ok_or("no hay versiones de PC")?;
                let murl = asset_url(&rel, MANIFEST_NAME).ok_or("la versión no trae manifiesto")?;
                let m: Manifest = serde_json::from_value(get_json(&murl)?).map_err(|e| e.to_string())?;
                let url = asset_url(&rel, &m.full.name).ok_or("falta la app completa")?;
                let data = download(&url, m.full.size, |_, _| {})?;
                let exe = decompress_full(&data)?;
                if sha256_hex(&exe) != m.exe_sha256 {
                    return Err("la app descargada no coincide".into());
                }
                log(&a(2), &format!("GitHub respondió: {} ({} parches), descarga de {} bytes verificada", m.version, m.patches.len(), data.len()));
                Ok(())
            })();
            if let Err(e) = &r {
                log(&a(2), &format!("error: {e}"));
            }
            Some(if r.is_ok() { 0 } else { 2 })
        }
        Some("--cuota-prueba") => {
            let (mpath, dir, logp) = (a(2), PathBuf::from(a(3)), a(4));
            let r = (|| -> Result<(), String> {
                let m: Manifest = serde_json::from_slice(&fs::read(&mpath).map_err(|e| e.to_string())?).map_err(|e| e.to_string())?;
                let exe_path = std::env::current_exe().map_err(|e| e.to_string())?;
                let exe = fs::read(&exe_path).map_err(|e| e.to_string())?;
                let (asset, is_patch) = choose(&m, VERSION, &sha256_hex(&exe));
                log(&logp, &format!("de {VERSION} a {}: {} {} ({} bytes)", m.version, if is_patch { "parche" } else { "completa" }, asset.name, asset.size));
                let data = fs::read(dir.join(&asset.name)).map_err(|e| e.to_string())?;
                let new = build_new_exe(&m, &exe, &data, is_patch, &asset)?;
                swap_in(&exe_path, &new)?;
                log(&logp, "reemplazada");
                relaunch(&exe_path, &["--cuota-version".into(), logp.clone()])
            })();
            if let Err(e) = &r {
                log(&logp, &format!("error: {e}"));
            }
            Some(if r.is_ok() { 0 } else { 2 })
        }
        _ => None,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn versions() {
        assert!(is_newer("1.0.10", "1.0.9"));
        assert!(is_newer("pc-v1.1.0", "1.0.99"));
        assert!(!is_newer("1.0.2", "1.0.2"));
        assert!(!is_newer("1.0.1", "1.0.2"));
    }

    #[test]
    fn patch_roundtrip_and_swap() {
        let old: Vec<u8> = (0..400_000u32).map(|i| (i % 251) as u8 ^ (i / 7000) as u8).collect();
        let mut new = old.clone();
        new.splice(1000..1000, b"cambio".iter().copied());
        new[300_000] ^= 0xFF;
        let p = make_patch(&old, &new).unwrap();
        assert!(p.len() < 2_000, "parche de {} bytes", p.len());
        assert_eq!(apply_patch(&old, &p).unwrap(), new);
        let full = compress_full(&new).unwrap();
        let m = Manifest {
            version: "1.0.9".into(),
            notes: vec![],
            exe_sha256: sha256_hex(&new),
            exe_size: new.len() as u64,
            full: Asset { name: "full.zst".into(), size: full.len() as u64, sha256: sha256_hex(&full) },
            patches: vec![Patch { from: "1.0.8".into(), from_sha256: sha256_hex(&old), name: "p.zst".into(), size: p.len() as u64, sha256: sha256_hex(&p) }],
        };
        let (a, is_patch) = choose(&m, "1.0.8", &sha256_hex(&old));
        assert!(is_patch && a.name == "p.zst");
        let (a2, is_patch2) = choose(&m, "1.0.7", &sha256_hex(&old));
        assert!(!is_patch2 && a2.name == "full.zst");
        // Un exe modificado no usa el parche.
        assert!(!choose(&m, "1.0.8", "abc").1);
        assert_eq!(build_new_exe(&m, &old, &p, true, &a).unwrap(), new);
        assert_eq!(build_new_exe(&m, &old, &full, false, &a2).unwrap(), new);
        assert!(build_new_exe(&m, &old, &p[..p.len() - 1], true, &a).is_err());

        let dir = std::env::temp_dir().join(format!("cuota-upd-{}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        fs::create_dir_all(&dir).unwrap();
        let exe = dir.join("Cuota-PC-portable-1.0.8.exe");
        fs::write(&exe, &old).unwrap();
        swap_in(&exe, &new).unwrap();
        assert_eq!(fs::read(&exe).unwrap(), new);
        assert!(sibling(&exe, OLD_SUFFIX).exists());
        assert_eq!(cleanup(&exe, Duration::from_secs(1)), 1);
        assert_eq!(fs::read_dir(&dir).unwrap().count(), 1);
        let _ = fs::remove_dir_all(&dir);
    }
}
