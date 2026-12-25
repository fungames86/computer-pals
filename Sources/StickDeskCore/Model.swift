import Foundation

/// macOS measures screens in points. 72 points is one inch.
public enum StickMetrics {
    public static let heightPoints: Double = 1.5 * 72
    public static let walkSpeed: Double = 120
    public static let chaseSpeed: Double = 170
    public static let edgeMargin: Double = 22
    /// One hand-reach up a window, in points.
    public static let climbStep: Double = 36
    /// How long one reach-and-pull takes.
    public static let climbStepSeconds: Double = 0.46
    /// Highest their feet can jump. About one inch. Tall windows take a climb.
    public static let jumpReach: Double = 72
}

public struct RectD: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var w: Double
    public var h: Double

    public init(x: Double, y: Double, w: Double, h: Double) {
        self.x = x
        self.y = y
        self.w = w
        self.h = h
    }

    public var minX: Double { x }
    public var maxX: Double { x + w }
    public var minY: Double { y }
    public var maxY: Double { y + h }
    public var midX: Double { x + w / 2 }
    public var midY: Double { y + h / 2 }

    public func contains(_ px: Double, _ py: Double) -> Bool {
        px >= minX && px <= maxX && py >= minY && py <= maxY
    }
}

public func intersectionArea(_ a: RectD, _ b: RectD) -> Double {
    let w = min(a.maxX, b.maxX) - max(a.minX, b.minX)
    let h = min(a.maxY, b.maxY) - max(a.minY, b.minY)
    guard w > 0, h > 0 else { return 0 }
    return w * h
}

/// Quartz window lists start at the top-left. AppKit starts at the bottom-left.
public func appKitRect(fromQuartz originX: Double, originY: Double, width: Double, height: Double, primaryHeight: Double) -> RectD {
    RectD(x: originX, y: primaryHeight - originY - height, w: width, h: height)
}

public struct StickLook: Equatable, Sendable {
    public var red: Double
    public var green: Double
    public var blue: Double
    public var hollow: Bool
    public var horns: Bool

    public init(red: Double, green: Double, blue: Double, hollow: Bool, horns: Bool) {
        self.red = red
        self.green = green
        self.blue = blue
        self.hollow = hollow
        self.horns = horns
    }
}

public enum StickKind: String, CaseIterable, Codable, Sendable, Identifiable {
    case orange, red, blue, green, yellow, purple, chosen, darkLord, victim

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .orange: return "Orange"
        case .red: return "Red"
        case .blue: return "Blue"
        case .green: return "Green"
        case .yellow: return "Yellow"
        case .purple: return "Purple"
        case .chosen: return "The Chosen One"
        case .darkLord: return "The Dark Lord"
        case .victim: return "Victim"
        }
    }

    public var look: StickLook {
        switch self {
        case .orange: return StickLook(red: 0.98, green: 0.42, blue: 0.05, hollow: false, horns: false)
        case .red: return StickLook(red: 0.90, green: 0.14, blue: 0.12, hollow: false, horns: false)
        case .blue: return StickLook(red: 0.18, green: 0.38, blue: 0.96, hollow: false, horns: false)
        case .green: return StickLook(red: 0.10, green: 0.68, blue: 0.26, hollow: false, horns: false)
        case .yellow: return StickLook(red: 0.98, green: 0.78, blue: 0.08, hollow: false, horns: false)
        case .purple: return StickLook(red: 0.56, green: 0.26, blue: 0.86, hollow: false, horns: false)
        case .chosen: return StickLook(red: 0.05, green: 0.05, blue: 0.05, hollow: true, horns: false)
        case .darkLord: return StickLook(red: 0.45, green: 0.02, blue: 0.06, hollow: false, horns: true)
        case .victim: return StickLook(red: 0.62, green: 0.64, blue: 0.68, hollow: false, horns: false)
        }
    }
}

public struct DeskScreen: Equatable, Sendable, Identifiable {
    public var id: String
    public var frame: RectD
    /// Feet stand here, just above the Dock when the Dock is on the bottom.
    public var floorY: Double
    public var isMain: Bool

    public init(id: String, frame: RectD, floorY: Double, isMain: Bool = false) {
        self.id = id
        self.frame = frame
        self.floorY = floorY
        self.isMain = isMain
    }
}

public enum FloorMove: Equatable, Sendable {
    case walk(x: Double, y: Double, direction: Double)
    case hop(fromX: Double, fromY: Double, toX: Double, toY: Double)
    case recover(x: Double, y: Double)
}

public func screen(atX x: Double, feetY y: Double, screens: [DeskScreen]) -> DeskScreen? {
    let hits = screens.filter { $0.frame.contains(x, y) }
    if let best = hits.min(by: { abs($0.floorY - y) < abs($1.floorY - y) }) {
        return best
    }
    return screens.first { x >= $0.frame.minX && x <= $0.frame.maxX && abs($0.floorY - y) < 2 }
}

public func neighbor(of screen: DeskScreen, direction: Double, screens: [DeskScreen]) -> DeskScreen? {
    let goingRight = direction >= 0
    let edge = goingRight ? screen.frame.maxX : screen.frame.minX
    var best: (DeskScreen, Double)?
    for other in screens where other.id != screen.id {
        let otherEdge = goingRight ? other.frame.minX : other.frame.maxX
        let gap = goingRight ? otherEdge - edge : edge - otherEdge
        guard gap >= -8, gap <= 80 else { continue }
        let overlap = min(screen.frame.maxY, other.frame.maxY) - max(screen.frame.minY, other.frame.minY)
        guard overlap >= 80 else { continue }
        if best == nil || gap < best!.1 {
            best = (other, gap)
        }
    }
    return best?.0
}

public func floorStep(x: Double, y: Double, direction: Double, distance: Double, screens: [DeskScreen]) -> FloorMove {
    guard !screens.isEmpty else {
        return .walk(x: x, y: y, direction: direction)
    }
    guard let here = screen(atX: x, feetY: y, screens: screens) else {
        let home = screens.first(where: { $0.isMain }) ?? screens[0]
        let mid = (home.frame.minX + home.frame.maxX) / 2
        return .recover(x: mid, y: home.floorY)
    }
    let margin = StickMetrics.edgeMargin
    let lo = here.frame.minX + margin
    let hi = here.frame.maxX - margin
    let dir = direction >= 0 ? 1.0 : -1.0
    if hi - lo < 10 {
        return .walk(x: (here.frame.minX + here.frame.maxX) / 2, y: here.floorY, direction: dir)
    }
    let next = x + dir * distance
    if next >= lo && next <= hi {
        return .walk(x: next, y: here.floorY, direction: dir)
    }
    if let other = neighbor(of: here, direction: dir, screens: screens) {
        let otherLo = other.frame.minX + margin
        let otherHi = other.frame.maxX - margin
        let toX: Double
        if otherHi <= otherLo {
            toX = (other.frame.minX + other.frame.maxX) / 2
        } else if dir > 0 {
            toX = min(max(otherLo, otherLo), otherHi)
        } else {
            toX = min(max(otherHi, otherLo), otherHi)
        }
        return .hop(fromX: x, fromY: here.floorY, toX: toX, toY: other.floorY)
    }
    return .walk(x: min(max(x, lo), hi), y: here.floorY, direction: -dir)
}

