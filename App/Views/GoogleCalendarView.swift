import SwiftUI

/// Ajustes › Google Calendar: conectar la cuenta y ver cómo va la sincronización.
struct GoogleCalendarSettingsView: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject private var auth = GoogleAuth.shared
    @ObservedObject private var sync = GoogleCalendarSync.shared
    @State private var working = false
    @State private var alertMessage: String? = nil
    @State private var confirmDisconnect = false

    var body: some View {
        Form {
            Section {
                if auth.isConnected {
                    LabeledContent("Cuenta", value: auth.email ?? "Conectada")
                    LabeledContent("Estado", value: statusText)
                    Button {
                        Task { await sync.syncNow() }
                    } label: {
                        HStack {
                            Label("Sincronizar ahora", systemImage: "arrow.triangle.2.circlepath")
                            if sync.phase == .working { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(sync.phase == .working)
                    Button {
                        Task { await sync.syncNow(full: true) }
                    } label: {
                        Label("Revisar todo otra vez", systemImage: "checklist")
                    }
                    .disabled(sync.phase == .working)
                    Button(role: .destructive) { confirmDisconnect = true } label: {
                        Label("Desconectar Google", systemImage: "xmark.circle")
                    }
                } else {
                    Button {
                        connect()
                    } label: {
                        HStack {
                            Label("Conectar con Google", systemImage: "person.crop.circle.badge.plus")
                            if working { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(working || !GoogleAuth.isConfigured)
                    if !GoogleAuth.isConfigured {
                        Text("Esta versión todavía no trae la clave de Google. Llega en la próxima actualización.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("Google Calendar")
            } footer: {
                Text("Cuota crea un calendario llamado “Cuota” en tu Google Calendar y pone ahí tus cobros y tus encargos de dibujo y tatuaje, con cliente, red social, costo, anticipo y detalles. Si cambias algo aquí o en Cuota para PC, el evento se actualiza solo. Cada pago o encargo tiene un evento fijo, así que nunca se repite aunque los dos equipos estén conectados.")
            }

            if auth.isConnected && store.data.settings.calendarSync {
                Section {
                    Text("También tienes encendido “Agregar cobros al Calendario” del iPhone. Si tu iPhone muestra tu Google Calendar, verás los cobros dos veces: uno en el calendario del iPhone y otro en el de Google.")
                        .font(.footnote)
                    Button("Apagar el calendario del iPhone") {
                        store.data.settings.calendarSync = false
                        CalendarManager.shared.removeAllEvents()
                    }
                }
            }
        }
        .tabBarSpace()
        .navigationTitle("Google Calendar")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("¿Desconectar Google?", isPresented: $confirmDisconnect, titleVisibility: .visible) {
            Button("Desconectar", role: .destructive) {
                Task {
                    await auth.disconnect()
                    sync.forget()
                }
            }
        } message: {
            Text("Los eventos que ya están en tu calendario “Cuota” se quedan ahí; solo dejan de actualizarse desde este iPhone.")
        }
        .alert("Google Calendar", isPresented: Binding(get: { alertMessage != nil }, set: { if !$0 { alertMessage = nil } })) {
            Button("OK", role: .cancel) { alertMessage = nil }
        } message: { Text(alertMessage ?? "") }
    }

    private var statusText: String {
        switch sync.phase {
        case .working: return "Enviando…"
        case .failed(let m): return m
        default:
            if let d = sync.lastSync { return "Al día · \(d.formatted(date: .abbreviated, time: .shortened))" }
            return "Listo"
        }
    }

    private func connect() {
        working = true
        Task {
            defer { working = false }
            do {
                try await auth.connect()
                await sync.syncNow(full: true)
                if case .failed(let m) = sync.phase { alertMessage = m } else { store.showToast("Google Calendar conectado") }
            } catch GoogleAuth.Failure.cancelled {
                // Nada.
            } catch {
                alertMessage = error.localizedDescription
            }
        }
    }
}
