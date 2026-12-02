import SwiftUI
import UserNotifications

@main
struct CuotaApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store = AppStore.shared
    @StateObject private var calendar = CalendarManager.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(calendar)
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        NotificationManager.registerCategories()
        // Siri, Atajos y controles que corren dentro de la app cambian el estado en memoria.
        DataBridge.liveMutator = { change in
            await MainActor.run { AppStore.shared.applyExternal(change) }
        }
        DataBridge.pendingActionHandler = {
            await MainActor.run { AppStore.shared.consumePendingAction() }
        }
        return true
    }

    // Mostrar el aviso aunque la app esté abierta.
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound, .badge])
    }

    // Botones de la notificación: Marcar como pagado, Recordarme mañana, abrir.
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let action = response.actionIdentifier
        let content = response.notification.request.content
        let info = content.userInfo
        if action == NotificationIDs.snooze {
            NotificationManager.snooze(content)
            completionHandler()
            return
        }
        Task { @MainActor in
            AppStore.shared.handleNotification(action: action, userInfo: info)
            await AppStore.shared.persistNow()
            completionHandler()
        }
    }
}
