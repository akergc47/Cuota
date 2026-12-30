// Cuota para PC: el núcleo en Rust guarda los datos, hace respaldos,
// abre archivos y enlaces y manda los avisos de Windows.
#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

mod gcal;
mod link;
mod update;

use std::fs;
use std::path::{Path, PathBuf};
use std::sync::Mutex;
use tauri::{AppHandle, Manager};
use tauri_plugin_notification::NotificationExt;

const DATA_FILE: &str = "cuota-data.json";
/// Fotos de referencia y del portafolio (mismo nombre de carpeta que en el iPhone).
const PHOTOS_DIR: &str = "Estudio";
const BACKUPS_DIR: &str = "Respaldos";

/// La versión portable guarda todo junto al .exe: se reconoce por el nombre o porque
/// ya existe su carpeta CuotaDatos (así no se pierden los datos si le cambias el nombre al .exe).
fn portable_dir() -> Option<PathBuf> {
    let exe = std::env::current_exe().ok()?;
    let dir = exe.parent()?;
    let name = exe.file_name()?.to_string_lossy().to_lowercase();
    let d = dir.join("CuotaDatos");
    if name.contains("portable") || d.is_dir() {
        Some(d)
    } else {
        None
    }
}

/// Carpeta de datos.
fn data_dir(app: &AppHandle) -> Result<PathBuf, String> {
    let d = match portable_dir() {
        Some(d) => d,
        None => app.path().app_data_dir().map_err(|e| e.to_string())?,
    };
    fs::create_dir_all(&d).map_err(|e| e.to_string())?;
    Ok(d)
}

fn photos_dir(app: &AppHandle) -> Result<PathBuf, String> {
    let d = data_dir(app)?.join(PHOTOS_DIR);
    fs::create_dir_all(&d).map_err(|e| e.to_string())?;
    Ok(d)
}

fn now_secs() -> u64 {
    std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map(|d| d.as_secs()).unwrap_or(0)
}

#[tauri::command]
fn load_data(app: AppHandle) -> Result<String, String> {
    let dir = data_dir(&app)?;
    let path = dir.join(DATA_FILE);
    match fs::read_to_string(&path) {
        Ok(s) => {
            // Si el archivo está dañado se guarda una copia aparte antes de que la app escriba encima.
            if serde_json::from_str::<serde_json::Value>(&s).is_err() {
                let folder = dir.join(BACKUPS_DIR);
                let _ = fs::create_dir_all(&folder);
                let _ = fs::copy(&path, folder.join(format!("cuota-danado-{}.json", now_secs())));
            }
            Ok(s)
        }
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(String::new()),
        Err(e) => Err(e.to_string()),
    }
}

fn valid_day(day: &str) -> bool {
    day.len() == 10 && day.chars().enumerate().all(|(i, c)| if i == 4 || i == 7 { c == '-' } else { c.is_ascii_digit() })
}

#[tauri::command]
fn save_data(app: AppHandle, json: String, day: Option<String>) -> Result<(), String> {
    // Nunca guardar algo que no sea JSON válido.
    serde_json::from_str::<serde_json::Value>(&json).map_err(|e| e.to_string())?;
    let dir = data_dir(&app)?;
    let path = dir.join(DATA_FILE);
    if let Some(day) = day.filter(|d| valid_day(d)) {
        backup(&dir, &path, &day);
    }
    let tmp = dir.join(format!("{DATA_FILE}.tmp"));
    fs::write(&tmp, &json).map_err(|e| e.to_string())?;
    fs::rename(&tmp, &path).map_err(|e| e.to_string())?;
    Ok(())
}