/// Drawn lines from Solid Draw. Sticks can stand on these. They are not real windows.
public let solidLineOwner = "Solid Line"

public struct ToolSpot: Equatable, Sendable {
    public var name: String
    public var frame: RectD

    public init(name: String, frame: RectD) {
        self.name = name
        self.frame = frame
    }
}

public struct SolidStroke: Equatable, Sendable {
    public var id: Int
    public var width: Double
    public var red: Double
    public var green: Double
    public var blue: Double
    public var xs: [Double]
    public var ys: [Double]

    public init(id: Int, width: Double, red: Double, green: Double, blue: Double, xs: [Double], ys: [Double]) {
        self.id = id
        self.width = width
        self.red = red
        self.green = green
        self.blue = blue
        self.xs = xs
        self.ys = ys
    }
}

/// Turns a thick drawing into floors and walls the sticks can use.
/// A long flat mark stays one floor. Other ink is grouped into short chunks
/// so a huge drawing stays a few dozen boxes per stroke, not one box every few points.
public func solidWindows(strokes: [SolidStroke]) -> [DeskWindow] {
    var made: [DeskWindow] = []
    for stroke in strokes {
        let count = min(stroke.xs.count, stroke.ys.count)
        guard count >= 2 else { continue }
        let thick = max(14.0, stroke.width)
        var arc = 0.0
        for index in 1..<count {
            arc += hypot(stroke.xs[index] - stroke.xs[index - 1], stroke.ys[index] - stroke.ys[index - 1])
        }
        guard arc >= 6 else { continue }
        let chunk = max(64.0, arc / 320.0)
        var segment = 0
        func add(_ frame: RectD) {
            guard segment < 400 else { return }
            let id = -(1_000_000 + stroke.id * 500 + segment)
            made.append(DeskWindow(id: id, pid: 0, owner: solidLineOwner, frame: frame))
            segment += 1
        }

        var index = 1
        var used = 0.0
        while index < count, segment < 400 {
            let seg = hypot(stroke.xs[index] - stroke.xs[index - 1], stroke.ys[index] - stroke.ys[index - 1])
            if seg < 0.5 || used >= seg - 0.01 {
                index += 1
                used = 0
                continue
            }
            let sx = stroke.xs[index - 1] + (stroke.xs[index] - stroke.xs[index - 1]) * (used / seg)
            let sy = stroke.ys[index - 1] + (stroke.ys[index] - stroke.ys[index - 1]) * (used / seg)
            let stepDx = stroke.xs[index] - stroke.xs[index - 1]
            let stepDy = stroke.ys[index] - stroke.ys[index - 1]
            let flatStep = abs(stepDy) <= max(18, abs(stepDx) * 0.35)
            if flatStep, seg - used >= 28 {
                var endX = stroke.xs[index]
                var endY = stroke.ys[index]
                var flatLen = seg - used
                var next = index + 1
                while next < count {
                    let dx = stroke.xs[next] - stroke.xs[next - 1]
                    let dy = stroke.ys[next] - stroke.ys[next - 1]
                    let len = hypot(dx, dy)
                    if len < 0.5 {
                        next += 1
                        continue
                    }
                    if abs(dy) > max(18, abs(dx) * 0.35) { break }
                    if abs(stroke.ys[next] - sy) > max(18, abs(stroke.xs[next] - sx) * 0.35) { break }
                    flatLen += len
                    endX = stroke.xs[next]
                    endY = stroke.ys[next]
                    next += 1
                }
                if flatLen >= 28 {
                    let line = (sy + endY) / 2
                    add(RectD(x: min(sx, endX), y: line - thick, w: max(72, abs(endX - sx)), h: thick))
                    index = next
                    used = 0
                    continue
                }
            }

            var remain = chunk
            var minX = sx
            var maxX = sx
            var minY = sy
            var maxY = sy
            var hops = 0
            while remain > 0.5, index < count, hops < 12 {
                hops += 1
                let segLen = hypot(stroke.xs[index] - stroke.xs[index - 1], stroke.ys[index] - stroke.ys[index - 1])
                let avail = segLen - used
                if avail <= 0.01 {
                    index += 1
                    used = 0
                    continue
                }
                let take = min(remain, avail)
                let t = (used + take) / segLen
                let qx = stroke.xs[index - 1] + (stroke.xs[index] - stroke.xs[index - 1]) * t
                let qy = stroke.ys[index - 1] + (stroke.ys[index] - stroke.ys[index - 1]) * t
                minX = min(minX, qx)
                maxX = max(maxX, qx)
                minY = min(minY, qy)
                maxY = max(maxY, qy)
                used += take
                remain -= take
                if used >= segLen - 0.01 {
                    index += 1
                    used = 0
                }
            }
            add(RectD(
                x: minX - thick / 2,
                y: minY - thick / 2,
                w: max(thick, maxX - minX + thick),
                h: max(thick, maxY - minY + thick)
            ))
        }
    }
    return made
}

/// The last sideways spot that does not pass through a drawing.
/// Standing on top of a line is allowed. A step that climbs back out of a line is allowed.
public func drawingStop(fromX: Double, toX: Double, feetY: Double, windows: [DeskWindow]) -> Double {
    if abs(toX - fromX) < 0.01 { return toX }
    let lo = min(fromX, toX) - 30
    let hi = max(fromX, toX) + 30
    var solids: [RectD] = []
    for window in windows where window.owner == solidLineOwner {
        let frame = window.frame
        if frame.maxX < lo || frame.minX > hi { continue }
        solids.append(frame)
    }
    return drawingStop(fromX: fromX, toX: toX, feetY: feetY, solids: solids)
}

