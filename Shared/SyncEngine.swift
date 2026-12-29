import Foundation
import CryptoKit

// MARK: - Sincronización automática con Cuota para PC
//
// Cada gasto, encargo, lista de precios y stock de cuadros es un «registro» con una clave
// (s:<id>, j:<id>, m:prices, m:frames). Cada equipo guarda, por registro, una huella de su
// contenido y la fecha de su último cambio, más los registros borrados con su fecha.
// Al sincronizar gana, por registro, la versión con la fecha más reciente. En un empate
// exacto gana la de la PC, así los dos terminan iguales. La misma regla vive en la PC
// (desktop/ui/js/sync.js).

struct SyncLedger: Codable {
    struct Entry: Codable {
        var h: String
        var at: Date
    }
    var entries: [String: Entry] = [:]
    var tombs: [String: Date] = [:]
    var initialized = false
    /// Hay cambios hechos aquí que la PC todavía no recibe.
    var dirty = false
    var lastRev: String? = nil
    var lastSync: Date? = nil
}

struct SyncChanges {
    var subs = 0
    var jobs = 0
    var other = 0
    var total: Int { subs + jobs + other }

    var summary: String {
        var parts: [String] = []
        if subs > 0 { parts.append(subs == 1 ? "1 gasto" : "\(subs) gastos") }
        if jobs > 0 { parts.append(jobs == 1 ? "1 pedido" : "\(jobs) pedidos") }
        if parts.isEmpty && other > 0 { parts.append("precios del Estudio") }
        return parts.joined(separator: " y ")
    }
}

enum SyncEngine {
    static let format = "cuota-sync-2"
    /// Fecha de los registros que ya existían al estrenar la sincronización: 2000-01-01 00:00:02 UTC.
    /// La PC usa un segundo antes, así en la primera vez gana lo del iPhone.
    static let epoch = Date(timeIntervalSince1970: 946_684_802)
    static let tombDays: TimeInterval = 120

    // MARK: Fechas con milisegundos

    private static let wireFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    private static let plainFormatter = ISO8601DateFormatter()

    static func wire(_ date: Date) -> String { wireFormatter.string(from: date) }
    static func parse(_ text: String) -> Date? { wireFormatter.date(from: text) ?? plainFormatter.date(from: text) }
    static func ms(_ date: Date) -> Int64 { Int64((date.timeIntervalSince1970 * 1000).rounded()) }
    static func stamp(_ date: Date) -> Date { Date(timeIntervalSince1970: Double(ms(date)) / 1000) }

    // MARK: Registros

    static func records(_ d: AppData) -> [String: Data] {
        let enc = SharedStore.encoder()
        var out: [String: Data] = [:]
        for s in d.subscriptions { if let raw = try? enc.encode(s) { out["s:" + s.id.uuidString] = raw } }
        for j in d.studio.jobs { if let raw = try? enc.encode(j) { out["j:" + j.id.uuidString] = raw } }
        if let raw = try? enc.encode(d.studio.prices) { out["m:prices"] = raw }
        if let raw = try? enc.encode(d.studio.frames) { out["m:frames"] = raw }
        return out
    }

    static func hash(_ data: Data) -> String {
        SHA256.hash(data: data).prefix(12).map { String(format: "%02x", $0) }.joined()
    }

    /// Revisa qué registros cambiaron desde la última vez y les pone la fecha de ahora.
    /// Devuelve cuántos cambiaron (incluye los borrados).
    @discardableResult
    static func refresh(_ d: AppData, ledger: inout SyncLedger, now: Date = Date()) -> Int {
        let first = !ledger.initialized
        let at = stamp(now)
        var changed = 0
        let recs = records(d)
        for (k, raw) in recs {
            let h = hash(raw)
            if var e = ledger.entries[k] {
                if e.h != h {
                    e.h = h
                    e.at = at
                    ledger.entries[k] = e
                    changed += 1
                }
            } else {
                ledger.entries[k] = SyncLedger.Entry(h: h, at: first ? epoch : at)
                ledger.tombs[k] = nil
                if !first { changed += 1 }
            }
        }
        for k in Array(ledger.entries.keys) where recs[k] == nil {
            ledger.entries[k] = nil
            ledger.tombs[k] = at
            changed += 1
        }
        let limit = now.addingTimeInterval(-tombDays * 86_400)
        ledger.tombs = ledger.tombs.filter { $0.value >= limit }
        ledger.initialized = true
        if changed > 0 { ledger.dirty = true }
        return changed
    }