/// Antes del primer cambio de cada día se guarda una copia de cómo estaban los datos.
/// Se conservan las 10 más recientes.
fn backup(dir: &Path, data: &Path, day: &str) {
    let folder = dir.join(BACKUPS_DIR);
    let file = folder.join(format!("cuota-{day}.json"));
    if file.exists() || !data.exists() || fs::create_dir_all(&folder).is_err() {
        return;
    }
    if fs::copy(data, &file).is_err() {
        return;
    }
    if let Ok(entries) = fs::read_dir(&folder) {
        let mut names: Vec<PathBuf> = entries
            .filter_map(|e| e.ok().map(|e| e.path()))
            .filter(|p| {
                let n = p.file_name().map(|n| n.to_string_lossy().to_string()).unwrap_or_default();
                n.len() == 21 && n.starts_with("cuota-") && n.ends_with(".json") && valid_day(&n[6..16])
            })
            .collect();
        names.sort();
        while names.len() > 10 {
            let old = names.remove(0);
            let _ = fs::remove_file(old);
        }
    }
}

#[derive(serde::Serialize)]
struct BackupInfo {
    name: String,
    size: u64,
    modified: u64,
}

/// Los respaldos automáticos, del más nuevo al más viejo.
#[tauri::command]
fn list_backups(app: AppHandle) -> Result<Vec<BackupInfo>, String> {
    let folder = data_dir(&app)?.join(BACKUPS_DIR);
    let mut out: Vec<BackupInfo> = fs::read_dir(&folder)
        .map(|it| {
            it.filter_map(|e| e.ok())
                .filter_map(|e| {
                    let name = e.file_name().to_string_lossy().to_string();
                    let meta = e.metadata().ok()?;
                    if !name.ends_with(".json") || !meta.is_file() {
                        return None;
                    }
                    let modified = meta.modified().ok()?.duration_since(std::time::UNIX_EPOCH).ok()?.as_secs();
                    Some(BackupInfo { name, size: meta.len(), modified })
                })
                .collect()
        })
        .unwrap_or_default();
    out.sort_by(|a, b| b.modified.cmp(&a.modified));
    Ok(out)
}

fn safe_name(name: &str, ext: &str) -> bool {
    !name.is_empty()
        && name.len() < 90
        && name.ends_with(ext)
        && !name.contains("..")
        && name.chars().all(|c| c.is_ascii_alphanumeric() || c == '-' || c == '_' || c == '.')
}

#[tauri::command]
fn read_backup(app: AppHandle, name: String) -> Result<String, String> {
    if !safe_name(&name, ".json") {
        return Err("Ese respaldo no existe".into());
    }
    fs::read_to_string(data_dir(&app)?.join(BACKUPS_DIR).join(name)).map_err(|e| e.to_string())
}

#[tauri::command]
fn data_folder(app: AppHandle) -> Result<String, String> {
    Ok(data_dir(&app)?.to_string_lossy().to_string())
}

#[tauri::command]
fn open_data_folder(app: AppHandle) -> Result<(), String> {
    let dir = data_dir(&app)?;
    open::that(dir).map_err(|e| e.to_string())
}

#[tauri::command]
async fn save_file(name: String, content: String, bom: bool) -> Result<bool, String> {
    let ext = name.rsplit('.').next().unwrap_or("txt").to_string();
    let file = rfd::AsyncFileDialog::new()
        .set_title("Guardar archivo")
        .set_file_name(&name)
        .add_filter(&ext.to_uppercase(), &[ext.as_str()])
        .save_file()
        .await;
    match file {
        Some(f) => {
            let mut bytes: Vec<u8> = Vec::new();
            if bom {
                bytes.extend_from_slice(&[0xEF, 0xBB, 0xBF]);
            }
            bytes.extend_from_slice(content.as_bytes());
            f.write(&bytes).await.map_err(|e| e.to_string())?;
            Ok(true)
        }
        None => Ok(false),
    }
}

// ---------- Fotos de referencia y portafolio ----------

