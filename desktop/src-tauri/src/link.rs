// Sincronización con el iPhone por la red local.
//
// La PC abre un servidor pequeño mientras Cuota está abierta y se anuncia en la red
// (Bonjour/mDNS, _cuota._tcp) para que el iPhone la encuentre aunque cambie su dirección.
// El iPhone se vincula una vez escaneando un código QR (clave de un solo uso, 15 minutos)
// y desde ahí usa una clave propia. Cada petición pasa a la interfaz (sync.js), que es la
// que guarda los datos y decide qué cambios ganan; aquí solo se revisa y se transporta.

use serde::Serialize;
use serde_json::json;
use std::collections::HashMap;
use std::io::Read;
use std::net::{IpAddr, Ipv4Addr};
use std::sync::mpsc::{channel, Sender};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};
use tauri::{AppHandle, Emitter, State};

const MAX_BODY: u64 = 60 * 1024 * 1024;
const QR_LIFETIME: Duration = Duration::from_secs(15 * 60);
const ANSWER_WAIT: Duration = Duration::from_secs(25);
const SERVICE: &str = "_cuota._tcp.local.";

#[derive(Default)]
struct Inner {
    port: u16,
    started: bool,
    next_id: u64,
    pending: HashMap<u64, Sender<(u16, String)>>,
    qr: Option<(String, Instant)>,
    mdns: Option<mdns_sd::ServiceDaemon>,
    advertised: Option<String>,
}

#[derive(Default, Clone)]
pub struct LinkState(Arc<Mutex<Inner>>);

#[derive(Serialize)]
pub struct LinkInfo {
    ip: String,
    port: u16,
    others: Vec<String>,
    name: String,
    discoverable: bool,
}

#[derive(Serialize)]
pub struct QrInfo {
    qr_svg: String,
    url: String,
    ip: String,
    port: u16,
    others: Vec<String>,
}

fn token() -> Result<String, String> {
    let mut b = [0u8; 16];
    getrandom::getrandom(&mut b).map_err(|e| e.to_string())?;
    Ok(b.iter().map(|x| format!("{x:02x}")).collect())
}

fn is_private(ip: &Ipv4Addr) -> bool {
    let o = ip.octets();
    o[0] == 10 || (o[0] == 172 && (16..=31).contains(&o[1])) || (o[0] == 192 && o[1] == 168)
}

/// Direcciones de la red local, la más probable primero (192.168 suele ser el Wi-Fi de casa).
fn local_ips() -> Vec<Ipv4Addr> {
    let mut out: Vec<Ipv4Addr> = Vec::new();
    if let Ok(IpAddr::V4(v4)) = local_ip_address::local_ip() {
        if is_private(&v4) {
            out.push(v4);
        }
    }
    if let Ok(list) = local_ip_address::list_afinet_netifas() {
        for (_, ip) in list {
            if let IpAddr::V4(v4) = ip {
                if is_private(&v4) && !out.contains(&v4) {
                    out.push(v4);
                }
            }
        }
    }
    out.sort_by_key(|ip| if ip.octets()[0] == 192 { 0 } else { 1 });
    out
}

/// Nombre de la PC para mostrarlo en el iPhone.
pub fn pc_name() -> String {
    let raw = std::env::var("COMPUTERNAME")
        .or_else(|_| std::env::var("HOSTNAME"))
        .unwrap_or_else(|_| "PC".into());
    let clean: String = raw
        .chars()
        .filter(|c| c.is_alphanumeric() || *c == '-' || *c == ' ')
        .take(40)
        .collect();
    if clean.trim().is_empty() {
        "PC".into()
    } else {
        clean
    }
}

fn json_response(code: u16, body: &str) -> tiny_http::Response<std::io::Cursor<Vec<u8>>> {
    let header = tiny_http::Header::from_bytes(&b"Content-Type"[..], &b"application/json"[..]).unwrap();
    tiny_http::Response::from_string(body.to_string()).with_status_code(code).with_header(header)
}

fn message(code: u16, text: &str) -> tiny_http::Response<std::io::Cursor<Vec<u8>>> {
    json_response(code, &json!({ "ok": false, "message": text }).to_string())
}

