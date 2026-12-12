import ClubPokerCore
import SwiftUI

@main
struct ClubPokerApp: App {
    @StateObject private var coordinator = AppCoordinator()

    var body: some Scene {
        WindowGroup {
            MainNavigationView(coordinator: coordinator)
                .preferredColorScheme(.dark)
                .onOpenURL { url in
                    coordinator.handleIncomingURL(url)
                }
        }
    }
}
