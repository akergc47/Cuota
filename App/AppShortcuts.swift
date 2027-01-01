import AppIntents

/// Frases para Siri y acciones en la app Atajos (también sirven para el botón de Acción).
struct CuotaShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: QuickAddIntent(),
                    phrases: ["Agregar gasto en \(.applicationName)",
                              "Nuevo gasto en \(.applicationName)",
                              "Registrar suscripción en \(.applicationName)"],
                    shortTitle: "Agregar gasto",
                    systemImageName: "plus.circle.fill")
        AppShortcut(intent: OpenAddExpenseIntent(),
                    phrases: ["Abrir nuevo gasto en \(.applicationName)"],
                    shortTitle: "Abrir nuevo gasto",
                    systemImageName: "square.and.pencil")
        AppShortcut(intent: RegisterApplePayExpenseIntent(),
                    phrases: ["Registrar gasto de Apple Pay en \(.applicationName)"],
                    shortTitle: "Registrar gasto",
                    systemImageName: "wallet.pass.fill")
    }
}