fn header(req: &tiny_http::Request, name: &'static str) -> String {
    req.headers()
        .iter()
        .find(|h| h.field.equiv(name))
        .map(|h| h.value.as_str().trim().to_string())
        .unwrap_or_default()
}

fn read_body(req: &mut tiny_http::Request) -> Option<String> {
    let mut body = String::new();
    req.as_reader().take(MAX_BODY).read_to_string(&mut body).ok().map(|_| body)
}

/// Pasa la petición a la interfaz y espera su respuesta.
fn ask_ui(app: &AppHandle, state: &LinkState, kind: &str, key: &str, body: String) -> (u16, String) {
    let (tx, rx) = channel();
    let id = {
        let mut g = state.0.lock().unwrap();
        g.next_id += 1;
        let id = g.next_id;
        g.pending.insert(id, tx);
        id
    };
    let sent = app.emit("pc-sync-request", json!({ "id": id, "kind": kind, "key": key, "body": body }));
    let answer = if sent.is_ok() { rx.recv_timeout(ANSWER_WAIT).ok() } else { None };
    state.0.lock().unwrap().pending.remove(&id);
    answer.unwrap_or((
        503,
        json!({ "ok": false, "message": "Cuota para PC está ocupada. Intenta en un momento." }).to_string(),
    ))
}

fn serve(app: AppHandle, state: LinkState, mut req: tiny_http::Request, version: String) {
    let path = req.url().split('?').next().unwrap_or("").to_string();
    let method = req.method().clone();
    let response = match (method, path.as_str()) {
        (tiny_http::Method::Get, "/ping") => json_response(
            200,
            &json!({ "app": "Cuota PC", "version": version, "name": pc_name() }).to_string(),
        ),
        (tiny_http::Method::Post, "/pair") => {
            let given = header(&req, "X-Cuota-Token");
            let valid = {
                let g = state.0.lock().unwrap();
                matches!(&g.qr, Some((t, at)) if !given.is_empty() && *t == given && at.elapsed() < QR_LIFETIME)
            };
            if !valid {
                message(403, "El código ya no es válido. Genera uno nuevo en Cuota para PC.")
            } else {
                match read_body(&mut req) {
                    None => message(400, "Los datos no llegaron completos. Intenta de nuevo."),
                    Some(body) => {
                        let (code, text) = ask_ui(&app, &state, "pair", "", body);
                        if code == 200 {
                            // La clave del QR sirve una sola vez.
                            state.0.lock().unwrap().qr = None;
                        }
                        json_response(code, &text)
                    }
                }
            }
        }
        (tiny_http::Method::Get, "/rev") | (tiny_http::Method::Post, "/sync2") => {
            let key = header(&req, "X-Cuota-Key");
            if key.len() < 16 {
                message(401, "Vuelve a escanear el código en Cuota para PC.")
            } else {
                let kind = if path == "/rev" { "rev" } else { "sync" };
                let body = if kind == "sync" { read_body(&mut req) } else { Some(String::new()) };
                match body {
                    None => message(400, "Los datos no llegaron completos. Intenta de nuevo."),
                    Some(body) => {
                        let (code, text) = ask_ui(&app, &state, kind, &key, body);
                        json_response(code, &text)
                    }
                }
            }
        }
        // Versión anterior del iPhone (envío de una sola vez).
        (tiny_http::Method::Post, "/sync") => message(
            426,
            "Actualiza Cuota en tu iPhone a la versión más nueva para sincronizar con la PC.",
        ),
        _ => json_response(404, "{\"ok\":false}"),
    };
    let _ = req.respond(response);
}

fn start_server(app: &AppHandle, state: &LinkState) -> Result<u16, String> {
    {
        let g = state.0.lock().unwrap();
        if g.started {
            return Ok(g.port);
        }
    }
    let server = tiny_http::Server::http("0.0.0.0:47821")
        .or_else(|_| tiny_http::Server::http("0.0.0.0:0"))
        .map_err(|e| e.to_string())?;
    let port = server.server_addr().to_ip().map(|a| a.port()).ok_or("Sin puerto")?;
    {
        let mut g = state.0.lock().unwrap();
        g.started = true;
        g.port = port;
    }
    let app = app.clone();
    let state = state.clone();
    let version = app.package_info().version.to_string();
    std::thread::spawn(move || {
        for req in server.incoming_requests() {
            let (app, state, version) = (app.clone(), state.clone(), version.clone());
            std::thread::spawn(move || serve(app, state, req, version));
        }
    });
    Ok(port)
}

