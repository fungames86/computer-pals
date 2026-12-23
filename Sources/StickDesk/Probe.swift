import AppKit
import CoreGraphics
import StickDeskCore

enum ScreenProbe {
    static func current() -> [DeskScreen] {
        let main = NSScreen.main
        return NSScreen.screens.map { screen in
            let number = screen.deviceDescription[NSDeviceDescriptionKey(rawValue: "NSScreenNumber")] as? NSNumber
            let id = number?.stringValue ?? "\(screen.frame.origin.x),\(screen.frame.origin.y)"
            let frame = screen.frame
            return DeskScreen(
                id: id,
                frame: RectD(x: frame.minX, y: frame.minY, w: frame.width, h: frame.height),
                floorY: screen.visibleFrame.minY,
                isMain: screen === main
            )
        }
    }

    static func primaryHeight() -> Double {
        let primary = NSScreen.screens.first { $0.frame.origin == .zero } ?? NSScreen.screens.first
        return Double(primary?.frame.height ?? 0)
    }
}

enum WindowProbe {
    static func current(screens: [DeskScreen]) -> [DeskWindow] {
        let options = CGWindowListOption([.optionOnScreenOnly, .excludeDesktopElements])
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return []
        }
        let height = ScreenProbe.primaryHeight()
        let myPid = Int32(getpid())
        var markedFront = false
        var windows: [DeskWindow] = []
        for item in list {
            if intValue(item[kCGWindowLayer as String]) != 0 { continue }
            if doubleValue(item[kCGWindowAlpha as String], fallback: 1) < 0.05 { continue }
            guard let rect = quartzFrame(item, primaryHeight: height) else { continue }
            if rect.w < 80 || rect.h < 60 { continue }
            let pid = int32Value(item[kCGWindowOwnerPID as String])
            let owner = item[kCGWindowOwnerName as String] as? String ?? ""
            let lowered = owner.lowercased()
            if lowered == "window server" || lowered == "dock" { continue }
            if pid == myPid {
                let coversScreen = screens.contains { screen in
                    intersectionArea(screen.frame, rect) > screen.frame.w * screen.frame.h * 0.7
                }
                if coversScreen { continue }
            }
            var game = false
            if let screen = screens.max(by: { intersectionArea($0.frame, rect) < intersectionArea($1.frame, rect) }),
               intersectionArea(screen.frame, rect) > 0 {
                game = isGameWindow(owner: owner, frame: rect, screen: screen)
            }
            var front = false
            if !markedFront && pid != myPid {
                front = true
                markedFront = true
            }
            windows.append(DeskWindow(
                id: intValue(item[kCGWindowNumber as String]),
                pid: pid,
                owner: owner,
                frame: rect,
                isGame: game,
                isFront: front
            ))
        }
        return windows
    }

    private static func quartzFrame(_ item: [String: Any], primaryHeight: Double) -> RectD? {
        guard let raw = item[kCGWindowBounds as String] as? NSDictionary else { return nil }
        guard let cg = CGRect(dictionaryRepresentation: raw) else { return nil }
        return appKitRect(
            fromQuartz: cg.origin.x,
            originY: cg.origin.y,
            width: cg.width,
            height: cg.height,
            primaryHeight: primaryHeight
        )
    }

    private static func intValue(_ value: Any?) -> Int {
        if let number = value as? NSNumber { return number.intValue }
        if let number = value as? Int { return number }
        return 0
    }

    private static func int32Value(_ value: Any?) -> Int32 {
        if let number = value as? NSNumber { return number.int32Value }
        if let number = value as? Int { return Int32(number) }
        return 0
    }

    private static func doubleValue(_ value: Any?, fallback: Double) -> Double {
        if let number = value as? NSNumber { return number.doubleValue }
        if let number = value as? Double { return number }
        return fallback
    }
}

struct InstalledApp {
    var name: String
    var url: URL
}

enum AppList {
    static func all() -> [InstalledApp] {
        let home = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications")
        let roots = [
            URL(fileURLWithPath: "/Applications", isDirectory: true),
            home,
            URL(fileURLWithPath: "/System/Applications", isDirectory: true),
        ]
        var seen = Set<String>()
        var apps: [InstalledApp] = []
        for root in roots {
            guard let items = try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) else { continue }
            for url in items where url.pathExtension == "app" {
                let name = url.deletingPathExtension().lastPathComponent
                let key = name.lowercased()
                if key == "stick desk" || seen.contains(key) { continue }
                seen.insert(key)
                apps.append(InstalledApp(name: name, url: url))
            }
        }
        return apps
    }

    static func best(matching query: String) -> InstalledApp? {
        let apps = all()
        guard let name = bestAppName(matching: query, names: apps.map(\.name)) else { return nil }
        return apps.first { $0.name == name }
    }

    static func randomPlayable() -> InstalledApp? {
        let apps = all()
        guard let name = pickAppToOpen(names: apps.map(\.name), unit: Double.random(in: 0..<1)) else { return nil }
        return apps.first { $0.name == name }
    }
}
