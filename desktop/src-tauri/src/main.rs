// Cuota para PC: el núcleo en Rust guarda los datos, hace respaldos,
// abre archivos y enlaces y manda los avisos de Windows.
#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

mod link;
mod update;

use std::fs;
use std::path::PathBuf;
use std::sync::Mutex;
use tauri::{AppHandle, Manager};
use tauri_plugin_autostart::ManagerExt;
use tauri_plugin_notification::NotificationExt;

const DATA_FILE: &str = "cuota-data.json";

/// Carpeta de datos. La versión portable guarda todo junto al .exe.
fn data_dir(app: &AppHandle) -> Result<PathBuf, String> {
    if let Ok(exe) = std::env::current_exe() {
        let name = exe.file_name().map(|n| n.to_string_lossy().to_lowercase()).unwrap_or_default();
        if name.contains("portable") {
            if let Some(dir) = exe.parent() {
                let d = dir.join("CuotaDatos");
                fs::create_dir_all(&d).map_err(|e| e.to_string())?;
                return Ok(d);
            }
        }
    }
    let d = app.path().app_data_dir().map_err(|e| e.to_string())?;
    fs::create_dir_all(&d).map_err(|e| e.to_string())?;
    Ok(d)
}

#[tauri::command]
fn load_data(app: AppHandle) -> Result<String, String> {
    let path = data_dir(&app)?.join(DATA_FILE);
    match fs::read_to_string(&path) {
        Ok(s) => Ok(s),
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(String::new()),
        Err(e) => Err(e.to_string()),
    }
}

#[tauri::command]
fn save_data(app: AppHandle, json: String) -> Result<(), String> {
    // Nunca guardar algo que no sea JSON válido.
    serde_json::from_str::<serde_json::Value>(&json).map_err(|e| e.to_string())?;
    let dir = data_dir(&app)?;
    let path = dir.join(DATA_FILE);
    let tmp = dir.join(format!("{DATA_FILE}.tmp"));
    fs::write(&tmp, &json).map_err(|e| e.to_string())?;
    fs::rename(&tmp, &path).map_err(|e| e.to_string())?;
    backup(&dir, &json);
    Ok(())
}

/// Una copia al día como máximo; se conservan las 10 más recientes.
fn backup(dir: &PathBuf, json: &str) {
    let folder = dir.join("Respaldos");
    if fs::create_dir_all(&folder).is_err() {
        return;
    }
    let stamp = chrono::Local::now().format("%Y-%m-%d").to_string();
    let file = folder.join(format!("cuota-{stamp}.json"));
    let _ = fs::write(&file, json);
    if let Ok(entries) = fs::read_dir(&folder) {
        let mut names: Vec<PathBuf> = entries
            .filter_map(|e| e.ok().map(|e| e.path()))
            .filter(|p| p.extension().map(|x| x == "json").unwrap_or(false))
            .collect();
        names.sort();
        while names.len() > 10 {
            let old = names.remove(0);
            let _ = fs::remove_file(old);
        }
    }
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
async fn pick_json() -> Result<Option<String>, String> {
    let file = rfd::AsyncFileDialog::new()
        .set_title("Elige el respaldo de Cuota")
        .add_filter("Respaldo de Cuota", &["json"])
        .pick_file()
        .await;
    match file {
        Some(f) => {
            let bytes = f.read().await;
            String::from_utf8(bytes).map(Some).map_err(|e| e.to_string())
        }
        None => Ok(None),
    }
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
fn set_autostart(app: AppHandle, enabled: bool) -> Result<bool, String> {
    let launcher = app.autolaunch();
    if enabled {
        launcher.enable().map_err(|e| e.to_string())?;
    } else {
        launcher.disable().map_err(|e| e.to_string())?;
    }
    launcher.is_enabled().map_err(|e| e.to_string())
}

#[tauri::command]
fn get_autostart(app: AppHandle) -> bool {
    app.autolaunch().is_enabled().unwrap_or(false)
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

fn main() {
    let args: Vec<String> = std::env::args().collect();
    if let Some(code) = update::cli(&args) {
        std::process::exit(code);
    }
    // Borra el .exe anterior y lo que haya sobrado de una actualización.
    if let Ok(exe) = std::env::current_exe() {
        std::thread::spawn(move || update::cleanup(&exe, std::time::Duration::from_secs(30)));
    }
    tauri::Builder::default()
        .manage(link::LinkState::default())
        .manage(UpdateState::default())
        .plugin(tauri_plugin_notification::init())
        .plugin(tauri_plugin_autostart::init(
            tauri_plugin_autostart::MacosLauncher::LaunchAgent,
            None,
        ))
        .invoke_handler(tauri::generate_handler![
            load_data,
            save_data,
            data_folder,
            open_data_folder,
            pick_json,
            save_file,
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
            link::link_qr_stop
        ])
        .run(tauri::generate_context!())
        .expect("no se pudo iniciar Cuota");
}