/// Anuncia la PC en la red para que el iPhone la encuentre si cambia la dirección.
fn advertise(state: &LinkState, pc_id: &str, port: u16) -> bool {
    let mut g = state.0.lock().unwrap();
    if g.advertised.as_deref() == Some(pc_id) {
        return true;
    }
    if g.mdns.is_none() {
        match mdns_sd::ServiceDaemon::new() {
            Ok(d) => g.mdns = Some(d),
            Err(_) => return false,
        }
    }
    let short: String = pc_id
        .chars()
        .filter(|c| c.is_ascii_alphanumeric())
        .take(8)
        .collect::<String>()
        .to_lowercase();
    let instance = format!("Cuota {} {}", pc_name(), short);
    let host = format!("cuota-{short}.local.");
    let props = [("id", pc_id.to_string()), ("name", pc_name())];
    let info = match mdns_sd::ServiceInfo::new(SERVICE, &instance, &host, "", port, &props[..]) {
        Ok(i) => i.enable_addr_auto(),
        Err(_) => return false,
    };
    let ok = g.mdns.as_ref().map(|d| d.register(info).is_ok()).unwrap_or(false);
    if ok {
        g.advertised = Some(pc_id.to_string());
    }
    ok
}

/// Arranca el servidor (una sola vez) y anuncia la PC. Lo llama la interfaz al abrir.
#[tauri::command]
pub fn sync_start(app: AppHandle, state: State<LinkState>, pc_id: String) -> Result<LinkInfo, String> {
    let port = start_server(&app, &state)?;
    let discoverable = advertise(&state, &pc_id, port);
    let ips = local_ips();
    Ok(LinkInfo {
        ip: ips.first().map(|i| i.to_string()).unwrap_or_default(),
        port,
        others: ips.iter().skip(1).map(|x| x.to_string()).collect(),
        name: pc_name(),
        discoverable,
    })
}

/// La interfaz contesta una petición del iPhone.
#[tauri::command]
pub fn sync_reply(state: State<LinkState>, id: u64, status: u16, body: String) {
    if let Some(tx) = state.0.lock().unwrap().pending.remove(&id) {
        let _ = tx.send((status, body));
    }
}

/// Código QR para vincular un iPhone (sirve una vez y dura 15 minutos).
#[tauri::command]
pub fn link_qr(app: AppHandle, state: State<LinkState>, ip: Option<String>) -> Result<QrInfo, String> {
    let port = start_server(&app, &state)?;
    let ips = local_ips();
    let chosen = match ip.and_then(|s| s.parse::<Ipv4Addr>().ok()) {
        Some(v) if ips.contains(&v) => v,
        _ => *ips.first().ok_or("No encontré una red Wi-Fi o cable en esta PC")?,
    };
    let tok = token()?;
    state.0.lock().unwrap().qr = Some((tok.clone(), Instant::now()));
    let url = format!("cuota://pc?h={chosen}:{port}&t={tok}&v=2");
    let code = qrcode::QrCode::new(url.as_bytes()).map_err(|e| e.to_string())?;
    let qr_svg = code
        .render::<qrcode::render::svg::Color>()
        .min_dimensions(240, 240)
        .quiet_zone(true)
        .dark_color(qrcode::render::svg::Color("#000000"))
        .light_color(qrcode::render::svg::Color("#ffffff"))
        .build();
    Ok(QrInfo {
        qr_svg,
        url,
        ip: chosen.to_string(),
        port,
        others: ips.iter().filter(|x| **x != chosen).map(|x| x.to_string()).collect(),
    })
}

/// Cierra el código QR (el servidor sigue abierto para los iPhone ya vinculados).
#[tauri::command]
pub fn link_qr_stop(state: State<LinkState>) {
    state.0.lock().unwrap().qr = None;
}
