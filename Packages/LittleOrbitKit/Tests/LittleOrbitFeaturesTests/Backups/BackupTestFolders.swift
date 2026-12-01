import Foundation
import LittleOrbitPersistence
import Testing

/// Removes a test's Backups folder and the `<folder>.staging` folder the file store makes next to it. Tests that
/// build their own store call it from a `defer`, so both go when the test fails or throws too.
func removeBackupFolder(_ folder: URL) {
    try? FileManager.default.removeItem(at: folder)
    try? FileManager.default.removeItem(at: URL(fileURLWithPath: folder.path + ".staging"))
}

@MainActor
@Suite("Test Backups folder cleanup (#359)")
struct BackupTestFoldersTests {
    @Test("A store's Backups folder and its staging folder both go")
    func removesFolderAndStaging() async throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("backup-tests-\(UUID().uuidString)", isDirectory: true)
        let staging = URL(fileURLWithPath: folder.path + ".staging")
        do {
            let harness = try BackupHarness(storage: FileBackupStorage(folder: folder))
            _ = try await harness.service.backUpNow()
        }
        #expect(FileManager.default.fileExists(atPath: staging.path))
        removeBackupFolder(folder)
        #expect(!FileManager.default.fileExists(atPath: folder.path))
        #expect(!FileManager.default.fileExists(atPath: staging.path))
    }
}
