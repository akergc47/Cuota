import Foundation

/// Servicio del catálogo. Los íconos son iniciales sobre el color de cada marca
/// (no se incluyen logotipos de terceros). Puedes poner tu propia imagen en cada suscripción.
struct CatalogItem: Identifiable, Hashable {
    let id: String
    let name: String
    let category: SubCategory
    let colorHex: String
    let url: String
    var kind: SubKind = .subscription
    var symbol: String = ""
    var aliases: [String] = []
    var isVariable: Bool = false
    var cycle: CyclePreset = .monthly

    func makeSubscription(currency: String) -> Subscription {
        var s = Subscription(name: name, amount: 0, currency: currency, firstChargeDate: Date())
        s.catalogID = id
        s.category = category
        s.colorHex = colorHex
        s.url = url
        s.kind = kind
        s.iconSymbol = symbol
        s.isVariable = isVariable
        if let uc = cycle.unitAndCount {
            s.cycleUnit = uc.0
            s.cycleCount = uc.1
        }
        if kind == .bill { s.autoPay = false }
        return s
    }

    /// Todos los textos con los que se puede reconocer (búsqueda e importación de capturas).
    var searchTerms: [String] { [name] + aliases }
}

enum Catalog {
    static let items: [CatalogItem] = [
        // Streaming
        CatalogItem(id: "netflix", name: "Netflix", category: .streaming, colorHex: "#E50914", url: "https://www.netflix.com"),
        CatalogItem(id: "disney", name: "Disney+", category: .streaming, colorHex: "#113CCF", url: "https://www.disneyplus.com", aliases: ["Disney Plus"]),
        CatalogItem(id: "max", name: "Max", category: .streaming, colorHex: "#002BE7", url: "https://www.max.com", aliases: ["HBO Max", "HBO"]),
        CatalogItem(id: "prime", name: "Prime Video", category: .streaming, colorHex: "#00A8E1", url: "https://www.primevideo.com", aliases: ["Amazon Prime", "Prime"]),
        CatalogItem(id: "appletv", name: "Apple TV+", category: .streaming, colorHex: "#1C1C1E", url: "https://tv.apple.com", aliases: ["Apple TV"]),
        CatalogItem(id: "paramount", name: "Paramount+", category: .streaming, colorHex: "#0064FF", url: "https://www.paramountplus.com", aliases: ["Paramount Plus"]),
        CatalogItem(id: "vix", name: "ViX Premium", category: .streaming, colorHex: "#FF5A00", url: "https://vix.com", aliases: ["ViX"]),
        CatalogItem(id: "crunchyroll", name: "Crunchyroll", category: .streaming, colorHex: "#F47521", url: "https://www.crunchyroll.com"),
        CatalogItem(id: "youtube", name: "YouTube Premium", category: .streaming, colorHex: "#FF0033", url: "https://www.youtube.com/premium", aliases: ["YouTube"]),
        CatalogItem(id: "mubi", name: "MUBI", category: .streaming, colorHex: "#001489", url: "https://mubi.com"),
        CatalogItem(id: "pluto", name: "Universal+", category: .streaming, colorHex: "#2D2D2D", url: "https://www.universalplus.com"),
        CatalogItem(id: "starz", name: "Lionsgate+", category: .streaming, colorHex: "#111111", url: "https://www.lionsgateplus.com"),
        CatalogItem(id: "dazn", name: "DAZN", category: .streaming, colorHex: "#0C161C", url: "https://www.dazn.com"),
        CatalogItem(id: "fubo", name: "Fubo", category: .streaming, colorHex: "#E5202E", url: "https://www.fubo.tv"),
        CatalogItem(id: "twitch", name: "Twitch Turbo", category: .streaming, colorHex: "#9146FF", url: "https://www.twitch.tv", aliases: ["Twitch"]),

        // Música y audio
        CatalogItem(id: "spotify", name: "Spotify", category: .music, colorHex: "#1DB954", url: "https://www.spotify.com"),
        CatalogItem(id: "applemusic", name: "Apple Music", category: .music, colorHex: "#FA243C", url: "https://music.apple.com"),
        CatalogItem(id: "ytmusic", name: "YouTube Music", category: .music, colorHex: "#FF0000", url: "https://music.youtube.com"),
        CatalogItem(id: "amazonmusic", name: "Amazon Music", category: .music, colorHex: "#25D1DA", url: "https://music.amazon.com"),
        CatalogItem(id: "deezer", name: "Deezer", category: .music, colorHex: "#A238FF", url: "https://www.deezer.com"),
        CatalogItem(id: "tidal", name: "TIDAL", category: .music, colorHex: "#000000", url: "https://tidal.com"),
        CatalogItem(id: "audible", name: "Audible", category: .music, colorHex: "#F8991C", url: "https://www.audible.com"),
        CatalogItem(id: "soundcloud", name: "SoundCloud Go", category: .music, colorHex: "#FF5500", url: "https://soundcloud.com", aliases: ["SoundCloud"]),

        // Paquetes Apple / Google / Microsoft
        CatalogItem(id: "appleone", name: "Apple One", category: .cloud, colorHex: "#3A3A3C", url: "https://www.apple.com/apple-one/"),
        CatalogItem(id: "icloud", name: "iCloud+", category: .cloud, colorHex: "#3693F3", url: "https://www.icloud.com", aliases: ["iCloud"]),
        CatalogItem(id: "applearcade", name: "Apple Arcade", category: .gaming, colorHex: "#FF2D55", url: "https://www.apple.com/apple-arcade/"),
        CatalogItem(id: "applenews", name: "Apple News+", category: .news, colorHex: "#FA3E4E", url: "https://www.apple.com/apple-news/"),
        CatalogItem(id: "fitnessplus", name: "Apple Fitness+", category: .fitness, colorHex: "#A6FF00", url: "https://www.apple.com/apple-fitness-plus/"),
        CatalogItem(id: "applecare", name: "AppleCare+", category: .insurance, colorHex: "#8E8E93", url: "https://www.apple.com/support/products/"),
        CatalogItem(id: "googleone", name: "Google One", category: .cloud, colorHex: "#4285F4", url: "https://one.google.com", aliases: ["Google Drive"]),
        CatalogItem(id: "m365", name: "Microsoft 365", category: .software, colorHex: "#D83B01", url: "https://www.microsoft.com/microsoft-365", aliases: ["Office 365", "Office"]),
        CatalogItem(id: "dropbox", name: "Dropbox", category: .cloud, colorHex: "#0061FF", url: "https://www.dropbox.com"),

        // IA
        CatalogItem(id: "chatgpt", name: "ChatGPT Plus", category: .ai, colorHex: "#10A37F", url: "https://chatgpt.com", aliases: ["ChatGPT", "OpenAI"]),
        CatalogItem(id: "claude", name: "Claude Pro", category: .ai, colorHex: "#D97757", url: "https://claude.ai", aliases: ["Claude", "Anthropic"]),
        CatalogItem(id: "gemini", name: "Google AI Pro", category: .ai, colorHex: "#4E82EE", url: "https://gemini.google.com", aliases: ["Gemini Advanced", "Gemini"]),
        CatalogItem(id: "copilot", name: "Copilot Pro", category: .ai, colorHex: "#0078D4", url: "https://copilot.microsoft.com", aliases: ["Copilot"]),
        CatalogItem(id: "midjourney", name: "Midjourney", category: .ai, colorHex: "#0B0B0F", url: "https://www.midjourney.com"),
        CatalogItem(id: "perplexity", name: "Perplexity Pro", category: .ai, colorHex: "#20808D", url: "https://www.perplexity.ai", aliases: ["Perplexity"]),

        // Software y creatividad
        CatalogItem(id: "adobe", name: "Adobe Creative Cloud", category: .software, colorHex: "#DA1F26", url: "https://www.adobe.com", aliases: ["Adobe", "Creative Cloud"]),
        CatalogItem(id: "procreate", name: "Procreate Dreams", category: .software, colorHex: "#1B1B1F", url: "https://procreate.com"),
        CatalogItem(id: "canva", name: "Canva Pro", category: .software, colorHex: "#00C4CC", url: "https://www.canva.com", aliases: ["Canva"]),
        CatalogItem(id: "notion", name: "Notion", category: .software, colorHex: "#191919", url: "https://www.notion.so"),
        CatalogItem(id: "capcut", name: "CapCut Pro", category: .software, colorHex: "#000000", url: "https://www.capcut.com", aliases: ["CapCut"]),
        CatalogItem(id: "lightroom", name: "Lightroom", category: .software, colorHex: "#31A8FF", url: "https://lightroom.adobe.com"),
        CatalogItem(id: "github", name: "GitHub", category: .software, colorHex: "#24292F", url: "https://github.com", aliases: ["GitHub Copilot"]),
        CatalogItem(id: "1password", name: "1Password", category: .software, colorHex: "#0572EC", url: "https://1password.com"),
        CatalogItem(id: "nordvpn", name: "NordVPN", category: .software, colorHex: "#4687FF", url: "https://nordvpn.com"),
        CatalogItem(id: "expressvpn", name: "ExpressVPN", category: .software, colorHex: "#DA3940", url: "https://www.expressvpn.com"),

        // Videojuegos
        CatalogItem(id: "gamepass", name: "Xbox Game Pass", category: .gaming, colorHex: "#107C10", url: "https://www.xbox.com/xbox-game-pass", aliases: ["Game Pass", "Xbox"]),
        CatalogItem(id: "psplus", name: "PlayStation Plus", category: .gaming, colorHex: "#00439C", url: "https://www.playstation.com/ps-plus/", aliases: ["PS Plus", "PlayStation"]),
        CatalogItem(id: "nso", name: "Nintendo Switch Online", category: .gaming, colorHex: "#E60012", url: "https://www.nintendo.com/switch/online/", aliases: ["Nintendo"]),
        CatalogItem(id: "geforcenow", name: "GeForce NOW", category: .gaming, colorHex: "#76B900", url: "https://www.nvidia.com/geforce-now/"),
        CatalogItem(id: "eaplay", name: "EA Play", category: .gaming, colorHex: "#FF4747", url: "https://www.ea.com/ea-play"),
        CatalogItem(id: "ubisoft", name: "Ubisoft+", category: .gaming, colorHex: "#0070FF", url: "https://www.ubisoft.com"),
        CatalogItem(id: "discord", name: "Discord Nitro", category: .gaming, colorHex: "#5865F2", url: "https://discord.com", aliases: ["Nitro", "Discord"]),

        // Noticias y lectura
        CatalogItem(id: "kindle", name: "Kindle Unlimited", category: .news, colorHex: "#FF9900", url: "https://www.amazon.com/kindle-dbs/hz/subscribe/ku"),
        CatalogItem(id: "medium", name: "Medium", category: .news, colorHex: "#000000", url: "https://medium.com"),
        CatalogItem(id: "nyt", name: "The New York Times", category: .news, colorHex: "#121212", url: "https://www.nytimes.com", aliases: ["NYTimes"]),
        CatalogItem(id: "xpremium", name: "X Premium", category: .news, colorHex: "#000000", url: "https://x.com", aliases: ["Twitter Blue"]),

        // Educación
        CatalogItem(id: "duolingo", name: "Duolingo Super", category: .education, colorHex: "#58CC02", url: "https://www.duolingo.com", aliases: ["Duolingo", "Super Duolingo"]),
        CatalogItem(id: "platzi", name: "Platzi", category: .education, colorHex: "#98CA3F", url: "https://platzi.com"),
        CatalogItem(id: "coursera", name: "Coursera Plus", category: .education, colorHex: "#0056D2", url: "https://www.coursera.org", aliases: ["Coursera"]),
        CatalogItem(id: "domestika", name: "Domestika", category: .education, colorHex: "#E0115F", url: "https://www.domestika.org"),
        CatalogItem(id: "linkedin", name: "LinkedIn Premium", category: .education, colorHex: "#0A66C2", url: "https://www.linkedin.com/premium", aliases: ["LinkedIn"]),

        // Gimnasio y salud
        CatalogItem(id: "smartfit", name: "Smart Fit", category: .fitness, colorHex: "#FFC800", url: "https://www.smartfit.com.mx"),
        CatalogItem(id: "sportsworld", name: "Sports World", category: .fitness, colorHex: "#E30613", url: "https://www.sportsworld.com.mx"),
        CatalogItem(id: "anytime", name: "Anytime Fitness", category: .fitness, colorHex: "#5E2A84", url: "https://www.anytimefitness.com"),
        CatalogItem(id: "strava", name: "Strava", category: .fitness, colorHex: "#FC4C02", url: "https://www.strava.com"),
        CatalogItem(id: "calm", name: "Calm", category: .health, colorHex: "#2E7CF6", url: "https://www.calm.com"),
        CatalogItem(id: "headspace", name: "Headspace", category: .health, colorHex: "#F47D31", url: "https://www.headspace.com"),

        // Compras, comida y transporte
        CatalogItem(id: "meli", name: "Meli+", category: .shopping, colorHex: "#FFE600", url: "https://www.mercadolibre.com.mx", aliases: ["Mercado Libre", "Nivel 6"]),
        CatalogItem(id: "amazonprime", name: "Amazon Prime", category: .shopping, colorHex: "#232F3E", url: "https://www.amazon.com.mx/prime"),
        CatalogItem(id: "costco", name: "Costco", category: .shopping, colorHex: "#E31837", url: "https://www.costco.com.mx", cycle: .yearly),
        CatalogItem(id: "sams", name: "Sam's Club", category: .shopping, colorHex: "#0067A0", url: "https://www.sams.com.mx", cycle: .yearly),
        CatalogItem(id: "walmartpass", name: "Walmart Pass", category: .shopping, colorHex: "#0071DC", url: "https://www.walmart.com.mx"),
        CatalogItem(id: "rappi", name: "Rappi Pro", category: .food, colorHex: "#FF441F", url: "https://www.rappi.com.mx", aliases: ["Rappi"]),
        CatalogItem(id: "uberone", name: "Uber One", category: .transport, colorHex: "#000000", url: "https://www.uber.com", aliases: ["Uber Eats", "Uber"]),
        CatalogItem(id: "didi", name: "DiDi Club", category: .food, colorHex: "#FC4C02", url: "https://www.didiglobal.com", aliases: ["DiDi"]),
        CatalogItem(id: "televia", name: "TeleVía / IAVE", category: .transport, colorHex: "#00843D", url: "https://www.televia.com.mx", symbol: "car.fill", aliases: ["TeleVia", "IAVE", "PASE"]),

        // Telefonía e internet
        CatalogItem(id: "telcel", name: "Telcel", category: .phone, colorHex: "#00377B", url: "https://www.telcel.com", kind: .bill),
        CatalogItem(id: "att", name: "AT&T", category: .phone, colorHex: "#00A8E0", url: "https://www.att.com.mx", kind: .bill, aliases: ["ATT"]),
        CatalogItem(id: "movistar", name: "Movistar", category: .phone, colorHex: "#019DF4", url: "https://www.movistar.com.mx", kind: .bill),
        CatalogItem(id: "telmex", name: "Telmex Infinitum", category: .phone, colorHex: "#0033A0", url: "https://telmex.com", kind: .bill, aliases: ["Telmex", "Infinitum"]),
        CatalogItem(id: "totalplay", name: "Totalplay", category: .phone, colorHex: "#00B140", url: "https://www.totalplay.com.mx", kind: .bill),
        CatalogItem(id: "izzi", name: "izzi", category: .phone, colorHex: "#00B2E3", url: "https://www.izzi.mx", kind: .bill),
        CatalogItem(id: "megacable", name: "Megacable", category: .phone, colorHex: "#E2001A", url: "https://www.megacable.com.mx", kind: .bill),
        CatalogItem(id: "starlink", name: "Starlink", category: .phone, colorHex: "#111111", url: "https://www.starlink.com", symbol: "globe.americas.fill"),
        CatalogItem(id: "sky", name: "SKY", category: .phone, colorHex: "#E4002B", url: "https://www.sky.com.mx", kind: .bill),

        // Hogar y servicios
        CatalogItem(id: "rent", name: "Renta", category: .home, colorHex: "#AD7F58", url: "", kind: .bill, symbol: "house.fill", aliases: ["Alquiler", "Rent"]),
        CatalogItem(id: "mortgage", name: "Hipoteca / Infonavit", category: .home, colorHex: "#8D6E63", url: "", kind: .bill, symbol: "building.2.fill", aliases: ["Infonavit", "Hipoteca"]),
        CatalogItem(id: "cfe", name: "Luz (CFE)", category: .utilities, colorHex: "#008E5A", url: "https://www.cfe.mx", kind: .bill, symbol: "bolt.fill", aliases: ["CFE", "Luz", "Electricidad"], isVariable: true, cycle: .bimonthly),
        CatalogItem(id: "water", name: "Agua", category: .utilities, colorHex: "#0091FF", url: "", kind: .bill, symbol: "drop.fill", aliases: ["Agua potable", "Simas"], isVariable: true),
        CatalogItem(id: "gas", name: "Gas", category: .utilities, colorHex: "#F76808", url: "", kind: .bill, symbol: "flame.fill", aliases: ["Gas natural", "Gas LP"], isVariable: true),
        CatalogItem(id: "maintenance", name: "Mantenimiento / cuota de privada", category: .home, colorHex: "#6E56CF", url: "", kind: .bill, symbol: "key.fill", aliases: ["Mantenimiento"]),
        CatalogItem(id: "predial", name: "Predial", category: .home, colorHex: "#5B5BD6", url: "", kind: .bill, symbol: "doc.text.fill", cycle: .yearly),
        CatalogItem(id: "cleaning", name: "Limpieza del hogar", category: .home, colorHex: "#12A594", url: "", kind: .bill, symbol: "sparkles"),

        // Seguros y finanzas
        CatalogItem(id: "carinsurance", name: "Seguro de auto", category: .insurance, colorHex: "#3E63DD", url: "", kind: .bill, symbol: "car.side.fill", cycle: .yearly),
        CatalogItem(id: "lifeinsurance", name: "Seguro de vida", category: .insurance, colorHex: "#8E4EC6", url: "", kind: .bill, symbol: "heart.text.square.fill", cycle: .yearly),
        CatalogItem(id: "healthinsurance", name: "Seguro de gastos médicos", category: .insurance, colorHex: "#DC3E42", url: "", kind: .bill, symbol: "cross.case.fill", cycle: .yearly),
        CatalogItem(id: "cardfee", name: "Anualidad de tarjeta", category: .finance, colorHex: "#29A383", url: "", kind: .bill, symbol: "creditcard.fill", cycle: .yearly),
        CatalogItem(id: "loan", name: "Préstamo / crédito", category: .finance, colorHex: "#0F766E", url: "", kind: .bill, symbol: "banknote.fill"),
        CatalogItem(id: "carpayment", name: "Pago del auto", category: .transport, colorHex: "#334155", url: "", kind: .bill, symbol: "car.fill"),
        CatalogItem(id: "school", name: "Colegiatura", category: .education, colorHex: "#3E63DD", url: "", kind: .bill, symbol: "graduationcap.fill"),
    ]