public func drawingStop(fromX: Double, toX: Double, feetY: Double, solids: [RectD]) -> Double {
    if abs(toX - fromX) < 0.01 || solids.isEmpty { return toX }

    func hits(_ x: Double) -> Bool {
        let left = x - 11
        let right = x + 11
        let bottom = feetY + 2
        let top = feetY + 100
        for frame in solids {
            let standing = feetY >= frame.maxY - 10 && feetY <= frame.maxY + 12
            if standing { continue }
            let overlapX = min(right, frame.maxX) - max(left, frame.minX)
            let overlapY = min(top, frame.maxY) - max(bottom, frame.minY)
            if overlapX > 1, overlapY > 3 { return true }
        }
        return false
    }

    // Already standing in the ink: keep walking. Stopping here made them twitch.
    if hits(fromX) || !hits(toX) { return toX }
    var clear = fromX
    var blocked = toX
    for _ in 0..<8 {
        let mid = (clear + blocked) / 2
        if hits(mid) {
            blocked = mid
        } else {
            clear = mid
        }
    }
    return clear
}

public struct DeskWindow: Equatable, Sendable, Identifiable {
    public var id: Int
    public var pid: Int32
    public var owner: String
    public var frame: RectD
    public var isGame: Bool
    public var isFront: Bool

    public init(id: Int, pid: Int32, owner: String, frame: RectD, isGame: Bool = false, isFront: Bool = false) {
        self.id = id
        self.pid = pid
        self.owner = owner
        self.frame = frame
        self.isGame = isGame
        self.isFront = isFront
    }
}

public func isBrowserOwner(_ name: String) -> Bool {
    let n = name.lowercased()
    let keys = ["safari", "chrome", "firefox", "edge", "arc", "brave", "opera", "duckduckgo", "vivaldi", "orion", "dia"]
    return keys.contains { n.contains($0) }
}

public func isGameWindow(owner: String, frame: RectD, screen: DeskScreen) -> Bool {
    if isBrowserOwner(owner) { return false }
    let n = owner.lowercased()
    let system = [
        "finder", "system settings", "system preferences", "preview", "notes",
        "textedit", "terminal", "activity monitor", "stick desk", "stickdesk",
        "solid draw", "systemui", "control center", "dock", "spotlight",
    ]
    if system.contains(where: { n.contains($0) }) { return false }
    let hints = [
        "minecraft", "roblox", "steam", "heroic", "fortnite", "rocket league",
        "prism", "lunar", "badlion", "osu!", "terraria", "stardew", "cuphead",
        "celeste", "among us", "dolphin", "ryujinx", "openemu", "epic games",
    ]
    if hints.contains(where: { n.contains($0) }) { return true }
    let screenArea = screen.frame.w * screen.frame.h
    guard screenArea > 1 else { return false }
    let area = frame.w * frame.h
    return area > screenArea * 0.72 && frame.h > screen.frame.h * 0.72
}

public struct ClimbJob: Equatable, Sendable {
    public var windowID: Int
    public var edgeX: Double
    public var fromY: Double
    public var toY: Double
    public var minX: Double
    public var maxX: Double
    public var game: Bool
    /// Window rectangle when they grabbed on. A move or resize drops them.
    public var frame: RectD

    public init(windowID: Int, edgeX: Double, fromY: Double, toY: Double, minX: Double, maxX: Double, game: Bool, frame: RectD) {
        self.windowID = windowID
        self.edgeX = edgeX
        self.fromY = fromY
        self.toY = toY
        self.minX = minX
        self.maxX = maxX
        self.game = game
        self.frame = frame
    }
}

public func windowMoved(_ window: DeskWindow, from frame: RectD, margin: Double = 28) -> Bool {
    let now = window.frame
    return abs(now.minX - frame.minX) > margin
        || abs(now.minY - frame.minY) > margin
        || abs(now.maxX - frame.maxX) > margin
        || abs(now.maxY - frame.maxY) > margin
}

public enum ClimbPlanner {
    /// A jump lands on the window's bottom. The side is only grabbable when it already crosses their body.
    public static func job(for window: DeskWindow, approachX: Double, feetY: Double, screens: [DeskScreen]) -> ClimbJob? {
        let overlaps = screens.compactMap { screen -> (DeskScreen, Double)? in
            let area = intersectionArea(screen.frame, window.frame)
            return area > 0 ? (screen, area) : nil
        }
        guard let screen = overlaps.max(by: { $0.1 < $1.1 })?.0 else { return nil }
        let top = window.frame.maxY
        let sill = window.frame.minY
        guard top > feetY + 48 else { return nil }
        guard top < screen.frame.maxY - 30 else { return nil }
        guard window.frame.w > 100, window.frame.h > 80 else { return nil }
        let minX = window.frame.minX + 18
        let maxX = window.frame.maxX - 18
        guard maxX - minX > 24 else { return nil }
        let gap = sill - feetY
        let fromY: Double
        if gap > 12 {
            guard gap <= StickMetrics.jumpReach else { return nil }
            fromY = sill
        } else if sill <= feetY + 12 {
            fromY = max(feetY, screen.floorY)
        } else {
            return nil
        }
        let left = window.frame.minX
        let right = window.frame.maxX
        let edge = abs(approachX - left) <= abs(approachX - right) ? left : right
        return ClimbJob(
            windowID: window.id,
            edgeX: edge,
            fromY: fromY,
            toY: top,
            minX: minX,
            maxX: maxX,
            game: window.isGame,
            frame: window.frame
        )
    }

    /// The closest window they can actually reach from here. A higher one waits until they have a step.
    public static func nearest(x: Double, y: Double, screens: [DeskScreen], windows: [DeskWindow]) -> ClimbJob? {
        guard let here = screen(atX: x, feetY: y, screens: screens) else { return nil }
        var best: (Double, ClimbJob)?
        for window in windows {
            guard let job = job(for: window, approachX: x, feetY: y, screens: screens) else { continue }
            let overlapsHere = intersectionArea(here.frame, window.frame) > 0
            guard overlapsHere else { continue }
            let dist = abs(x - job.edgeX) + abs(y - job.fromY) * 0.25
            guard dist < 1400 else { continue }
            if best == nil || dist < best!.0 {
                best = (dist, job)
            }
        }
        return best?.1
    }
}