/// Base64 estándar a bytes (las fotos llegan así desde la interfaz, ya reducidas a JPEG).
fn from_base64(text: &str) -> Result<Vec<u8>, String> {
    let text = text.split_once("base64,").map(|x| x.1).unwrap_or(text);
    let val = |c: u8| -> Option<u32> {
        Some(match c {
            b'A'..=b'Z' => c - b'A',
            b'a'..=b'z' => c - b'a' + 26,
            b'0'..=b'9' => c - b'0' + 52,
            b'+' | b'-' => 62,
            b'/' | b'_' => 63,
            _ => return None,
        } as u32)
    };
    let mut out = Vec::with_capacity(text.len() * 3 / 4);
    let (mut acc, mut bits) = (0u32, 0u32);
    for &c in text.as_bytes() {
        if c == b'=' || c.is_ascii_whitespace() {
            continue;
        }
        let v = val(c).ok_or("La foto no llegó completa")?;
        acc = (acc << 6) | v;
        bits += 6;
        if bits >= 8 {
            bits -= 8;
            out.push((acc >> bits) as u8);
            acc &= (1 << bits) - 1;
        }
    }
    Ok(out)
}

fn photo_id() -> Result<String, String> {
    let mut b = [0u8; 16];
    getrandom::getrandom(&mut b).map_err(|e| e.to_string())?;
    Ok(b.iter().map(|x| format!("{x:02X}")).collect())
}

fn mini_name(name: &str) -> String {
    format!("{}-mini.jpg", name.trim_end_matches(".jpg"))
}

/// Guarda una foto (y su miniatura) y devuelve su nombre.
#[tauri::command]
fn photo_save(app: AppHandle, data: String, mini: String) -> Result<String, String> {
    let full = from_base64(&data)?;
    let small = from_base64(&mini)?;
    if !full.starts_with(&[0xFF, 0xD8]) || !small.starts_with(&[0xFF, 0xD8]) {
        return Err("Ese archivo no es una imagen".into());
    }
    let dir = photos_dir(&app)?;
    let name = format!("{}.jpg", photo_id()?);
    fs::write(dir.join(&name), &full).map_err(|e| e.to_string())?;
    fs::write(dir.join(mini_name(&name)), &small).map_err(|e| e.to_string())?;
    Ok(name)
}

#[tauri::command]
fn photo_delete(app: AppHandle, names: Vec<String>) -> Result<(), String> {
    let dir = photos_dir(&app)?;
    for n in names.iter().filter(|n| safe_name(n, ".jpg")) {
        let _ = fs::remove_file(dir.join(n));
        let _ = fs::remove_file(dir.join(mini_name(n)));
    }
    Ok(())
}

/// Abre la foto en el visor de Windows (para tenerla en otra pantalla mientras dibujas).
#[tauri::command]
fn photo_open(app: AppHandle, name: String) -> Result<(), String> {
    if !safe_name(&name, ".jpg") {
        return Err("Esa foto no existe".into());
    }
    let path = photos_dir(&app)?.join(name);
    if !path.exists() {
        return Err("Esa foto no está en esta PC".into());
    }
    open::that(path).map_err(|e| e.to_string())
}

#[tauri::command]
fn photos_folder(app: AppHandle) -> Result<(), String> {
    open::that(photos_dir(&app)?).map_err(|e| e.to_string())
}

/// Sirve las fotos a la interfaz por foto://… (http://foto.localhost/… en Windows).
fn serve_photo(app: &AppHandle, path: &str) -> tauri::http::Response<Vec<u8>> {
    let name = path.trim_start_matches('/');
    let file = if safe_name(name, ".jpg") { photos_dir(app).ok().map(|d| d.join(name)) } else { None };
    match file.and_then(|f| fs::read(f).ok()) {
        Some(bytes) => tauri::http::Response::builder()
            .header("Content-Type", "image/jpeg")
            .header("Cache-Control", "max-age=31536000, immutable")
            .header("Access-Control-Allow-Origin", "*")
            .body(bytes)
            .unwrap_or_default(),
        None => tauri::http::Response::builder().status(404).body(Vec::new()).unwrap_or_default(),
    }
}

// ---------- Iniciar con Windows ----------

#[cfg(windows)]
mod autostart {
    use winreg::enums::{RegType, HKEY_CURRENT_USER, KEY_SET_VALUE};
    use winreg::{RegKey, RegValue};
    const RUN: &str = r"Software\Microsoft\Windows\CurrentVersion\Run";
    const APPROVED: &str = r"Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run";
    const NAME: &str = "Cuota";

