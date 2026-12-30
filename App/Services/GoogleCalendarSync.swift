import Foundation

/// Manda los cobros y los encargos al calendario «Cuota» de Google y los mantiene al día.
/// Ver Shared/GoogleEvents.swift: identificadores fijos + fecha de cambio para no duplicar
/// ni reescribir lo que la PC ya mandó.
@MainActor
final class GoogleCalendarSync: ObservableObject {
    static let shared = GoogleCalendarSync()

    enum Phase: Equatable { case idle, working, ok, failed(String) }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var lastSync: Date? = UserDefaults.standard.object(forKey: "cuota.google.lastSync") as? Date
    @Published private(set) var lastCount = 0

    private let api = "https://www.googleapis.com/calendar/v3"
    private let calendarKey = "cuota.google.calendarID"
    private let doneKey = "cuota.google.done"
    private var running = false
    private var again = false
    private var pending: Task<Void, Never>? = nil

    var calendarID: String? {
        get { UserDefaults.standard.string(forKey: calendarKey) }
        set { UserDefaults.standard.set(newValue, forKey: calendarKey) }
    }

    /// Lo que este iPhone ya dejó al día en Google: registro → "at|formato|día".
    private var done: [String: String] {
        get { (UserDefaults.standard.dictionary(forKey: doneKey) as? [String: String]) ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: doneKey) }
    }

    func forget() {
        calendarID = nil
        done = [:]
        lastSync = nil
        UserDefaults.standard.removeObject(forKey: "cuota.google.lastSync")
        phase = .idle
    }

    /// Lo llama la app al guardar o al recibir cambios: espera un momento y sincroniza.
    func schedule(_ delay: Double = 2) {
        guard GoogleAuth.shared.isConnected else { return }
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard !Task.isCancelled else { return }
            await self?.syncNow()
        }
    }

    // MARK: Llamadas a Google

    struct HTTPError: Error { let status: Int; let message: String }

    private func call(_ method: String, _ path: String, query: [String: String] = [:], body: [String: Any]? = nil,
                      retried: Bool = false) async throws -> [String: Any] {
        var c = URLComponents(string: api + path)!
        if !query.isEmpty { c.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) } }
        var req = URLRequest(url: c.url!)
        req.httpMethod = method
        req.setValue("Bearer \(try await GoogleAuth.shared.token(forceRefresh: retried))", forHTTPHeaderField: "Authorization")
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, resp) = try await URLSession.shared.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 && !retried { return try await call(method, path, query: query, body: body, retried: true) }
        let json = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        guard (200..<300).contains(status) else {
            let msg = ((json["error"] as? [String: Any])?["message"] as? String) ?? "Error \(status)"
            throw HTTPError(status: status, message: msg)
        }
        return json
    }

    private static func path(_ s: String) -> String {
        s.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-._~"))) ?? s
    }

    /// Busca el calendario «Cuota» que creó la app (en este o en el otro equipo) o lo crea.
    private func ensureCalendar() async throws -> String {
        if let id = calendarID {
            do {
                _ = try await call("GET", "/calendars/\(Self.path(id))")
                return id
            } catch let e as HTTPError where e.status == 404 || e.status == 403 {
                calendarID = nil
                done = [:]
            }
        }
        var found: [String] = []
        var pageToken: String? = nil
        repeat {
            var q = ["maxResults": "250", "minAccessRole": "owner"]
            if let pageToken { q["pageToken"] = pageToken }
            let json = try await call("GET", "/users/me/calendarList", query: q)
            for it in json["items"] as? [[String: Any]] ?? [] {
                if (it["summary"] as? String) == GoogleEvents.calendarName,
                   (it["description"] as? String ?? "").contains(GoogleEvents.calendarMarker),
                   let id = it["id"] as? String { found.append(id) }
            }
            pageToken = json["nextPageToken"] as? String
        } while pageToken != nil
        // Si por algo hay dos, los dos equipos eligen el mismo.
        if let id = found.sorted().first {
            calendarID = id
            return id
        }
        let created = try await call("POST", "/calendars", body: [
            "summary": GoogleEvents.calendarName,
            "description": "Pagos y encargos de la app Cuota. No cambies esta descripción (\(GoogleEvents.calendarMarker)).",
            "timeZone": TimeZone.current.identifier
        ])
        guard let id = created["id"] as? String else { throw HTTPError(status: 0, message: "Google no creó el calendario.") }
        calendarID = id
        return id
    }

    private struct Remote {
        let id: String
        let rec: String
        let at: Int64
        let v: Int
        let day: String?
    }

    private func listEvents(_ cal: String) async throws -> [Remote] {
        var out: [Remote] = []
        var pageToken: String? = nil
        repeat {
            var q = ["maxResults": "2500", "privateExtendedProperty": "cuota=1",
                     "fields": "items(id,start,extendedProperties),nextPageToken"]
            if let pageToken { q["pageToken"] = pageToken }
            let json = try await call("GET", "/calendars/\(Self.path(cal))/events", query: q)
            for it in json["items"] as? [[String: Any]] ?? [] {
                guard let id = it["id"] as? String,
                      let p = (it["extendedProperties"] as? [String: Any])?["private"] as? [String: Any],
                      let rec = p["rec"] as? String else { continue }
                let start = it["start"] as? [String: Any]
                let day = (start?["date"] as? String) ?? (start?["dateTime"] as? String).map { String($0.prefix(10)) }
                out.append(Remote(id: id, rec: rec, at: Int64(p["at"] as? String ?? "") ?? 0,
                                  v: Int(p["v"] as? String ?? "") ?? 0, day: day))
            }
            pageToken = json["nextPageToken"] as? String
        } while pageToken != nil
        return out
    }

    /// Crea el evento con su identificador fijo; si ya existe (lo mandó el otro equipo o se había borrado), lo reemplaza.
    private func upsert(_ cal: String, _ event: [String: Any]) async throws {
        guard let id = event["id"] as? String else { return }
        do {
            _ = try await call("POST", "/calendars/\(Self.path(cal))/events", body: event)
        } catch let e as HTTPError where e.status == 409 {
            _ = try await call("PUT", "/calendars/\(Self.path(cal))/events/\(id)", body: event)
        }
    }

    private func delete(_ cal: String, _ id: String) async throws {
        do {
            _ = try await call("DELETE", "/calendars/\(Self.path(cal))/events/\(id)")
        } catch let e as HTTPError where e.status == 404 || e.status == 410 {
            // Ya no estaba.
        }
    }

    // MARK: Sincronizar

    func syncNow(full: Bool = false) async {
        guard GoogleAuth.shared.isConnected else { return }
        if running { again = true; return }
        running = true
        defer {
            running = false
            if again {
                again = false
                Task { await self.syncNow() }
            }
        }
        if full { done = [:] }
        let data = AppStore.shared.data
        let ledger = PCSync.shared.stamps(for: data)
        let cal = Billing.cal
        let now = Date()
        let today = GoogleEvents.compactDay(now, calendar: cal)
        let fmt = GoogleEvents.format
        func at(_ rec: String) -> Date { ledger.entries[rec]?.at ?? SyncEngine.epoch }
        func ms(_ rec: String) -> Int64 { SyncEngine.ms(at(rec)) }

        var doneMap = done
        var todo: [String: String] = [:]   // registro → marca que quedará en `done`
        for j in data.studio.jobs {
            let rec = GoogleEvents.jobRecord(j.id)
            let mark = "\(ms(rec))|\(fmt)"
            if doneMap[rec] != mark { todo[rec] = mark }
        }
        for s in data.subscriptions {
            let rec = GoogleEvents.subRecord(s.id)
            let mark = "\(ms(rec))|\(fmt)|\(today)"
            if doneMap[rec] != mark { todo[rec] = mark }
        }
        for (rec, tomb) in ledger.tombs where rec.hasPrefix("j:") || rec.hasPrefix("s:") {
            let mark = "x|\(SyncEngine.ms(tomb))"
            if doneMap[rec] != mark { todo[rec] = mark }
        }
        guard !todo.isEmpty else { return }

        phase = .working
        var written = 0
        do {
            let calID = try await ensureCalendar()
            let remote = try await listEvents(calID)
            let byID = Dictionary(remote.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            let byRec = Dictionary(grouping: remote, by: \.rec)

            /// ¿Este equipo tiene algo más nuevo que lo que hay en Google?
            func newer(_ r: Remote?, _ local: Int64) -> Bool {
                guard let r else { return true }
                return local > r.at || (local == r.at && fmt > r.v)
            }

            for j in data.studio.jobs {
                let rec = GoogleEvents.jobRecord(j.id)
                guard let mark = todo[rec] else { continue }
                let local = ms(rec)
                if newer(byID[GoogleEvents.jobEventID(j.id)], local) {
                    try await upsert(calID, GoogleEvents.jobEvent(j, at: at(rec), calendar: cal))
                    written += 1
                }
                doneMap[rec] = mark
            }

            let todayStart = cal.startOfDay(for: now)
            for s in data.subscriptions {
                let rec = GoogleEvents.subRecord(s.id)
                guard let mark = todo[rec] else { continue }
                let local = ms(rec)
                let dates = GoogleEvents.chargeDates(s, now: now)
                var keep = Set<String>()
                for d in dates {
                    let id = GoogleEvents.chargeEventID(s.id, day: d, calendar: cal)
                    keep.insert(id)
                    if newer(byID[id], local) {
                        try await upsert(calID, GoogleEvents.chargeEvent(s, on: d, at: at(rec)))
                        written += 1
                    }
                }
                // Cobros futuros que ya no tocan (cambió la fecha, se pausó o se canceló).
                let todayISO = GoogleEvents.isoDay(todayStart, calendar: cal)
                for r in byRec[rec] ?? [] where !keep.contains(r.id) && r.at <= local && (r.day ?? "") >= todayISO {
                    try await delete(calID, r.id)
                    written += 1
                }
                doneMap[rec] = mark
            }

            for (rec, tomb) in ledger.tombs {
                guard let mark = todo[rec] else { continue }
                let t = SyncEngine.ms(tomb)
                for r in byRec[rec] ?? [] where r.at <= t {
                    try await delete(calID, r.id)
                    written += 1
                }
                doneMap[rec] = mark
            }

            // Lo que ya no existe aquí ni como borrado se olvida.
            let live = Set(data.studio.jobs.map { GoogleEvents.jobRecord($0.id) } + data.subscriptions.map { GoogleEvents.subRecord($0.id) })
            doneMap = doneMap.filter { live.contains($0.key) || ledger.tombs[$0.key] != nil }
            done = doneMap
            lastCount = written
            lastSync = Date()
            UserDefaults.standard.set(lastSync, forKey: "cuota.google.lastSync")
            phase = .ok
        } catch let e as HTTPError {
            done = doneMap
            phase = .failed(e.status == 403 ? "Google no dejó escribir (\(e.message)). Se reintenta en un rato." : e.message)
        } catch {
            done = doneMap
            phase = .failed(error.localizedDescription)
        }
    }
}
