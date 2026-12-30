// Google Calendar: inicio de sesión (OAuth para apps de escritorio con PKCE y redirección a
// 127.0.0.1) y llamadas a la API. La lógica de qué eventos mandar vive en ui/js/gcal.js.
//
// El identificador y el secreto del cliente de escritorio se incrustan al compilar
// (secretos de GitHub CUOTA_GOOGLE_DESKTOP_CLIENT_ID y CUOTA_GOOGLE_DESKTOP_CLIENT_SECRET).
// Google aclara que en apps instaladas ese «secreto» no se considera secreto.
// El token para renovar el acceso se guarda en google.json, en la carpeta de datos.

use serde::Serialize;
use sha2::{Digest, Sha256};
use std::fs;
use std::path::PathBuf;
use std::sync::Mutex;
use std::time::{Duration, Instant};

const CLIENT_ID: Option<&str> = option_env!("CUOTA_GOOGLE_DESKTOP_CLIENT_ID");
const CLIENT_SECRET: Option<&str> = option_env!("CUOTA_GOOGLE_DESKTOP_CLIENT_SECRET");
const SCOPES: &str = "https://www.googleapis.com/auth/calendar.app.created https://www.googleapis.com/auth/calendar.calendarlist.readonly openid email";
const TOKEN_FILE: &str = "google.json";

fn client() -> Option<(&'static str, &'static str)> {
    let id = CLIENT_ID?.trim();
    let secret = CLIENT_SECRET?.trim();
    if id.ends_with(".apps.googleusercontent.com") && !secret.is_empty() {
        Some((id, secret))
    } else {
        None
    }
}

#[derive(Default)]
pub struct GoogleState(Mutex<Option<(String, Instant)>>);

#[derive(Serialize)]
pub struct Status {
    configured: bool,
    connected: bool,
    email: Option<String>,
}

#[derive(Serialize)]
pub struct Reply {
    status: u16,
    body: String,
}

fn token_path(dir: &PathBuf) -> PathBuf {
    dir.join(TOKEN_FILE)
}

fn read_saved(dir: &PathBuf) -> Option<serde_json::Value> {
    let s = fs::read_to_string(token_path(dir)).ok()?;
    serde_json::from_str(&s).ok()
}

fn agent() -> ureq::Agent {
    let mut b = ureq::AgentBuilder::new();
    if let Ok(tls) = native_tls::TlsConnector::new() {
        b = b.tls_connector(std::sync::Arc::new(tls));
    }
    b.timeout_connect(Duration::from_secs(15))
        .timeout_read(Duration::from_secs(60))
        .user_agent("Cuota-PC")
        .try_proxy_from_env(true)
        .build()
}

fn b64url(bytes: &[u8]) -> String {
    const T: &[u8; 64] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_";
    let mut out = String::new();
    for c in bytes.chunks(3) {
        let n = (c[0] as u32) << 16 | (*c.get(1).unwrap_or(&0) as u32) << 8 | *c.get(2).unwrap_or(&0) as u32;
        out.push(T[(n >> 18 & 63) as usize] as char);
        out.push(T[(n >> 12 & 63) as usize] as char);
        if c.len() > 1 {
            out.push(T[(n >> 6 & 63) as usize] as char);
        }
        if c.len() > 2 {
            out.push(T[(n & 63) as usize] as char);
        }
    }
    out
}

fn b64url_decode(s: &str) -> Vec<u8> {
    let val = |c: u8| -> Option<u32> {
        Some(match c {
            b'A'..=b'Z' => c - b'A',
            b'a'..=b'z' => c - b'a' + 26,
            b'0'..=b'9' => c - b'0' + 52,
            b'-' | b'+' => 62,
            b'_' | b'/' => 63,
            _ => return None,
        } as u32)
    };
    let mut out = Vec::new();
    let (mut acc, mut bits) = (0u32, 0);
    for c in s.bytes() {
        let Some(v) = val(c) else { continue };
        acc = acc << 6 | v;
        bits += 6;
        if bits >= 8 {
            bits -= 8;
            out.push((acc >> bits & 0xff) as u8);
        }
    }
    out
}

fn random(n: usize) -> Result<String, String> {
    let mut b = vec![0u8; n];
    getrandom::getrandom(&mut b).map_err(|e| e.to_string())?;
    Ok(b64url(&b))
}

fn enc(s: &str) -> String {
    let mut out = String::new();
    for b in s.bytes() {
        match b {
            b'A'..=b'Z' | b'a'..=b'z' | b'0'..=b'9' | b'-' | b'.' | b'_' | b'~' => out.push(b as char),
            _ => out.push_str(&format!("%{b:02X}")),
        }
    }
    out
}

