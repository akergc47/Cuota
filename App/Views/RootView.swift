import SwiftUI

struct RootView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.scenePhase) private var scenePhase

    @State private var tab = AppTab.expenses
    @State private var visited: Set<AppTab> = [.expenses]
    @State private var locked: Bool
    @State private var authenticating = false
    /// Se decide al arrancar, antes de que termine la bienvenida.
    @State private var isNewInstall = !AppStore.shared.data.settings.hasOnboarded

    init() {
        _locked = State(initialValue: AppStore.shared.data.settings.biometricLock)
    }

    private func colorScheme(_ st: AppSettings) -> ColorScheme? {
        if st.background == .candy { return .light }
        if st.background.isDark { return .dark }
        switch st.scheme {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    var body: some View {
        let st = store.data.settings
        ZStack {
            WhatsNewPresenter(ready: st.hasOnboarded && !locked,
                              isNewInstall: isNewInstall,
                              tint: Color(hex: st.accentHex))

            // Con seis secciones, TabView las escondería en “Más”: se manejan a mano.
            ForEach(AppTab.allCases, id: \.self) { item in
                if visited.contains(item) || item == tab {
                    screen(item)
                        .opacity(item == tab ? 1 : 0)
                        .allowsHitTesting(item == tab)
                        .accessibilityHidden(item != tab)
                        .zIndex(item == tab ? 1 : 0)
                }
            }

            VStack {
                Spacer()
                FloatingTabBar(tab: $tab)
            }
            .ignoresSafeArea(.keyboard, edges: .bottom)
            .zIndex(2)

            if let text = store.toast {
                VStack {
                    Spacer()
                    ToastView(text: text)
                }
                .allowsHitTesting(false)
                .zIndex(3)
            }

            if locked {
                LockView(authenticating: authenticating, onUnlock: unlock)
                    .transition(.opacity)
                    .zIndex(4)
            }
        }
        .onChange(of: tab) { _, new in visited.insert(new); hideKeyboard() }
        .onChange(of: store.requestedTab) {
            if let raw = store.requestedTab, let wanted = AppTab(rawValue: raw) { tab = wanted }
            store.requestedTab = nil
        }
        .tint(Color(hex: st.accentHex))
        .preferredColorScheme(colorScheme(st))
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: store.toast)
        .fullScreenCover(isPresented: Binding(
            get: { !store.data.settings.hasOnboarded },
            set: { if !$0 { store.data.settings.hasOnboarded = true } })) {
            OnboardingView()
                .environmentObject(store)
                .environmentObject(CalendarManager.shared)
        }
        .task {
            KeyboardDismisser.shared.install()
            await store.onForeground()
            if locked { unlock() }
        }
        .onChange(of: scenePhase) {
            switch scenePhase {
            case .active:
                KeyboardDismisser.shared.install()
                Task { await store.onForeground() }
                if locked { unlock() }
            case .background:
                if store.data.settings.biometricLock { locked = true }
                PCSync.shared.stop()
                Task { await store.persistNow() }
            default:
                break
            }
        }
        .onChange(of: store.pendingOpenSubID) {
            if store.pendingOpenSubID != nil { tab = .expenses }
        }
        .onChange(of: store.pendingAdd) {
            if store.pendingAdd { tab = .expenses }
        }
        .onOpenURL { url in
            // cuota://sub/<id>  ·  cuota://calendar  ·  cuota://pc?h=…&t=… (código de Cuota para PC)
            guard url.scheme == "cuota" else { return }
            switch url.host ?? "" {
            case "sub":
                if let id = UUID(uuidString: url.lastPathComponent) {
                    tab = .expenses
                    store.pendingOpenSubID = id
                }
            case "add":
                tab = .expenses
                store.pendingAdd = true
            case "calendar": tab = .calendar
            case "shared":
                tab = .expenses
                store.pendingShared = true
            case "stats": tab = .stats
            case "pc":
                tab = .settings
                store.pendingPCLink = url
            default: tab = .expenses
            }
        }
    }

    @ViewBuilder private func screen(_ item: AppTab) -> some View {
        switch item {
        case .expenses: HomeView()
        case .studio: StudioView()
        case .calendar: CalendarTabView()
        case .stats: StatsView()
        case .savings: SavingsView()
        case .settings: SettingsView()
        }
    }

    private func unlock() {
        guard !authenticating else { return }
        authenticating = true
        Task {
            let ok = await Biometrics.authenticate()
            authenticating = false
            if ok { withAnimation { locked = false } }
        }
    }
}

struct LockView: View {
    let authenticating: Bool
    let onUnlock: () -> Void

    var body: some View {
        ZStack {
            Rectangle().fill(.ultraThickMaterial).ignoresSafeArea()
            VStack(spacing: 18) {
                Image(systemName: "lock.fill").font(.system(size: 48))
                Text("Cuota está bloqueada").font(.title3.weight(.bold))
                Button(action: onUnlock) {
                    Label("Desbloquear con \(Biometrics.label)", systemImage: "faceid")
                }
                .buttonStyle(.borderedProminent)
                .disabled(authenticating)
            }
        }
    }
}