/// Highest surface under their feet: a window top, or the screen floor.
public func landingBelow(x: Double, y: Double, screens: [DeskScreen], windows: [DeskWindow], ignoring: Int?) -> (y: Double, window: DeskWindow?)? {
    var bestY = -Double.greatestFiniteMagnitude
    var bestWindow: DeskWindow?
    var found = false
    for screen in screens where x >= screen.frame.minX && x <= screen.frame.maxX && screen.floorY < y - 4 {
        if screen.floorY >= bestY {
            bestY = screen.floorY
            bestWindow = nil
            found = true
        }
    }
    for window in windows where window.id != ignoring {
        let top = window.frame.maxY
        guard top < y - 8 else { continue }
        guard x >= window.frame.minX + 8, x <= window.frame.maxX - 8 else { continue }
        guard top > bestY else { continue }
        bestY = top
        bestWindow = window
        found = true
    }
    guard found else { return nil }
    return (bestY, bestWindow)
}

public enum SocialStyle: Equatable, Sendable {
    case wave, highFive, spar
}

public struct StepBend: Equatable, Sendable {
    public var thighA: Double
    public var shinA: Double
    public var thighB: Double
    public var shinB: Double
    /// How far to lower the hips so the lower foot meets the ground.
    public var drop: Double

    public init(thighA: Double, shinA: Double, thighB: Double, shinB: Double, drop: Double) {
        self.thighA = thighA
        self.shinA = shinA
        self.thighB = thighB
        self.shinB = shinB
        self.drop = drop
    }
}

/// Side-view step. A positive angle swings a limb forward. The knee stays in front of the shin.
public func stepBend(step: Double, swing: Double, lift: Double) -> StepBend {
    func leg(_ s: Double) -> (Double, Double) {
        let thigh = s * swing
        let fold = 0.06 + max(0, -s) * lift
        let shin = max(-1.0, min(1.05, thigh - fold))
        return (thigh, shin)
    }
    let front = leg(step)
    let back = leg(-step)
    func depth(_ thigh: Double, _ shin: Double) -> Double {
        cos(thigh) * 22.88 + cos(shin) * 21.12
    }
    let lowest = max(depth(front.0, front.1), depth(back.0, back.1))
    return StepBend(
        thighA: front.0, shinA: front.1, thighB: back.0, shinB: back.1,
        drop: max(0, 44 - lowest)
    )
}

public struct SitBend: Equatable, Sendable {
    public var thighA: Double
    public var shinA: Double
    public var thighB: Double
    public var shinB: Double
    /// How far to lower the hips so the bottom meets the ground.
    public var drop: Double
    /// Side offset of the shoulders. Zero keeps the back upright.
    public var lean: Double

    public init(thighA: Double, shinA: Double, thighB: Double, shinB: Double, drop: Double, lean: Double) {
        self.thighA = thighA
        self.shinA = shinA
        self.thighB = thighB
        self.shinB = shinB
        self.drop = drop
        self.lean = lean
    }
}

/// Floor sit. The back stays upright, both knees point up, and the bottom rests on the ground.
public func sitBend() -> SitBend {
    SitBend(
        thighA: 2.31, shinA: 0.60,
        thighB: 2.49, shinB: 0.30,
        drop: 42, lean: 0
    )
}

public struct CreepBend: Equatable, Sendable {
    public var thighA: Double
    public var shinA: Double
    public var thighB: Double
    public var shinB: Double
    public var armA: Double
    public var elbowA: Double
    public var armB: Double
    public var elbowB: Double
    /// How far to lower the hips. A creep keeps the body near the ground.
    public var drop: Double
    /// Shoulders forward of the hips, so the back stays low.
    public var lean: Double
    /// Shoulder height above the hips. Small means the back stays down.
    public var spine: Double

    public init(
        thighA: Double, shinA: Double, thighB: Double, shinB: Double,
        armA: Double, elbowA: Double, armB: Double, elbowB: Double,
        drop: Double, lean: Double, spine: Double
    ) {
        self.thighA = thighA
        self.shinA = shinA
        self.thighB = thighB
        self.shinB = shinB
        self.armA = armA
        self.elbowA = elbowA
        self.armB = armB
        self.elbowB = elbowB
        self.drop = drop
        self.lean = lean
        self.spine = spine
    }
}

public struct SprawlBend: Equatable, Sendable {
    public var thighA: Double
    public var shinA: Double
    public var thighB: Double
    public var shinB: Double
    public var armA: Double
    public var elbowA: Double
    public var armB: Double
    public var elbowB: Double
    /// How far to lower the hips onto the ground.
    public var drop: Double
    /// Shoulders out along the ground. A sit keeps this at zero.
    public var lean: Double
    /// Shoulder height above the hips. Near zero means the back is flat.
    public var spine: Double
    /// Head center above the shoulder. A standing neck is taller than this.
    public var headLift: Double
    /// Head center past the shoulder, along the body.
    public var headX: Double

    public init(
        thighA: Double, shinA: Double, thighB: Double, shinB: Double,
        armA: Double, elbowA: Double, armB: Double, elbowB: Double,
        drop: Double, lean: Double, spine: Double, headLift: Double, headX: Double
    ) {
        self.thighA = thighA
        self.shinA = shinA
        self.thighB = thighB
        self.shinB = shinB
        self.armA = armA
        self.elbowA = elbowA
        self.armB = armB
        self.elbowB = elbowB
        self.drop = drop
        self.lean = lean
        self.spine = spine
        self.headLift = headLift
        self.headX = headX
    }
}

/// Lying flat. The back stays down and both legs stretch out, so it is not a sit.
public func sprawlBend() -> SprawlBend {
    SprawlBend(
        thighA: -1.55, shinA: -1.48,
        thighB: -1.40, shinB: -1.68,
        armA: 1.50, elbowA: 0.10,
        armB: -1.60, elbowB: 0.10,
        drop: 39, lean: 32, spine: 1,
        headLift: 9, headX: 12
    )
}

/// A low creep. Both knees stay in front of the shins, and the body stays near the ground.
public func creepBend(step: Double) -> CreepBend {
    let s = max(-1, min(1, step))
    let hip = 16.0
    func shin(for thigh: Double) -> Double {
        let kneeY = hip - cos(thigh) * 22.88
        let cosShin = max(-1, min(1, kneeY / 21.12))
        return -acos(cosShin)
    }
    let thighA = 1.05 + s * 0.18
    let thighB = 0.95 - s * 0.12
    return CreepBend(
        thighA: thighA, shinA: shin(for: thighA),
        thighB: thighB, shinB: shin(for: thighB),
        armA: 0.55 + s * 0.10, elbowA: 0.35 - s * 0.10,
        armB: 0.50 - s * 0.10, elbowB: 0.40 + s * 0.10,
        drop: 44 - hip, lean: 30, spine: 8
    )
}

