import SwiftUI
import SwiftData
import UserNotifications

@main
struct Vocab9000App: App {
    init() {
        UNUserNotificationCenter.current().delegate = NotificationDelegate.shared
    }

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .onOpenURL { url in
                    DeepLinkRouter.handle(url)
                }
        }
        .modelContainer(Self.makeContainer())
    }

    private static func makeContainer() -> ModelContainer {
        let schema = Schema([
            Deck.self,
            FlashCard.self,
            ProgressRecord.self,
            DefinitionCache.self,
            ReviewDay.self
        ])
        let cloud = ModelConfiguration(
            "Vocab9000",
            schema: schema,
            isStoredInMemoryOnly: false,
            cloudKitDatabase: .automatic
        )
        do {
            return try ModelContainer(for: schema, configurations: [cloud])
        } catch {
            // Fall back to a local store if CloudKit is unavailable (simulator / missing entitlement).
            let local = ModelConfiguration(
                "Vocab9000Local",
                schema: schema,
                isStoredInMemoryOnly: false,
                cloudKitDatabase: .none
            )
            do {
                return try ModelContainer(for: schema, configurations: [local])
            } catch {
                fatalError("SwiftData container failed: \(error)")
            }
        }
    }
}

enum DeepLinkRouter {
    static let studyTabNotification = Notification.Name("vocab9000.openStudyTab")

    static func openStudy() {
        NotificationCenter.default.post(name: studyTabNotification, object: nil)
    }

    static func handle(_ url: URL) {
        guard url.scheme == "vocab9000" else { return }
        if url.host == "study" || url.path == "/study" || url.path.hasSuffix("study") {
            openStudy()
        }
    }
}