    fn command() -> Result<String, String> {
        let exe = std::env::current_exe().map_err(|e| e.to_string())?;
        Ok(format!("\"{}\" --inicio", exe.display()))
    }

    fn registered(hk: &RegKey) -> bool {
        hk.open_subkey(RUN).and_then(|k| k.get_value::<String, _>(NAME)).is_ok()
    }

    /// El Administrador de tareas puede desactivarla aparte (primer byte impar).
    fn approved(hk: &RegKey) -> bool {
        match hk.open_subkey(APPROVED).and_then(|k| k.get_raw_value(NAME)) {
            Ok(v) => v.bytes.first().map(|b| b & 1 == 0).unwrap_or(true),
            Err(_) => true,
        }
    }

    pub fn is_enabled() -> bool {
        let hk = RegKey::predef(HKEY_CURRENT_USER);
        registered(&hk) && approved(&hk)
    }

    pub fn set(enabled: bool) -> Result<bool, String> {
        let hk = RegKey::predef(HKEY_CURRENT_USER);
        if enabled {
            let (run, _) = hk.create_subkey(RUN).map_err(|e| e.to_string())?;
            run.set_value(NAME, &command()?).map_err(|e| e.to_string())?;
            if let Ok(k) = hk.open_subkey_with_flags(APPROVED, KEY_SET_VALUE) {
                let _ = k.set_raw_value(NAME, &RegValue { vtype: RegType::REG_BINARY, bytes: vec![2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0] });
            }
        } else if let Ok(run) = hk.open_subkey_with_flags(RUN, KEY_SET_VALUE) {
            let _ = run.delete_value(NAME);
        }
        Ok(is_enabled())
    }

    /// Si está activada, la deja apuntando a este .exe (por si se movió la portable).
    pub fn refresh() {
        let hk = RegKey::predef(HKEY_CURRENT_USER);
        if registered(&hk) {
            if let (Ok(run), Ok(cmd)) = (hk.open_subkey_with_flags(RUN, KEY_SET_VALUE), command()) {
                let _ = run.set_value(NAME, &cmd);
            }
        }
    }
}

#[cfg(not(windows))]
mod autostart {
    pub fn is_enabled() -> bool {
        false
    }
    pub fn set(_enabled: bool) -> Result<bool, String> {
        Err("Solo en Windows".into())
    }
    pub fn refresh() {}
}

/// Solo abre direcciones web, nunca archivos ni programas.
#[tauri::command]
fn open_url(url: String) -> Result<(), String> {
    let lower = url.to_lowercase();
    if !(lower.starts_with("https://") || lower.starts_with("http://")) {
        return Err("Solo se abren enlaces web".into());
    }
    open::that(url).map_err(|e| e.to_string())
}

#[tauri::command]
fn notify(app: AppHandle, title: String, body: String) -> Result<(), String> {
    app.notification()
        .builder()
        .title(title)
        .body(body)
        .show()
        .map_err(|e| e.to_string())
}

#[tauri::command]
fn set_autostart(enabled: bool) -> Result<bool, String> {
    autostart::set(enabled)
}

#[tauri::command]
fn get_autostart() -> bool {
    autostart::is_enabled()
}

#[tauri::command]
fn app_version(app: AppHandle) -> String {
    app.package_info().version.to_string()
}

/// Lo último que encontró la búsqueda de actualizaciones.
#[derive(Default)]
struct UpdateState(Mutex<Option<update::Plan>>);

#[tauri::command]
async fn update_check(state: tauri::State<'_, UpdateState>) -> Result<update::Check, String> {
    let exe = std::env::current_exe().map_err(|e| e.to_string())?;
    let (check, plan) = tauri::async_runtime::spawn_blocking(move || update::check(&exe))
        .await
        .map_err(|e| e.to_string())??;
    *state.0.lock().unwrap() = plan;
    Ok(check)
}

