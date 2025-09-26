import SwiftUI

@main
struct AudioJackWatcherApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    var body: some Scene {
        Settings {} // Hides UI
    }
}
