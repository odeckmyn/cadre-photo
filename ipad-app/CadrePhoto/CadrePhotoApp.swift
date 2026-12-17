import SwiftUI

@main
struct CadrePhotoApp: App {
    @StateObject private var settings = AppSettings()
    @StateObject private var cache = DailyCache()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(settings)
                .environmentObject(cache)
                .preferredColorScheme(.dark)
                #if DEBUG
                // Screenshots: `-demoOrientation landscape` turns the simulator's screen.
                .task {
                    guard let wanted = UserDefaults.standard.string(forKey: "demoOrientation"),
                          let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene
                    else { return }
                    scene.requestGeometryUpdate(.iOS(interfaceOrientations: wanted == "landscape" ? .landscapeRight : .portrait))
                }
                #endif
        }
    }
}
