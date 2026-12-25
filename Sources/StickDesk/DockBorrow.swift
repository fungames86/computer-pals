import Foundation

/// Borrows the Minecraft launcher tile from the Dock, then puts that same tile back.
final class DockBorrow {
    private let folder: URL
    private let flagURL: URL
    private var taken = false
    private var attemptedThisHold = false
    private var tile: [String: Any]?
    private var index = 0

    init() {
        folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ComputerPals", isDirectory: true)
        flagURL = folder.appendingPathComponent("dock-borrowed.plist")
    }

    /// If a previous run quit while the icon was borrowed, put it back before anything else.
    func restoreIfBorrowed() {
        guard let data = try? Data(contentsOf: flagURL),
              let saved = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let tile = saved["tile"] as? [String: Any] else { return }
        let index = saved["index"] as? Int ?? 0
        guard insert(tile, at: index) else { return }
        try? FileManager.default.removeItem(at: flagURL)
    }

    func takeIfNeeded() {
        if taken || attemptedThisHold { return }
        attemptedThisHold = true
        guard var plist = exportDock(), var apps = plist["persistent-apps"] as? [[String: Any]] else { return }
        guard let found = apps.firstIndex(where: { Self.isMinecraft($0) }) else { return }
        let saved = apps.remove(at: found)
        plist["persistent-apps"] = apps
        guard importDock(plist) else { return }
        tile = saved
        index = found
        taken = true
        writeFlag()
        restartDock()
    }

    func putBackIfNeeded() {
        attemptedThisHold = false
        guard taken, let tile else { return }
        guard insert(tile, at: index) else { return }
        taken = false
        self.tile = nil
        try? FileManager.default.removeItem(at: flagURL)
    }

    @discardableResult
    private func insert(_ tile: [String: Any], at index: Int) -> Bool {
        guard var plist = exportDock(), var apps = plist["persistent-apps"] as? [[String: Any]] else { return false }
        if !apps.contains(where: { Self.sameFile($0, tile) }) {
            let spot = min(max(0, index), apps.count)
            apps.insert(tile, at: spot)
            plist["persistent-apps"] = apps
            guard importDock(plist) else { return false }
            restartDock()
        }
        return true
    }

    private func writeFlag() {
        guard let tile else { return }
        let payload: [String: Any] = ["tile": tile, "index": index]
        guard let data = try? PropertyListSerialization.data(fromPropertyList: payload, format: .xml, options: 0) else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? data.write(to: flagURL)
    }

    private func exportDock() -> [String: Any]? {
        guard let data = run("/usr/bin/defaults", ["export", "com.apple.dock", "-"]) else { return nil }
        return try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
    }

    private func importDock(_ plist: [String: Any]) -> Bool {
        guard let data = try? PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0) else { return false }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let temp = folder.appendingPathComponent("dock-edit.plist")
        do {
            try data.write(to: temp)
        } catch {
            return false
        }
        let ok = run("/usr/bin/defaults", ["import", "com.apple.dock", temp.path]) != nil
        try? FileManager.default.removeItem(at: temp)
        return ok
    }

    private func restartDock() {
        _ = run("/usr/bin/killall", ["Dock"])
    }

    private func run(_ launch: String, _ args: [String]) -> Data? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: launch)
        process.arguments = args
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return nil
        }
        guard process.terminationStatus == 0 else { return nil }
        return pipe.fileHandleForReading.readDataToEndOfFile()
    }

    private static func isMinecraft(_ tile: [String: Any]) -> Bool {
        let blob = describe(tile).lowercased()
        return blob.contains("minecraft")
    }

    private static func sameFile(_ a: [String: Any], _ b: [String: Any]) -> Bool {
        let left = describe(a).lowercased()
        let right = describe(b).lowercased()
        guard left.contains("minecraft"), right.contains("minecraft") else { return false }
        return left == right
    }

    private static func describe(_ tile: [String: Any]) -> String {
        guard let data = tile["tile-data"] as? [String: Any] else { return "" }
        let label = data["file-label"] as? String ?? ""
        let file = data["file-data"] as? [String: Any]
        let url = file?["_CFURLString"] as? String ?? ""
        return label + " " + url
    }
}