    /// Todo lo de este iPhone, listo para mandarlo a la PC.
    static func payload(_ d: AppData, ledger: SyncLedger) -> [[String: Any]] {
        var out: [[String: Any]] = []
        for (k, raw) in records(d) {
            guard let obj = try? JSONSerialization.jsonObject(with: raw, options: [.fragmentsAllowed]) else { continue }
            out.append(["id": k, "at": wire(ledger.entries[k]?.at ?? epoch), "data": obj])
        }
        for (k, at) in ledger.tombs {
            out.append(["id": k, "at": wire(at), "deleted": true])
        }
        return out
    }

    /// Aplica lo que mandó la PC. Llamar después de `refresh` para no perder cambios de aquí.
    /// Devuelve cuántos registros cambiaron de verdad.
    static func apply(_ items: [[String: Any]], to d: inout AppData, ledger: inout SyncLedger) -> SyncChanges {
        let dec = SharedStore.decoder()
        let enc = SharedStore.encoder()
        var res = SyncChanges()
        for it in items {
            guard let k = it["id"] as? String, k.count > 2,
                  let atText = it["at"] as? String, let at = parse(atText) else { continue }
            let kind = String(k.prefix(2))
            let id = String(k.dropFirst(2)).uppercased()
            guard kind == "s:" || kind == "j:" || kind == "m:" else { continue }
            // Gana la fecha más reciente; en un empate exacto, la de la PC.
            if let local = ledger.entries[k]?.at ?? ledger.tombs[k], ms(at) < ms(local) { continue }

            if (it["deleted"] as? Bool) == true {
                var removed = false
                if kind == "s:", let i = d.subscriptions.firstIndex(where: { $0.id.uuidString == id }) {
                    d.subscriptions.remove(at: i)
                    removed = true
                } else if kind == "j:", let i = d.studio.jobs.firstIndex(where: { $0.id.uuidString == id }) {
                    d.studio.jobs.remove(at: i)
                    removed = true
                }
                ledger.entries[k] = nil
                ledger.tombs[k] = at
                if removed {
                    if kind == "s:" { res.subs += 1 } else { res.jobs += 1 }
                }
                continue
            }

            guard let obj = it["data"],
                  let raw = try? JSONSerialization.data(withJSONObject: obj, options: [.fragmentsAllowed]) else { continue }
            let oldHash = ledger.entries[k]?.h
            var newRaw: Data? = nil
            if kind == "s:" {
                guard let s = try? dec.decode(Subscription.self, from: raw), s.id.uuidString == id else { continue }
                if let i = d.subscriptions.firstIndex(where: { $0.id == s.id }) {
                    d.subscriptions[i] = s
                } else {
                    d.subscriptions.append(s)
                }
                newRaw = try? enc.encode(s)
            } else if kind == "j:" {
                guard let j = try? dec.decode(StudioJob.self, from: raw), j.id.uuidString == id else { continue }
                if let i = d.studio.jobs.firstIndex(where: { $0.id == j.id }) {
                    d.studio.jobs[i] = j
                } else {
                    d.studio.jobs.append(j)
                }
                newRaw = try? enc.encode(j)
            } else if k == "m:prices" {
                guard let p = try? dec.decode(StudioPrices.self, from: raw) else { continue }
                d.studio.prices = p
                newRaw = try? enc.encode(p)
            } else if k == "m:frames" {
                guard let f = try? dec.decode([StudioFrame].self, from: raw) else { continue }
                d.studio.frames = f
                newRaw = try? enc.encode(f)
            }
            guard let fresh = newRaw else { continue }
            let h = hash(fresh)
            ledger.entries[k] = SyncLedger.Entry(h: h, at: at)
            ledger.tombs[k] = nil
            if h != oldHash {
                switch kind {
                case "s:": res.subs += 1
                case "j:": res.jobs += 1
                default: res.other += 1
                }
            }
        }
        return res
    }
}
