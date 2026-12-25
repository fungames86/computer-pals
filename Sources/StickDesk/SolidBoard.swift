import Foundation
import StickDeskCore

/// Shared drawing file. Solid Draw and Stick Desk both read and write it.
final class SolidBoard {
    let url: URL
    private(set) var tools: [ToolSpot] = []
    private var strokes: [SolidStroke] = []
    private var revision = 0
    private var nextID = 1
    private var writtenRevision = -1
    private var seenModified: Date?
    private var lastSave = Date.distantPast
    private var dirty = false
    private var cachedWindows: [DeskWindow]?
    private var geometryDirty = true
    private var geometryBuilt = Date.distantPast
    /// Bumps when the collision boxes are rebuilt. The world skips work when this stays put.
    private(set) var collisionStamp = 0

    init() {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ComputerPals", isDirectory: true)
        url = folder.appendingPathComponent("solid-draw.json")
    }

    func refresh() {
        flush()
        guard FileManager.default.fileExists(atPath: url.path) else {
            if !strokes.isEmpty || !tools.isEmpty {
                tools = []
                strokes = []
                geometryDirty = true
            }
            return
        }
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let modified = attrs[.modificationDate] as? Date else { return }
        if let seenModified, modified <= seenModified { return }
        guard let data = try? Data(contentsOf: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        let fileRevision = json["revision"] as? Int ?? 0
        seenModified = modified
        if fileRevision == writtenRevision { return }
        revision = fileRevision
        nextID = json["nextID"] as? Int ?? 1
        tools = Self.readTools(json["tools"])
        strokes = Self.readStrokes(json["strokes"])
        geometryDirty = true
    }

    func windows() -> [DeskWindow] {
        if let cachedWindows, !geometryDirty {
            return cachedWindows
        }
        // A fresh point can wait a third of a second. Rebuilding every frame made the desktop stutter.
        if let cachedWindows, Date().timeIntervalSince(geometryBuilt) < 0.35 {
            return cachedWindows
        }
        let made = solidWindows(strokes: strokes)
        cachedWindows = made
        geometryDirty = false
        geometryBuilt = Date()
        collisionStamp &+= 1
        return made
    }

    func addPoint(id: Int, x: Double, y: Double, width: Double, red: Double, green: Double, blue: Double) {
        if let index = strokes.firstIndex(where: { $0.id == id }) {
            let lastX = strokes[index].xs.last ?? x
            let lastY = strokes[index].ys.last ?? y
            if hypot(x - lastX, y - lastY) < 4 { return }
            if strokes[index].xs.count >= 160 { return }
            strokes[index].xs.append(x)
            strokes[index].ys.append(y)
        } else {
            strokes.append(SolidStroke(id: id, width: width, red: red, green: green, blue: blue, xs: [x], ys: [y]))
        }
        dirty = true
        geometryDirty = true
        flush(force: false)
    }

    func erase(x: Double, y: Double, radius: Double) {
        var changed = false
        var kept: [SolidStroke] = []
        for stroke in strokes {
            var runX: [Double] = []
            var runY: [Double] = []
            var runs: [(xs: [Double], ys: [Double])] = []
            let count = min(stroke.xs.count, stroke.ys.count)
            for index in 0..<count {
                let near = hypot(stroke.xs[index] - x, stroke.ys[index] - y) <= radius
                if near {
                    changed = true
                    if runX.count >= 2 {
                        runs.append((runX, runY))
                    }
                    runX = []
                    runY = []
                } else {
                    runX.append(stroke.xs[index])
                    runY.append(stroke.ys[index])
                }
            }
            if runX.count >= 2 {
                runs.append((runX, runY))
            }
            if runs.isEmpty {
                changed = true
                continue
            }
            for (offset, run) in runs.enumerated() {
                let id = offset == 0 ? stroke.id : freshID()
                kept.append(SolidStroke(
                    id: id, width: stroke.width, red: stroke.red, green: stroke.green, blue: stroke.blue,
                    xs: run.xs, ys: run.ys
                ))
            }
            if runs.count != 1 || runs[0].xs.count != count {
                changed = true
            }
        }
        guard changed else { return }
        strokes = kept
        dirty = true
        geometryDirty = true
        flush(force: true)
    }

    private func freshID() -> Int {
        nextID += 1
        if nextID >= 700_000 { nextID = 1 }
        return nextID
    }

    private func flush(force: Bool = false) {
        guard dirty else { return }
        if !force, Date().timeIntervalSince(lastSave) < 0.12 { return }
        revision += 1
        writtenRevision = revision
        let payload: [String: Any] = [
            "revision": revision,
            "nextID": nextID,
            "tools": tools.map { ["name": $0.name, "x": $0.frame.x, "y": $0.frame.y, "w": $0.frame.w, "h": $0.frame.h] },
            "strokes": strokes.map { stroke -> [String: Any] in
                [
                    "id": stroke.id, "width": stroke.width,
                    "red": stroke.red, "green": stroke.green, "blue": stroke.blue,
                    "xs": stroke.xs, "ys": stroke.ys,
                ]
            },
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: payload, options: []) else { return }
        let folder = url.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let temp = folder.appendingPathComponent("solid-draw-\(UUID().uuidString).json")
        do {
            try data.write(to: temp)
            if FileManager.default.fileExists(atPath: url.path) {
                _ = try FileManager.default.replaceItemAt(url, withItemAt: temp)
            } else {
                try FileManager.default.moveItem(at: temp, to: url)
            }
            seenModified = (try? FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date) ?? Date()
            lastSave = Date()
            dirty = false
        } catch {
            try? FileManager.default.removeItem(at: temp)
        }
    }

    private static func doubles(_ raw: Any?) -> [Double] {
        guard let list = raw as? [Any] else { return [] }
        return list.compactMap { ($0 as? NSNumber)?.doubleValue }
    }

    private static func readTools(_ raw: Any?) -> [ToolSpot] {
        guard let rows = raw as? [[String: Any]] else { return [] }
        return rows.compactMap { row in
            guard let name = row["name"] as? String else { return nil }
            let x = row["x"] as? Double ?? 0
            let y = row["y"] as? Double ?? 0
            let w = row["w"] as? Double ?? 64
            let h = row["h"] as? Double ?? 64
            return ToolSpot(name: name, frame: RectD(x: x, y: y, w: w, h: h))
        }
    }

    private static func readStrokes(_ raw: Any?) -> [SolidStroke] {
        guard let rows = raw as? [[String: Any]] else { return [] }
        return rows.compactMap { row in
            guard let id = row["id"] as? Int else { return nil }
            let xs = doubles(row["xs"])
            let ys = doubles(row["ys"])
            return SolidStroke(
                id: id,
                width: row["width"] as? Double ?? 16,
                red: row["red"] as? Double ?? 0,
                green: row["green"] as? Double ?? 0,
                blue: row["blue"] as? Double ?? 0,
                xs: xs,
                ys: ys
            )
        }
    }
}