public struct LookBend: Equatable, Sendable {
    public var thighA: Double
    public var shinA: Double
    public var thighB: Double
    public var shinB: Double
    public var armA: Double
    public var elbowA: Double
    public var armB: Double
    public var elbowB: Double
    /// How far to lower the hips so both feet meet the ground.
    public var drop: Double
    /// Side offset of the shoulders. Zero keeps the look facing straight.
    public var lean: Double

    public init(
        thighA: Double, shinA: Double, thighB: Double, shinB: Double,
        armA: Double, elbowA: Double, armB: Double, elbowB: Double,
        drop: Double, lean: Double
    ) {
        self.thighA = thighA
        self.shinA = shinA
        self.thighB = thighB
        self.shinB = shinB
        self.armA = armA
        self.elbowA = elbowA
        self.armB = armB
        self.elbowB = elbowB
        self.drop = drop
        self.lean = lean
    }
}

/// Standing look. One arm is a straight stick up to the forehead. The other hangs down.
public func lookBend() -> LookBend {
    let thighA = 0.06
    let thighB = -0.05
    func reach(_ thigh: Double) -> Double {
        cos(thigh) * 22.88 + 21.12
    }
    let hip = min(reach(thighA), reach(thighB))
    func shin(for thigh: Double) -> Double {
        let kneeY = hip - cos(thigh) * 22.88
        let cosShin = max(-1.0, min(1.0, kneeY / 21.12))
        let mag = acos(cosShin)
        return thigh >= 0 ? mag : -mag
    }
    return LookBend(
        thighA: thighA, shinA: shin(for: thighA),
        thighB: thighB, shinB: shin(for: thighB),
        armA: 2.87, elbowA: 0,
        armB: 0.20, elbowB: 0.10,
        drop: 44 - hip, lean: 0
    )
}

public struct ReachBend: Equatable, Sendable {
    public var thighA: Double
    public var shinA: Double
    public var thighB: Double
    public var shinB: Double
    public var armA: Double
    public var elbowA: Double
    public var armB: Double
    public var elbowB: Double
    /// How far to lower the hips. The feet still meet the window top.
    public var drop: Double
    /// Shoulders forward of the hips, over the edge.
    public var lean: Double
    /// Shoulder height above the hips. Short, so the helping arm can point down.
    public var spine: Double

    public init(
        thighA: Double, shinA: Double, thighB: Double, shinB: Double,
        armA: Double, elbowA: Double, armB: Double, elbowB: Double,
        drop: Double, lean: Double, spine: Double
    ) {
        self.thighA = thighA
        self.shinA = shinA
        self.thighB = thighB
        self.shinB = shinB
        self.armA = armA
        self.elbowA = elbowA
        self.armB = armB
        self.elbowB = elbowB
        self.drop = drop
        self.lean = lean
        self.spine = spine
    }
}

/// Helping reach. One straight arm points down over the edge. Both feet stay on the window top.
public func reachBend() -> ReachBend {
    let thighA = 1.25
    let thighB = 1.05
    let hip = 24.0
    func shin(for thigh: Double) -> Double {
        let kneeY = hip - cos(thigh) * 22.88
        let cosShin = max(-1.0, min(1.0, kneeY / 21.12))
        return acos(cosShin)
    }
    return ReachBend(
        thighA: thighA, shinA: shin(for: thighA),
        thighB: thighB, shinB: shin(for: thighB),
        armA: 0.10, elbowA: 0,
        armB: 2.80, elbowB: 0.10,
        drop: 44 - hip, lean: 22, spine: 6
    )
}

public struct EdgeSitBend: Equatable, Sendable {
    public var thighA: Double
    public var shinA: Double
    public var thighB: Double
    public var shinB: Double
    /// How far to lower the hips so the bottom meets the window top.
    public var drop: Double
    /// Side offset of the shoulders. Zero keeps the seat on the sill.
    public var lean: Double

    public init(thighA: Double, shinA: Double, thighB: Double, shinB: Double, drop: Double, lean: Double) {
        self.thighA = thighA
        self.shinA = shinA
        self.thighB = thighB
        self.shinB = shinB
        self.drop = drop
        self.lean = lean
    }
}

/// Sitting on a window edge. The bottom stays on the top, and both legs hang down over the side.
public func edgeSitBend() -> EdgeSitBend {
    EdgeSitBend(
        thighA: 0.22, shinA: 0.16,
        thighB: 0.38, shinB: 0.24,
        drop: 40, lean: 0
    )
}

public struct WaveBend: Equatable, Sendable {
    public var thighA: Double
    public var shinA: Double
    public var thighB: Double
    public var shinB: Double
    public var armA: Double
    public var elbowA: Double
    public var armB: Double
    public var elbowB: Double
    /// How far to lower the hips so both feet meet the ground.
    public var drop: Double
    /// Side offset of the shoulders. Zero keeps the wave standing straight.
    public var lean: Double

    public init(
        thighA: Double, shinA: Double, thighB: Double, shinB: Double,
        armA: Double, elbowA: Double, armB: Double, elbowB: Double,
        drop: Double, lean: Double
    ) {
        self.thighA = thighA
        self.shinA = shinA
        self.thighB = thighB
        self.shinB = shinB
        self.armA = armA
        self.elbowA = elbowA
        self.armB = armB
        self.elbowB = elbowB
        self.drop = drop
        self.lean = lean
    }
}

/// A standing wave. One arm is a straight stick up. The other stays down, and both feet stay on the ground.
public func waveBend(step: Double) -> WaveBend {
    let s = max(-1, min(1, step))
    let thighA = 0.08 * s
    let thighB = -0.06 * s
    func reach(_ thigh: Double) -> Double {
        cos(thigh) * 22.88 + 21.12
    }
    let hip = min(reach(thighA), reach(thighB))
    func shin(for thigh: Double) -> Double {
        let kneeY = hip - cos(thigh) * 22.88
        let cosShin = max(-1.0, min(1.0, kneeY / 21.12))
        let mag = acos(cosShin)
        return thigh >= 0 ? mag : -mag
    }
    return WaveBend(
        thighA: thighA, shinA: shin(for: thighA),
        thighB: thighB, shinB: shin(for: thighB),
        armA: 2.85 + s * 0.12, elbowA: 0,
        armB: 0.18, elbowB: 0.08,
        drop: 44 - hip, lean: 0
    )
}

public enum StickPose: Equatable, Sendable {
    case walk, climb, hop, wave, highFive, spar, cheer, watch, mantle, dangle, draw
    case sit, sprawl, creep, run, wall, ceiling, edgeSit, look, reach
    case fall, shoot
}

