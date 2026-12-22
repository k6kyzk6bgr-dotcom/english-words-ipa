// EnglishWords - build trigger 2026-12-22
// Retrigger after run 6 runner capacity failure 2026-12-22 20:44
import SwiftUI

@main
struct EnglishWordsApp: App {
    @StateObject private var store = AppStore()
    @StateObject private var audio = AudioManager()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .environmentObject(audio)
                .tint(store.theme.color)
        }
    }
}

struct ContentView: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        TabView {
            LessonsView()
                .tabItem { Label("学习", systemImage: "book.fill") }
            ReviewView()
                .tabItem { Label("复习", systemImage: "arrow.clockwise") }
                .badge(store.dueWords.count)
            ListeningView()
                .tabItem { Label("听力", systemImage: "headphones") }
            WrongBookView()
                .tabItem { Label("错词本", systemImage: "exclamationmark.circle.fill") }
                .badge(store.wrongWords.count)
            SettingsView()
                .tabItem { Label("设置", systemImage: "gearshape.fill") }
        }
        .tint(store.theme.color)
    }
}
