import SwiftUI

@main
struct AudiampApp: App {
    @StateObject private var player = AudioPlayer()
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(player)
        }
    }
}