fn query_param(url: &str, name: &str) -> Option<String> {
    let q = url.split_once('?')?.1;
    for part in q.split('&') {
        let (k, v) = part.split_once('=').unwrap_or((part, ""));
        if k == name {
            // Decodifica %XX y +.
            let mut out = Vec::new();
            let b = v.as_bytes();
            let mut i = 0;
            while i < b.len() {
                if b[i] == b'%' && i + 2 < b.len() {
                    if let Ok(x) = u8::from_str_radix(&v[i + 1..i + 3], 16) {
                        out.push(x);
                        i += 3;
                        continue;
                    }
                }
                out.push(if b[i] == b'+' { b' ' } else { b[i] });
                i += 1;
            }
            return String::from_utf8(out).ok();
        }
    }
    None
}

fn token_call(form: &[(&str, &str)]) -> Result<serde_json::Value, String> {
    let body: Vec<String> = form.iter().map(|(k, v)| format!("{}={}", enc(k), enc(v))).collect();
    let r = agent()
        .post("https://oauth2.googleapis.com/token")
        .set("Content-Type", "application/x-www-form-urlencoded")
        .send_string(&body.join("&"));
    match r {
        Ok(resp) => serde_json::from_str(&resp.into_string().map_err(|e| e.to_string())?).map_err(|e| e.to_string()),
        Err(ureq::Error::Status(_, resp)) => {
            let v: serde_json::Value = serde_json::from_str(&resp.into_string().unwrap_or_default()).unwrap_or_default();
            let err = v["error"].as_str().unwrap_or("error").to_string();
            Err(if err == "invalid_grant" { "invalid_grant".into() } else { format!("Google no aceptó el inicio de sesión ({err}).") })
        }
        Err(e) => Err(format!("Sin conexión con Google ({e}).")),
    }
}

fn email_from(id_token: &str) -> Option<String> {
    let payload = id_token.split('.').nth(1)?;
    let v: serde_json::Value = serde_json::from_slice(&b64url_decode(payload)).ok()?;
    v["email"].as_str().map(String::from)
}

pub fn status(dir: &PathBuf) -> Status {
    let saved = read_saved(dir);
    Status {
        configured: client().is_some(),
        connected: saved.as_ref().and_then(|v| v["refresh_token"].as_str()).is_some(),
        email: saved.as_ref().and_then(|v| v["email"].as_str().map(String::from)),
    }
}

const PAGE_OK: &str = "<!doctype html><meta charset=utf-8><title>Cuota</title><body style=\"font-family:Segoe UI,sans-serif;background:#0E0E12;color:#fff;display:grid;place-items:center;height:100vh;margin:0\"><div style=\"text-align:center\"><h1>Listo</h1><p>Cuota ya está conectada a tu Google Calendar. Puedes cerrar esta pestaña y volver a Cuota.</p></div>";
const PAGE_FAIL: &str = "<!doctype html><meta charset=utf-8><title>Cuota</title><body style=\"font-family:Segoe UI,sans-serif;background:#0E0E12;color:#fff;display:grid;place-items:center;height:100vh;margin:0\"><div style=\"text-align:center\"><h1>No se conectó</h1><p>Vuelve a Cuota e inténtalo otra vez.</p></div>";

/// Abre el navegador en la página de Google y espera la respuesta en 127.0.0.1 (hasta 5 minutos).
pub fn connect(dir: &PathBuf, state: &GoogleState) -> Result<Option<String>, String> {
    let (id, secret) = client().ok_or("Esta versión de Cuota no trae la clave de Google todavía.")?;
    let server = tiny_http::Server::http("127.0.0.1:0").map_err(|e| e.to_string())?;
    let port = server.server_addr().to_ip().map(|a| a.port()).ok_or("No se pudo abrir el puerto local.")?;
    let redirect = format!("http://127.0.0.1:{port}");
    let verifier = random(48)?;
    let challenge = b64url(&Sha256::digest(verifier.as_bytes()));
    let st = random(16)?;
    let url = format!(
        "https://accounts.google.com/o/oauth2/v2/auth?client_id={}&redirect_uri={}&response_type=code&scope={}&code_challenge={}&code_challenge_method=S256&state={}&access_type=offline&prompt=consent",
        enc(id), enc(&redirect), enc(SCOPES), challenge, st
    );
    open::that(&url).map_err(|e| format!("No se pudo abrir el navegador ({e})."))?;

    let deadline = Instant::now() + Duration::from_secs(300);
    let code = loop {
        let left = deadline.saturating_duration_since(Instant::now());
        if left.is_zero() {
            return Err("Se acabó el tiempo para conectar con Google. Inténtalo otra vez.".into());
        }
        let Some(req) = server.recv_timeout(left).map_err(|e| e.to_string())? else { continue };
        let u = req.url().to_string();
        let html = tiny_http::Header::from_bytes(&b"Content-Type"[..], &b"text/html; charset=utf-8"[..]).unwrap();
        if query_param(&u, "state").as_deref() != Some(st.as_str()) {
            let _ = req.respond(tiny_http::Response::from_string("").with_status_code(404));
            continue;
        }
        if let Some(err) = query_param(&u, "error") {
            let _ = req.respond(tiny_http::Response::from_string(PAGE_FAIL).with_header(html));
            return Err(if err == "access_denied" { "No diste permiso a Cuota en Google.".into() } else { format!("Google respondió: {err}") });
        }
        match query_param(&u, "code") {
            Some(c) => {
                let _ = req.respond(tiny_http::Response::from_string(PAGE_OK).with_header(html));
                break c;
            }
            None => {
                let _ = req.respond(tiny_http::Response::from_string(PAGE_FAIL).with_header(html));
            }
        }
    };
    drop(server);
    let v = token_call(&[
        ("code", &code),
        ("client_id", id),
        ("client_secret", secret),
        ("redirect_uri", &redirect),
        ("grant_type", "authorization_code"),
        ("code_verifier", &verifier),
    ])?;
    let refresh = v["refresh_token"].as_str().ok_or("Google no dio acceso permanente. Quita a Cuota de tu cuenta de Google y vuelve a conectar.")?;
    let granted = v["scope"].as_str().unwrap_or("");
    if !granted.contains("calendar.app.created") {
        return Err("Falta el permiso para crear el calendario. Vuelve a conectar y marca todas las casillas.".into());
    }
    let email = v["id_token"].as_str().and_then(email_from);
    let saved = serde_json::json!({ "refresh_token": refresh, "email": email });
    fs::write(token_path(dir), saved.to_string()).map_err(|e| e.to_string())?;
    if let Some(t) = v["access_token"].as_str() {
        let secs = v["expires_in"].as_u64().unwrap_or(3000).saturating_sub(120);
        *state.0.lock().unwrap() = Some((t.to_string(), Instant::now() + Duration::from_secs(secs)));
    }
    Ok(email)
}

