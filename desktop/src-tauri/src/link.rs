// Conexión con el iPhone por código QR.
// La PC abre un servidor pequeño en la red local con una clave de un solo uso.
// El iPhone escanea el QR (que trae la dirección y la clave) y manda sus datos.

use serde::Serialize;
use std::io::Read;
use std::net::{IpAddr, Ipv4Addr};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};
use tauri::{AppHandle, Emitter, State};

const MAX_BODY: u64 = 60 * 1024 * 1024;
const LIFETIME: Duration = Duration::from_secs(15 * 60);

#[derive(Default)]
pub struct LinkState(pub Mutex<Option<Arc<AtomicBool>>>);

#[derive(Serialize)]
pub struct LinkInfo {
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

fn json_response(code: u16, body: &str) -> tiny_http::Response<std::io::Cursor<Vec<u8>>> {
    let header = tiny_http::Header::from_bytes(&b"Content-Type"[..], &b"application/json"[..]).unwrap();
    tiny_http::Response::from_string(body.to_string()).with_status_code(code).with_header(header)
}

#[tauri::command]
pub fn start_link(app: AppHandle, state: State<LinkState>, ip: Option<String>) -> Result<LinkInfo, String> {
    // Cierra una conexión anterior que siguiera abierta.
    if let Some(old) = state.0.lock().unwrap().take() {
        old.store(true, Ordering::SeqCst);
    }
    let ips = local_ips();
    let chosen = match ip.and_then(|s| s.parse::<Ipv4Addr>().ok()) {
        Some(v) if ips.contains(&v) => v,
        _ => *ips.first().ok_or("No encontré una red Wi-Fi o cable en esta PC")?,
    };
    let server = tiny_http::Server::http("0.0.0.0:47821")
        .or_else(|_| tiny_http::Server::http("0.0.0.0:0"))
        .map_err(|e| e.to_string())?;
    let port = server.server_addr().to_ip().map(|a| a.port()).ok_or("Sin puerto")?;
    let tok = token()?;
    let url = format!("cuota://pc?h={chosen}:{port}&t={tok}");
    let code = qrcode::QrCode::new(url.as_bytes()).map_err(|e| e.to_string())?;
    let qr_svg = code
        .render::<qrcode::render::svg::Color>()
        .min_dimensions(240, 240)
        .quiet_zone(true)
        .dark_color(qrcode::render::svg::Color("#000000"))
        .light_color(qrcode::render::svg::Color("#ffffff"))
        .build();

    let stop = Arc::new(AtomicBool::new(false));
    *state.0.lock().unwrap() = Some(stop.clone());
    let version = app.package_info().version.to_string();
    std::thread::spawn(move || {
        let started = Instant::now();
        while !stop.load(Ordering::SeqCst) && started.elapsed() < LIFETIME {
            let mut req = match server.recv_timeout(Duration::from_millis(400)) {
                Ok(Some(r)) => r,
                Ok(None) => continue,
                Err(_) => break,
            };
            let path = req.url().split('?').next().unwrap_or("").to_string();
            let given = req
                .headers()
                .iter()
                .find(|h| h.field.equiv("X-Cuota-Token"))
                .map(|h| h.value.as_str().to_string())
                .unwrap_or_default();
            match (req.method(), path.as_str()) {
                (tiny_http::Method::Get, "/ping") => {
                    let _ = req.respond(json_response(200, &format!("{{\"app\":\"Cuota PC\",\"version\":\"{version}\"}}")));
                }
                (tiny_http::Method::Post, "/sync") => {
                    if given != tok {
                        let _ = req.respond(json_response(403, "{\"ok\":false,\"message\":\"El código ya no es válido. Genera uno nuevo en la PC.\"}"));
                        continue;
                    }
                    let mut body = String::new();
                    let read = req.as_reader().take(MAX_BODY).read_to_string(&mut body);
                    let valid = read.is_ok()
                        && serde_json::from_str::<serde_json::Value>(&body)
                            .ok()
                            .and_then(|v| v.get("format").and_then(|f| f.as_str()).map(|f| f.starts_with("cuota-sync")))
                            .unwrap_or(false);
                    if !valid {
                        let _ = req.respond(json_response(400, "{\"ok\":false,\"message\":\"Los datos no llegaron completos. Intenta de nuevo.\"}"));
                        continue;
                    }
                    let _ = app.emit("pc-link-data", body);
                    let _ = req.respond(json_response(200, "{\"ok\":true,\"message\":\"La PC recibió tus datos.\"}"));
                    // La clave es de un solo uso.
                    break;
                }
                _ => {
                    let _ = req.respond(json_response(404, "{\"ok\":false}"));
                }
            }
        }
        let _ = app.emit("pc-link-closed", ());
    });

    Ok(LinkInfo {
        qr_svg,
        url,
        ip: chosen.to_string(),
        port,
        others: ips.iter().filter(|x| **x != chosen).map(|x| x.to_string()).collect(),
    })
}

#[tauri::command]
pub fn stop_link(state: State<LinkState>) {
    if let Some(old) = state.0.lock().unwrap().take() {
        old.store(true, Ordering::SeqCst);
    }
}
