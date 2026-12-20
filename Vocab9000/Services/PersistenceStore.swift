import Foundation
import SwiftData

enum PersistenceStore {
    static let storeFileName = "Vocab9000.store"
    static let legacyLocalFileName = "Vocab9000Local.store"
    static let legacyDefaultFileName = "default.store"

    static func makeContainer() -> ModelContainer {
        migrateLegacyStoreFilesIfNeeded()
        let schema = Schema([
            Deck.self,
            FlashCard.self,
            ProgressRecord.self,
            DefinitionCache.self,
            ReviewDay.self
        ])
        let url = storeURL()
        let cloud = ModelConfiguration(
            "Vocab9000",
            schema: schema,
            url: url,
            cloudKitDatabase: .automatic
        )
        do {
            return try ModelContainer(for: schema, configurations: [cloud])
        } catch {
            // Keep the same on-disk store if CloudKit is unavailable (simulator / missing entitlement).
            let local = ModelConfiguration(
                "Vocab9000",
                schema: schema,
                url: url,
                cloudKitDatabase: .none
            )
            do {
                return try ModelContainer(for: schema, configurations: [local])
            } catch {
                fatalError("SwiftData container failed: \(error)")
            }
        }
    }

    static func storeURL() -> URL {
        let directory = applicationSupportDirectory()
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent(storeFileName)
    }

    /// Move older fallback / default stores onto the single Vocab9000 store path.
    static func migrateLegacyStoreFilesIfNeeded() {
        let fm = FileManager.default
        let destination = storeURL()
        guard !storeFamilyExists(at: destination, fm: fm) else { return }

        for directory in candidateDirectories() {
            let candidates = [
                directory.appendingPathComponent(legacyLocalFileName),
                directory.appendingPathComponent(legacyDefaultFileName)
            ]
            for source in candidates where storeFamilyExists(at: source, fm: fm) {
                renameStoreFamily(from: source, to: destination, fm: fm)
                return
            }
        }
    }

    private static func applicationSupportDirectory() -> URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    }

    private static func candidateDirectories() -> [URL] {
        let fm = FileManager.default
        var directories = [applicationSupportDirectory()]
        if let bundle = Bundle.main.bundleIdentifier {
            directories.append(applicationSupportDirectory().appendingPathComponent(bundle, isDirectory: true))
        }
        if let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first {
            directories.append(docs)
        }
        if let children = try? fm.contentsOfDirectory(
            at: applicationSupportDirectory(),
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) {
            for child in children {
                let isDirectory = (try? child.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                if isDirectory { directories.append(child) }
            }
        }
        return directories
    }

    private static func storeFamilyExists(at url: URL, fm: FileManager) -> Bool {
        fm.fileExists(atPath: url.path)
            || fm.fileExists(atPath: url.path + "-wal")
            || fm.fileExists(atPath: url.deletingPathExtension().path)
    }

    private static func renameStoreFamily(from source: URL, to destination: URL, fm: FileManager) {
        let suffixes = ["", "-wal", "-shm"]
        for suffix in suffixes {
            let from = URL(fileURLWithPath: source.path + suffix)
            let to = URL(fileURLWithPath: destination.path + suffix)
            guard fm.fileExists(atPath: from.path) else { continue }
            try? fm.removeItem(at: to)
            try? fm.moveItem(at: from, to: to)
        }
    }
}