    struct CatalogGroup: Identifiable {
        let category: SubCategory
        let items: [CatalogItem]
        var id: String { category.rawValue }
    }

    static var grouped: [CatalogGroup] {
        SubCategory.allCases.compactMap { (cat) -> CatalogGroup? in
            let list = items.filter { $0.category == cat }
            return list.isEmpty ? nil : CatalogGroup(category: cat, items: list)
        }
    }

    static func item(id: String?) -> CatalogItem? {
        guard let id else { return nil }
        return items.first { $0.id == id }
    }

    static func normalize(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
            .replacingOccurrences(of: " ", with: "")
    }

    static func search(_ text: String) -> [CatalogItem] {
        let q = normalize(text)
        guard !q.isEmpty else { return items }
        return items.filter { item in item.searchTerms.contains { normalize($0).contains(q) } }
    }

    /// Busca un servicio del catálogo dentro de un texto (usado al leer capturas).
    static func match(in line: String) -> CatalogItem? {
        let l = normalize(line)
        var best: (CatalogItem, Int)? = nil
        for item in items {
            for term in item.searchTerms {
                let t = normalize(term)
                guard t.count >= 3, l.contains(t) else { continue }
                if best == nil || t.count > best!.1 { best = (item, t.count) }
            }
        }
        return best?.0
    }
}