// MARK: - Bienvenida

struct OnboardingView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var calendar: CalendarManager
    @State private var page = 0
    @State private var showCurrency = false
    @State private var notificationsGranted: Bool? = nil

    var body: some View {
        let st = store.data.settings
        VStack {
            TabView(selection: $page) {
                welcome.tag(0)
                currencyPage(st).tag(1)
                alertsPage.tag(2)
                startPage.tag(3)
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))

            Button {
                if page < 3 { withAnimation { page += 1 } } else { finish() }
            } label: {
                Text(page < 3 ? "Continuar" : "Empezar").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .padding(.horizontal, 24)
            .padding(.bottom, 20)
        }
        .tint(Color(hex: st.accentHex))
        .sheet(isPresented: $showCurrency) {
            CurrencyPickerView(selection: $store.data.settings.homeCurrency)
        }
    }

    private func finish() {
        store.data.settings.hasOnboarded = true
    }

    private var welcome: some View {
        VStack(spacing: 22) {
            Spacer()
            Image("IconPreview-Clasico")
                .resizable()
                .frame(width: 110, height: 110)
                .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                .shadow(color: .black.opacity(0.2), radius: 16, y: 8)
            Text("Cuota").font(.largeTitle.weight(.heavy))
            Text("Todas tus suscripciones y recibos en una cartera, con avisos antes de cada cobro.")
                .font(.title3)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 14) {
                Feature(symbol: "bell.badge.fill", text: "Avisos 7, 3 y 1 día antes, y al terminar pruebas gratis")
                Feature(symbol: "dollarsign.arrow.circlepath", text: "Convierte a tu moneda con el tipo de cambio del día")
                Feature(symbol: "person.2.fill", text: "Divide planes y lleva quién ya te pagó")
                Feature(symbol: "calendar.badge.plus", text: "Agrega los cobros al Calendario y Recordatorios")
                Feature(symbol: "lock.shield.fill", text: "Sin banco, sin contraseñas, sin anuncios: todo queda en tu iPhone")
            }
            .padding(.top, 8)
            Spacer()
        }
        .padding(.horizontal, 28)
    }

    private func currencyPage(_ st: AppSettings) -> some View {
        VStack(spacing: 20) {
            Spacer()
            Text(Currencies.flagFor(currency: st.homeCurrency)).font(.system(size: 80))
            Text("Tu moneda").font(.title.weight(.bold))
            Text("Todos los totales se muestran en esta moneda. Cada suscripción puede estar en otra (por ejemplo, dólares) y se convierte sola.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Button {
                showCurrency = true
            } label: {
                HStack {
                    Text(st.homeCurrency).font(.title2.weight(.bold))
                    Text(Currencies.name(st.homeCurrency)).foregroundStyle(.secondary)
                    Image(systemName: "chevron.up.chevron.down")
                }
                .padding()
                .frame(maxWidth: .infinity)
                .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
            Spacer()
        }
        .padding(.horizontal, 28)
    }

    private var alertsPage: some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "bell.and.waves.left.and.right.fill").font(.system(size: 70)).foregroundStyle(.tint)
            Text("Avisos a tiempo").font(.title.weight(.bold))
            Text("Permite las notificaciones para que te avisemos antes de cada cobro. También puedes poner los cobros en tu Calendario.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Button {
                Task {
                    notificationsGranted = await NotificationManager.requestPermission()
                    await NotificationManager.reschedule(store.data)
                }
            } label: {
                Label(notificationsGranted == true ? "Notificaciones activadas" : "Permitir notificaciones",
                      systemImage: notificationsGranted == true ? "checkmark.circle.fill" : "bell.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            Button {
                Task {
                    if await calendar.requestEventAccess() {
                        store.data.settings.calendarSync = true
                    }
                }
            } label: {
                Label(store.data.settings.calendarSync ? "Calendario conectado" : "Agregar cobros al Calendario",
                      systemImage: store.data.settings.calendarSync ? "checkmark.circle.fill" : "calendar.badge.plus")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            Spacer()
        }
        .padding(.horizontal, 28)
    }

    private var startPage: some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "wallet.pass.fill").font(.system(size: 70)).foregroundStyle(.tint)
            Text("¡Listo!").font(.title.weight(.bold))
            Text("Agrega tus suscripciones desde el catálogo, a mano o importándolas desde una captura de pantalla.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Button("Prefiero ver primero un ejemplo") {
                store.loadSamples()
                finish()
            }
            .font(.subheadline.weight(.semibold))
            Spacer()
        }
        .padding(.horizontal, 28)
    }
}

private struct Feature: View {
    let symbol: String
    let text: String
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 30)
            Text(text).font(.subheadline)
        }
    }
}