public struct PlayWish: Equatable, Sendable {
    public var buddyID: Int
    /// 0 means go play a game that is already open. 1 means look something up. 2 means open an app.
    public var kind: Int

    public init(buddyID: Int, kind: Int) {
        self.buddyID = buddyID
        self.kind = kind
    }
}

/// A hoop that slides out from the side of the screen.
public struct Hoop: Equatable, Sendable {
    public var anchorX: Double
    public var inward: Double
    public var floorY: Double
    public var slide: Double
    public var until: Double
    public var away: Bool

    public var x: Double { anchorX + inward * 160 * slide }
    public var rimY: Double { floorY + 128 }

    public init(anchorX: Double, inward: Double, floorY: Double, slide: Double, until: Double, away: Bool) {
        self.anchorX = anchorX
        self.inward = inward
        self.floorY = floorY
        self.slide = slide
        self.until = until
        self.away = away
    }
}

public struct GameBall: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var vx: Double
    public var vy: Double
    /// True while the ball is in the air on a shot. False while they dribble it.
    public var shooting: Bool
    public var spin: Double

    public init(x: Double, y: Double, vx: Double, vy: Double, shooting: Bool = false, spin: Double = 0) {
        self.x = x
        self.y = y
        self.vx = vx
        self.vy = vy
        self.shooting = shooting
        self.spin = spin
    }
}

public struct Pointer: Equatable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

public struct Pencil: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var carrier: Int?

    public init(x: Double, y: Double, carrier: Int? = nil) {
        self.x = x
        self.y = y
        self.carrier = carrier
    }
}

public struct InkStroke: Equatable, Sendable {
    public var xs: [Double]
    public var ys: [Double]
    public var red: Double
    public var green: Double
    public var blue: Double
    public var born: Double
    public var owner: Int

    public init(xs: [Double], ys: [Double], red: Double, green: Double, blue: Double, born: Double, owner: Int) {
        self.xs = xs
        self.ys = ys
        self.red = red
        self.green = green
        self.blue = blue
        self.born = born
        self.owner = owner
    }
}

/// They draw when you have given them a pencil.
public func canDoodle(hasPencil: Bool) -> Bool {
    hasPencil
}

public func isMinecraftLauncher(_ name: String) -> Bool {
    name.lowercased().contains("minecraft")
}

public struct CarryBlock: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var carrier: Int?
    /// Blocks they can place after mining.
    public var stock: Int

    public init(x: Double, y: Double, carrier: Int? = nil, stock: Int = 0) {
        self.x = x
        self.y = y
        self.carrier = carrier
        self.stock = stock
    }
}

public struct BuiltCube: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var born: Double

    public init(x: Double, y: Double, born: Double) {
        self.x = x
        self.y = y
        self.born = born
    }
}

public func isDrawingTool(_ name: String) -> Bool {
    let n = name.lowercased()
    let keys = [
        "freeform", "preview", "paint", "sketch", "photoshop", "procreate",
        "pixelmator", "krita", "concepts", "gimp", "affinity", "clip studio",
    ]
    return keys.contains { n.contains($0) }
}

/// A short doodle in front of the stick. `step` walks along the shape.
public func doodleOffset(kind: Int, step: Int) -> (x: Double, y: Double) {
    let t = Double(step)
    switch kind % 5 {
    case 0:
        return (sin(t * 0.55) * 34, 62 + cos(t * 0.35) * 16)
    case 1:
        let angle = t * 0.28
        return (cos(angle) * 24, 68 + sin(angle) * 24)
    case 2:
        let edge = Int(t / 12) % 4
        let u = t.truncatingRemainder(dividingBy: 12) / 12
        switch edge {
        case 0: return (-20 + 40 * u, 52)
        case 1: return (20, 52 + 36 * u)
        case 2: return (20 - 40 * u, 88)
        default: return (-20, 88 - 36 * u)
        }
    case 3:
        let angle = t * 0.55
        let radius = Int(t) % 2 == 0 ? 8.0 : 26.0
        return (cos(angle) * radius, 70 + sin(angle) * radius)
    default:
        return (Int(t) % 2 == 0 ? -18 : 18, 58 + t * 0.35)
    }
}

public struct ClimbSample: Equatable, Sendable {
    public var y: Double
    /// 0...1 inside the current reach. During the haul, 0...1 is the press and 1...2 is the vault onto the top.
    public var cycle: Double
    public var leadLeft: Bool
    public var mantle: Bool
    /// 0 hugs the outside of the frame. 1 is standing on top.
    public var overEdge: Double
    public var finished: Bool

    public init(y: Double, cycle: Double, leadLeft: Bool, mantle: Bool, overEdge: Double, finished: Bool) {
        self.y = y
        self.cycle = cycle
        self.leadLeft = leadLeft
        self.mantle = mantle
        self.overEdge = overEdge
        self.finished = finished
    }
}

/// Climbing is a pause, a reach, then a pull. The last bit is a haul onto the top.
public func sampleClimb(fromY: Double, toY: Double, elapsed: Double) -> ClimbSample {
    let rise = max(0, toY - fromY)
    if rise < 1 || elapsed < 0 {
        return ClimbSample(y: toY, cycle: 1, leadLeft: true, mantle: false, overEdge: 1, finished: true)
    }
    let haul = min(78, rise)
    let stepped = rise - haul
    let stepSize = StickMetrics.climbStep
    let steps = stepped <= 1 ? 0 : Int(ceil(stepped / stepSize))
    let climbTime = Double(steps) * StickMetrics.climbStepSeconds
    let pressDist = min(32, haul)
    let vaultDist = haul - pressDist
    let pressTime = haul > 8 ? 0.36 : 0
    let vaultTime = vaultDist > 6 ? 0.30 : 0
    let mantleTime = pressTime + vaultTime
    if elapsed >= climbTime + mantleTime {
        return ClimbSample(y: toY, cycle: 2, leadLeft: true, mantle: false, overEdge: 1, finished: true)
    }
    if elapsed >= climbTime {
        let into = elapsed - climbTime
        if into < pressTime || vaultTime == 0 {
            let u = pressTime <= 0 ? 1 : into / pressTime
            let s = u * u * (3 - 2 * u)
            return ClimbSample(
                y: fromY + stepped + pressDist * s,
                cycle: u,
                leadLeft: true,
                mantle: true,
                overEdge: 0,
                finished: false
            )
        }
        let u = min(1, (into - pressTime) / vaultTime)
        let s = u * u * (3 - 2 * u)
        return ClimbSample(
            y: fromY + stepped + pressDist + vaultDist * s,
            cycle: 1 + u,
            leadLeft: true,
            mantle: true,
            overEdge: s,
            finished: false
        )
    }
    let index = min(steps - 1, Int(elapsed / StickMetrics.climbStepSeconds))
    let u = elapsed / StickMetrics.climbStepSeconds - Double(index)
    let base = fromY + min(stepped, Double(index) * stepSize)
    let dest = fromY + min(stepped, Double(index + 1) * stepSize)
    let pullStart = 0.40
    let y: Double
    if u < pullStart {
        y = base
    } else {
        let p = min(1, (u - pullStart) / (1 - pullStart))
        let s = p * p * (3 - 2 * p)
        y = base + (dest - base) * s
    }
    return ClimbSample(y: min(y, toY), cycle: u, leadLeft: index % 2 == 0, mantle: false, overEdge: 0, finished: false)
}

