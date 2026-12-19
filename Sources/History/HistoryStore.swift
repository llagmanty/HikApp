import Foundation
import SwiftData
import UIKit

/// Opens the on-device history database.
///
/// The store files use complete data protection: they can't be read while the phone is locked.
/// If the app is ever started while locked, the store opens as soon as the phone is unlocked.
@MainActor
@Observable
final class HistoryStore {
    private(set) var container: ModelContainer?
    private var unlockObserver: NSObjectProtocol?

    static var storeDirectory: URL {
        URL.applicationSupportDirectory.appendingPathComponent("History", isDirectory: true)
    }

    init() {
        open()
        if container == nil {
            unlockObserver = NotificationCenter.default.addObserver(
                forName: UIApplication.protectedDataDidBecomeAvailableNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.open() }
            }
        }
    }

    private func open() {
        guard container == nil else { return }
        do {
            container = try Self.makeContainer()
            if let unlockObserver { NotificationCenter.default.removeObserver(unlockObserver) }
            unlockObserver = nil
        } catch {
            // Usually the phone is locked; `protectedDataDidBecomeAvailable` retries.
        }
    }

    static func makeContainer(inMemory: Bool = false) throws -> ModelContainer {
        let schema = Schema([Session.self])
        if inMemory {
            return try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        }
        let directory = storeDirectory
        let protection: [FileAttributeKey: Any] = [.protectionKey: FileProtectionType.complete]
        // New files in this folder (the store and its journal) inherit complete protection.
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: protection)
        try FileManager.default.setAttributes(protection, ofItemAtPath: directory.path)
        let configuration = ModelConfiguration(
            "History",
            schema: schema,
            url: directory.appendingPathComponent("History.store"),
            cloudKitDatabase: .none
        )
        let container = try ModelContainer(for: schema, configurations: configuration)
        for name in ["History.store", "History.store-wal", "History.store-shm"] {
            let path = directory.appendingPathComponent(name).path
            if FileManager.default.fileExists(atPath: path) {
                try? FileManager.default.setAttributes(protection, ofItemAtPath: path)
            }
        }
        return container
    }
}