pub fn disconnect(dir: &PathBuf, state: &GoogleState) {
    if let Some(v) = read_saved(dir) {
        if let Some(t) = v["refresh_token"].as_str() {
            let _ = agent()
                .post("https://oauth2.googleapis.com/revoke")
                .set("Content-Type", "application/x-www-form-urlencoded")
                .send_string(&format!("token={}", enc(t)));
        }
    }
    let _ = fs::remove_file(token_path(dir));
    *state.0.lock().unwrap() = None;
}

fn access_token(dir: &PathBuf, state: &GoogleState, force: bool) -> Result<String, String> {
    if !force {
        if let Some((t, until)) = state.0.lock().unwrap().clone() {
            if Instant::now() < until {
                return Ok(t);
            }
        }
    }
    let (id, secret) = client().ok_or("Esta versión de Cuota no trae la clave de Google.")?;
    let saved = read_saved(dir).ok_or("Conecta tu cuenta de Google primero.")?;
    let refresh = saved["refresh_token"].as_str().ok_or("Conecta tu cuenta de Google primero.")?;
    let v = match token_call(&[("client_id", id), ("client_secret", secret), ("refresh_token", refresh), ("grant_type", "refresh_token")]) {
        Err(e) if e == "invalid_grant" => {
            let _ = fs::remove_file(token_path(dir));
            return Err("El permiso de Google venció o se quitó. Vuelve a conectar tu cuenta.".into());
        }
        r => r?,
    };
    let t = v["access_token"].as_str().ok_or("Google no dio acceso.")?.to_string();
    let secs = v["expires_in"].as_u64().unwrap_or(3000).saturating_sub(120);
    *state.0.lock().unwrap() = Some((t.clone(), Instant::now() + Duration::from_secs(secs)));
    Ok(t)
}

/// Llamada a la API de Google Calendar. Solo acepta direcciones de www.googleapis.com/calendar/v3.
pub fn request(dir: &PathBuf, state: &GoogleState, method: &str, url: &str, body: Option<String>) -> Result<Reply, String> {
    if !url.starts_with("https://www.googleapis.com/calendar/v3/") {
        return Err("Dirección no permitida.".into());
    }
    if !["GET", "POST", "PUT", "PATCH", "DELETE"].contains(&method) {
        return Err("Método no permitido.".into());
    }
    for attempt in 0..2 {
        let token = access_token(dir, state, attempt > 0)?;
        let req = agent().request(method, url).set("Authorization", &format!("Bearer {token}"));
        let res = match &body {
            Some(b) => req.set("Content-Type", "application/json").send_string(b),
            None => req.call(),
        };
        let (status, resp) = match res {
            Ok(r) => (r.status(), r),
            Err(ureq::Error::Status(code, r)) => (code, r),
            Err(e) => return Err(format!("Sin conexión con Google ({e}).")),
        };
        if status == 401 && attempt == 0 {
            continue;
        }
        let text = resp.into_string().unwrap_or_default();
        return Ok(Reply { status, body: text });
    }
    Err("Google no aceptó el acceso.".into())
}