public struct ClimbLimbs: Equatable, Sendable {
    public var legA: Double
    public var legB: Double
    public var armA: Double
    public var armB: Double
    public var holdLegA: Bool
    public var holdLegB: Bool
    public var holdArmA: Bool
    public var holdArmB: Bool

    public init(legA: Double, legB: Double, armA: Double, armB: Double, holdLegA: Bool, holdLegB: Bool, holdArmA: Bool, holdArmB: Bool) {
        self.legA = legA
        self.legB = legB
        self.armA = armA
        self.armB = armB
        self.holdLegA = holdLegA
        self.holdLegB = holdLegB
        self.holdArmA = holdArmA
        self.holdArmB = holdArmB
    }
}

/// Limb angles for one climb beat. The gripping hand stays on its hold while the body rises.
public func climbLimbs(cycle: Double, leadLeft: Bool, mantle: Bool) -> ClimbLimbs {
    if mantle {
        if cycle <= 1 {
            let u = min(1, max(0, cycle))
            let s = u * u * (3 - 2 * u)
            let arm = acos(min(1, s))
            let hook = 0.25 + 1.15 * s
            return ClimbLimbs(
                legA: hook, legB: 0.18, armA: arm, armB: max(0.15, arm - 0.12),
                holdLegA: s > 0.25, holdLegB: false, holdArmA: true, holdArmB: true
            )
        }
        let v = min(1, max(0, cycle - 1))
        let arm = 0.55 * (1 - v) + 0.25
        return ClimbLimbs(
            legA: 1.2 * (1 - v) + 0.12, legB: 0.16, armA: arm, armB: arm + 0.08,
            holdLegA: false, holdLegB: false, holdArmA: v < 0.35, holdArmB: v < 0.35
        )
    }
    let u = min(1, max(0, cycle))
    let pull: Double = u < 0.40 ? 0 : min(1, (u - 0.40) / 0.60)
    let s = pull * pull * (3 - 2 * pull)
    let highCos = -30.0 / 32.0
    let highArm = acos(highCos)
    let armDrop = StickMetrics.climbStep / 32.0
    let leadArm = acos(max(-1, min(1, highCos + armDrop * s)))
    let lowArm = acos(max(-1, min(1, highCos + armDrop)))
    let reachingArm = lowArm + (highArm - lowArm) * s
    let footCos = 0.161
    let footHigh = acos(footCos)
    let footDrop = StickMetrics.climbStep / 44.0
    let leadFoot = acos(max(-1, min(1, footCos + footDrop * s)))
    let lowFoot = acos(max(-1, min(1, footCos + footDrop)))
    let reachingFoot = lowFoot + (footHigh - lowFoot) * s
    let holding = s < 0.08
    let grabbed = s > 0.92
    if leadLeft {
        return ClimbLimbs(
            legA: leadFoot, legB: reachingFoot, armA: leadArm, armB: reachingArm,
            holdLegA: true, holdLegB: holding, holdArmA: true, holdArmB: holding || grabbed
        )
    }
    return ClimbLimbs(
        legA: reachingFoot, legB: leadFoot, armA: reachingArm, armB: leadArm,
        holdLegA: holding, holdLegB: true, holdArmA: holding || grabbed, holdArmB: true
    )
}

public enum AfterJump: Equatable, Sendable {
    case climb(ClimbJob)
    case hang(Hangout)
    /// Hang from the bottom of a window. The body is below the sill.
    case under(windowID: Int, until: Double, frame: RectD)
}

public enum BuddyMode: Equatable, Sendable {
    case wander
    case hop(fromX: Double, fromY: Double, toX: Double, toY: Double, t: Double)
    /// A short jump. The top of the jump is the landing, never higher.
    case jump(fromX: Double, fromY: Double, toX: Double, toY: Double, t: Double, next: AfterJump)
    case seek(targetX: Double, job: ClimbJob)
    case climb(ClimbJob, t: Double)
    case ledge(ClimbJob, stay: Double)
    case social(partner: Int, style: SocialStyle, until: Double)
    case chase(leader: Int, until: Double)
    case cheer(until: Double)
    /// Standing in an app or game, playing or watching.
    case hangout(Hangout)
    /// Dropping onto the next window top or the floor. `left` is the window that gave way.
    case fall(speed: Double, left: Int?)
    /// You are holding them with the mouse.
    case held
    /// They grabbed the pointer and are hanging on it.
    case onPointer
    case chasePointer(until: Double)
    /// Punching a window or another thing on the desk.
    case brawl(windowID: Int, until: Double, punching: Bool)
    case fetchPencil
    case draw(until: Double, kind: Int, step: Int)
    /// Still holding the pencil between doodles.
    case holdPencil(until: Double)
    /// Walking to the Minecraft launcher, or to a block on the floor. A negative id means the loose block.
    case fetchBlock(windowID: Int)
    case mine(until: Double)
    case build(until: Double, placed: Int)
    case sit(until: Double)
    case sprawl(until: Double)
    case creep(until: Double)
    case run(until: Double)
    case look(until: Double)
    /// Slips off the side of the screen, then pops back out.
    case pop(edgeX: Double, floorY: Double, inward: Double, until: Double, hiding: Bool)
    /// Stops, turns, and then walks the other way.
    case aboutFace(until: Double, face: Double)
    /// Playing with the hoop that slides out from the side.
    case hoop(until: Double)
    /// Climbing the side of the screen. Direction picks the left or right edge.
    case wall(until: Double)
    /// Walking upside down along the top of the screen.
    case ceiling(until: Double)
    /// Sitting on the side of a window with legs over the edge.
    case edgeSit(windowID: Int, until: Double, frame: RectD)
    /// Hanging from the bottom edge of a window.
    case under(windowID: Int, until: Double, frame: RectD)
    /// A little hop when they hit the floor.
    case bounce(until: Double)
    /// Reaching down to help a friend onto the same window.
    case pull(partner: Int, until: Double, windowID: Int, frame: RectD)
}

