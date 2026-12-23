import SwiftUI

/// Pestaña para el trabajo como artista (tatuajes y dibujos). En blanco por ahora.
struct StudioView: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        NavigationStack {
            ScrollView {
                Color.clear.frame(height: 1)
            }
            .background(ThemeBackground(theme: store.data.settings.background))
            .navigationTitle("Estudio")
        }
    }
}