/// Descarga e instala la versión encontrada, y reabre la app ya actualizada.
#[tauri::command]
async fn update_install(app: AppHandle, state: tauri::State<'_, UpdateState>) -> Result<(), String> {
    use tauri::Emitter;
    let plan = state.0.lock().unwrap().clone().ok_or("Primero busca la actualización")?;
    let exe = std::env::current_exe().map_err(|e| e.to_string())?;
    let handle = app.clone();
    let exe2 = exe.clone();
    tauri::async_runtime::spawn_blocking(move || {
        update::install(&plan, &exe2, |got, total| {
            let _ = handle.emit("update-progress", serde_json::json!({ "got": got, "total": total }));
        })
    })
    .await
    .map_err(|e| e.to_string())??;
    let _ = app.emit("update-progress", serde_json::json!({ "done": true }));
    update::relaunch(&exe, &[])?;
    std::thread::sleep(std::time::Duration::from_millis(300));
    app.exit(0);
    Ok(())
}

// ---------- Google Calendar ----------

#[tauri::command]
fn gcal_status(app: AppHandle) -> Result<gcal::Status, String> {
    Ok(gcal::status(&data_dir(&app)?))
}

#[tauri::command]
async fn gcal_connect(app: AppHandle) -> Result<Option<String>, String> {
    let dir = data_dir(&app)?;
    tauri::async_runtime::spawn_blocking(move || {
        let state = app.state::<gcal::GoogleState>();
        gcal::connect(&dir, &state)
    })
    .await
    .map_err(|e| e.to_string())?
}

#[tauri::command]
async fn gcal_disconnect(app: AppHandle) -> Result<(), String> {
    let dir = data_dir(&app)?;
    tauri::async_runtime::spawn_blocking(move || {
        let state = app.state::<gcal::GoogleState>();
        gcal::disconnect(&dir, &state)
    })
    .await
    .map_err(|e| e.to_string())
}

#[tauri::command]
async fn gcal_request(app: AppHandle, method: String, url: String, body: Option<String>) -> Result<gcal::Reply, String> {
    let dir = data_dir(&app)?;
    tauri::async_runtime::spawn_blocking(move || {
        let state = app.state::<gcal::GoogleState>();
        gcal::request(&dir, &state, &method, &url, body)
    })
    .await
    .map_err(|e| e.to_string())?
}

fn main() {
    let args: Vec<String> = std::env::args().collect();
    if let Some(code) = update::cli(&args) {
        std::process::exit(code);
    }
    // Borra el .exe anterior y lo que haya sobrado de una actualización.
    if let Ok(exe) = std::env::current_exe() {
        std::thread::spawn(move || update::cleanup(&exe, std::time::Duration::from_secs(30)));
    }
    let started_by_windows = args.iter().any(|a| a == "--inicio");
    std::thread::spawn(autostart::refresh);
    tauri::Builder::default()
        .manage(link::LinkState::default())
        .manage(UpdateState::default())
        .manage(gcal::GoogleState::default())
        .plugin(tauri_plugin_notification::init())
        .register_uri_scheme_protocol("foto", |ctx, req| serve_photo(ctx.app_handle(), req.uri().path()))
        .setup(move |app| {
            // Al prender la PC abre minimizada: solo está para mandar los avisos.
            if started_by_windows {
                if let Some(w) = app.get_webview_window("main") {
                    let _ = w.minimize();
                }
            }
            Ok(())
        })
        .invoke_handler(tauri::generate_handler![
            load_data,
            save_data,
            list_backups,
            read_backup,
            data_folder,
            open_data_folder,
            save_file,
            photo_save,
            photo_delete,
            photo_open,
            photos_folder,
            open_url,
            notify,
            set_autostart,
            get_autostart,
            app_version,
            update_check,
            update_install,
            link::sync_start,
            link::sync_reply,
            link::link_qr,
            link::link_qr_stop,
            gcal_status,
            gcal_connect,
            gcal_disconnect,
            gcal_request
        ])
        .run(tauri::generate_context!())
        .expect("no se pudo iniciar Cuota");
}