public struct Hangout: Equatable, Sendable {
    public var windowID: Int
    public var minX: Double
    public var maxX: Double
    public var y: Double
    public var until: Double
    public var playing: Bool
    public var frame: RectD

    public init(windowID: Int, minX: Double, maxX: Double, y: Double, until: Double, playing: Bool, frame: RectD) {
        self.windowID = windowID
        self.minX = minX
        self.maxX = maxX
        self.y = y
        self.until = until
        self.playing = playing
        self.frame = frame
    }
}

/// What to go back to after a hop onto another screen.
public enum Resume: Equatable, Sendable {
    case seek(targetX: Double, job: ClimbJob)
    case chase(leader: Int, until: Double)
}

public struct Buddy: Equatable, Sendable, Identifiable {
    public var id: Int
    public var kind: StickKind
    public var x: Double
    public var y: Double
    public var direction: Double
    public var phase: Double
    public var mode: BuddyMode
    public var pose: StickPose
    public var lift: Double
    public var speech: String
    public var speechUntil: Double
    public var nextIdea: Double
    public var soloUntil: Double
    public var resume: Resume?
    /// A window they are trying to reach without leaping the whole way.
    public var outing: Hangout?
    /// Horizontal speed while they are falling, from a mouse fling.
    public var vx: Double

    public init(
        id: Int,
        kind: StickKind,
        x: Double,
        y: Double,
        direction: Double,
        phase: Double = 0,
        mode: BuddyMode = .wander,
        pose: StickPose = .walk,
        lift: Double = 0,
        speech: String = "",
        speechUntil: Double = 0,
        nextIdea: Double = 0,
        soloUntil: Double = 0,
        resume: Resume? = nil,
        outing: Hangout? = nil,
        vx: Double = 0
    ) {
        self.id = id
        self.kind = kind
        self.x = x
        self.y = y
        self.direction = direction
        self.phase = phase
        self.mode = mode
        self.pose = pose
        self.lift = lift
        self.speech = speech
        self.speechUntil = speechUntil
        self.nextIdea = nextIdea
        self.soloUntil = soloUntil
        self.resume = resume
        self.outing = outing
        self.vx = vx
    }
}

public enum SearchAnswer: Equatable, Sendable {
    case open(url: String)
    case nope(message: String)
}

public func kidSearch(_ raw: String) -> SearchAnswer {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.isEmpty {
        return .nope(message: "Type something to look up.")
    }
    if trimmed.count > 80 {
        return .nope(message: "That one's too long. Try a shorter search.")
    }
    let lower = trimmed.lowercased()
    let phrases = ["kill myself", "child porn", "no clothes", "without clothes", "how to make a bomb"]
    if phrases.contains(where: { lower.contains($0) }) {
        return .nope(message: "Let's search something else.")
    }
    let blocked: Set<String> = [
        "porn", "porno", "xxx", "nsfw", "nude", "nudes", "naked", "sex", "sexy",
        "hentai", "boobs", "penis", "vagina", "dick", "cock", "pussy", "horny",
        "onlyfans", "pornhub", "xvideos", "gore", "suicide", "selfharm",
        "cocaine", "heroin", "meth", "fentanyl",
    ]
    let tokens = lower.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
    if tokens.contains(where: { blocked.contains($0) }) || lower.contains("xxx") {
        return .nope(message: "Let's search something else.")
    }
    var allowed = CharacterSet.urlQueryAllowed
    allowed.remove(charactersIn: "&+=?#")
    let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
    if encoded.isEmpty {
        return .nope(message: "Type something to look up.")
    }
    return .open(url: "https://duckduckgo.com/?q=\(encoded)&kp=-2")
}

public let lookUpIdeas: [String] = [
    "minecraft", "alan becker", "roblox", "funny cats", "space",
    "how to draw a dragon", "pokemon", "mario", "best games",
    "volcanoes", "dinosaurs", "rocket league", "cool science",
    "music videos", "lego builds", "ocean animals",
]

/// Prefer a game that is installed. Otherwise pick any normal app.
public func pickAppToOpen(names: [String], unit: Double) -> String? {
    let skip = ["stick desk", "solid draw", "system settings", "system preferences"]
    let usable = names.filter { name in
        let n = name.lowercased()
        return !skip.contains(where: { n == $0 })
    }
    let sample = DeskScreen(id: "s", frame: RectD(x: 0, y: 0, w: 100, h: 100), floorY: 0)
    let tiny = RectD(x: 0, y: 0, w: 10, h: 10)
    let games = usable.filter { isGameWindow(owner: $0, frame: tiny, screen: sample) }
    let pool = (games.isEmpty ? usable : games).sorted()
    guard !pool.isEmpty else { return nil }
    let clamped = min(max(unit, 0), 0.999)
    let index = min(pool.count - 1, Int(clamped * Double(pool.count)))
    return pool[index]
}

public func hangSpot(for window: DeskWindow, screens: [DeskScreen]) -> (minX: Double, maxX: Double, y: Double)? {
    let overlaps = screens.compactMap { screen -> (DeskScreen, Double)? in
        let area = intersectionArea(screen.frame, window.frame)
        return area > 0 ? (screen, area) : nil
    }
    guard let screen = overlaps.max(by: { $0.1 < $1.1 })?.0 else { return nil }
    let minX = max(window.frame.minX + 28, screen.frame.minX + StickMetrics.edgeMargin)
    let maxX = min(window.frame.maxX - 28, screen.frame.maxX - StickMetrics.edgeMargin)
    guard maxX - minX > 24 else { return nil }
    let y = window.frame.minY <= screen.floorY + 48 ? screen.floorY : window.frame.minY
    return (minX, maxX, y)
}

public func bestAppName(matching raw: String, names: [String]) -> String? {
    let query = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    guard !query.isEmpty else { return nil }
    var bestScore = Int.min
    var best: String?
    for name in names {
        let n = name.lowercased()
        let score: Int
        if n == query {
            score = 300 - name.count
        } else if n.hasPrefix(query) {
            score = 200 - name.count
        } else if n.contains(query) {
            score = 100 - name.count
        } else {
            continue
        }
        if score > bestScore {
            bestScore = score
            best = name
        }
    }
    return best
}
