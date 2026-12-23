import AppKit
import StickDeskCore

/// Each stick gets a small window, so the rest of the screen stays clickable.
final class StickCanvas: NSView {
    var buddy: Buddy?
    /// Feet sit here inside the window. The hop lifts the body above this point.
    let feet = CGPoint(x: 130, y: 12)

    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        guard let buddy else { return }
        let shadow = NSBezierPath(ovalIn: CGRect(x: feet.x - 16, y: feet.y - 3, width: 32, height: 7))
        NSColor.black.withAlphaComponent(0.28).setFill()
        shadow.fill()

        let origin = CGPoint(x: feet.x, y: feet.y + CGFloat(buddy.lift))
        let look = buddy.kind.look
        let color = NSColor(calibratedRed: look.red, green: look.green, blue: look.blue, alpha: 1)
        let facing: CGFloat = buddy.direction >= 0 ? 1 : -1
        let phase = CGFloat(buddy.phase)
        let climbing = buddy.pose == .climb || buddy.pose == .mantle
        let hug: CGFloat = climbing ? 6 * facing : 0
        let hip = CGPoint(x: origin.x + hug * 0.35, y: origin.y + 44)
        let shoulder = CGPoint(x: origin.x + hug, y: origin.y + 78)
        let headCenter = CGPoint(x: origin.x + hug * 0.7, y: origin.y + 93)
        let limbs = posedLimbs(pose: buddy.pose, phase: phase)
        strokeLimb(from: hip, swing: limbs.legA, length: 44, facing: facing, color: color, grip: limbs.holdLegA)
        strokeLimb(from: hip, swing: limbs.legB, length: 44, facing: facing, color: color, grip: limbs.holdLegB)
        strokeLimb(from: shoulder, swing: limbs.armA, length: 32, facing: facing, color: color, grip: limbs.holdArmA)
        strokeLimb(from: shoulder, swing: limbs.armB, length: 32, facing: facing, color: color, grip: limbs.holdArmB)
        strokeBone(from: hip, to: shoulder, color: color)
        drawHead(at: headCenter, radius: 15, look: look, color: color)
    }

    private func posedLimbs(pose: StickPose, phase: CGFloat) -> ClimbLimbs {
        if pose == .mantle {
            let cycle = Double(min(2, max(0, -phase - 1)))
            return climbLimbs(cycle: cycle, leadLeft: true, mantle: true)
        }
        if pose == .climb {
            let leadLeft = phase < 5
            let cycle = Double(leadLeft ? phase : phase - 10)
            return climbLimbs(cycle: cycle, leadLeft: leadLeft, mantle: false)
        }
        let step = sin(phase)
        let swings: (CGFloat, CGFloat, CGFloat, CGFloat)
        switch pose {
        case .walk:
            swings = (step * 0.62, -step * 0.62, -step * 0.85, step * 0.85)
        case .climb, .mantle:
            swings = (0, 0, 0, 0)
        case .hop, .cheer:
            swings = (0.28, -0.28, 2.55, 2.55)
        case .watch:
            swings = (0.05, -0.05, 0.35, 1.7)
        case .wave:
            swings = (step * 0.2, -step * 0.2, 2.75, 0.25)
        case .highFive:
            swings = (0.12, -0.12, 1.15, 0.35)
        case .spar:
            swings = (0.18, -0.18, sin(phase) * 1.2, sin(phase + 1.7) * 1.2)
        case .dangle:
            swings = (0.42, -0.28, 2.65, 2.45)
        case .draw:
            swings = (0.08, -0.12, 1.05, 0.22)
        }
        return ClimbLimbs(
            legA: Double(swings.0), legB: Double(swings.1), armA: Double(swings.2), armB: Double(swings.3),
            holdLegA: false, holdLegB: false, holdArmA: false, holdArmB: false
        )
    }

    private func strokeLimb(from joint: CGPoint, swing: CGFloat, length: CGFloat, facing: CGFloat, color: NSColor, grip: Bool = false) {
        let end = CGPoint(
            x: joint.x + sin(swing) * length * facing,
            y: joint.y - cos(swing) * length
        )
        strokeBone(from: joint, to: end, color: color)
        if grip {
            color.setFill()
            NSBezierPath(ovalIn: CGRect(x: end.x - 3.5, y: end.y - 3.5, width: 7, height: 7)).fill()
        }
    }

    private func strokeBone(from start: CGPoint, to end: CGPoint, color: NSColor) {
        let path = NSBezierPath()
        path.move(to: start)
        path.line(to: end)
        path.lineCapStyle = .round
        path.lineWidth = 6.5
        color.setStroke()
        path.stroke()
    }

    private func drawHead(at center: CGPoint, radius: CGFloat, look: StickLook, color: NSColor) {
        let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        let head = NSBezierPath(ovalIn: rect)
        if look.hollow {
            head.lineWidth = 5.5
            color.setStroke()
            head.stroke()
        } else {
            color.setFill()
            head.fill()
        }
        if look.horns {
            let left = NSBezierPath()
            left.move(to: CGPoint(x: center.x - radius * 0.55, y: center.y + radius * 0.35))
            left.line(to: CGPoint(x: center.x - radius * 0.2, y: center.y + radius * 1.15))
            left.line(to: CGPoint(x: center.x + radius * 0.05, y: center.y + radius * 0.45))
            left.close()
            let right = NSBezierPath()
            right.move(to: CGPoint(x: center.x + radius * 0.55, y: center.y + radius * 0.35))
            right.line(to: CGPoint(x: center.x + radius * 0.2, y: center.y + radius * 1.15))
            right.line(to: CGPoint(x: center.x - radius * 0.05, y: center.y + radius * 0.45))
            right.close()
            color.setFill()
            left.fill()
            right.fill()
        }
    }
}

final class OverlayHost {
    static let windowSize = NSSize(width: 260, height: 250)

    private final class Pane {
        let panel: NSPanel
        let canvas: StickCanvas
        init(panel: NSPanel, canvas: StickCanvas) {
            self.panel = panel
            self.canvas = canvas
        }
    }

    private var panes: [Int: Pane] = [:]
    var clickThrough = true

    func render(_ buddies: [Buddy]) {
        let alive = Set(buddies.map(\.id))
        for id in panes.keys.filter({ !alive.contains($0) }) {
            panes[id]?.panel.orderOut(nil)
            panes[id] = nil
        }
        for buddy in buddies {
            let pane = panes[buddy.id] ?? makePane()
            panes[buddy.id] = pane
            let placed = NSRect(
                x: buddy.x - 130,
                y: buddy.y - 12,
                width: Self.windowSize.width,
                height: Self.windowSize.height
            )
            pane.panel.setFrame(placed, display: false)
            pane.panel.ignoresMouseEvents = clickThrough
            pane.canvas.buddy = buddy
            pane.canvas.needsDisplay = true
            pane.panel.orderFrontRegardless()
        }
    }

    func hit(_ point: NSPoint, buddies: [Buddy]) -> Int? {
        var best: (Int, Double)?
        for buddy in buddies {
            let top = buddy.y + buddy.lift + StickMetrics.heightPoints
            let dx = point.x - buddy.x
            let inX = abs(dx) <= 36
            let inY = point.y >= buddy.y - 12 && point.y <= top + 8
            if inX && inY {
                let dist = abs(dx) + abs(point.y - (buddy.y + 50))
                if best == nil || dist < best!.1 {
                    best = (buddy.id, dist)
                }
            }
        }
        return best?.0
    }

    func canvas(for point: NSPoint) -> StickCanvas? {
        panes.values.first { $0.panel.frame.contains(point) }?.canvas
    }

    private func makePane() -> Pane {
        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: Self.windowSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.screenSaverWindow)) - 1)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.canHide = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.isReleasedWhenClosed = false
        let canvas = StickCanvas(frame: NSRect(origin: .zero, size: Self.windowSize))
        canvas.autoresizingMask = [.width, .height]
        panel.contentView = canvas
        return Pane(panel: panel, canvas: canvas)
    }
}

/// Click-through sheet for doodles and the pencil. It sits behind the sticks.
final class InkBoard {
    private let panel: NSPanel
    private let canvas: InkCanvas

    init() {
        panel = NSPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.screenSaverWindow)) - 1)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.isReleasedWhenClosed = false
        canvas = InkCanvas(frame: .zero)
        panel.contentView = canvas
    }

    func render(strokes: [InkStroke], cubes: [BuiltCube], block: CarryBlock?, pencil: Pencil?, screens: [DeskScreen]) {
        guard !screens.isEmpty, !strokes.isEmpty || !cubes.isEmpty || block != nil || pencil != nil else {
            panel.orderOut(nil)
            return
        }
        var minX = screens[0].frame.minX
        var minY = screens[0].frame.minY
        var maxX = screens[0].frame.maxX
        var maxY = screens[0].frame.maxY
        for screen in screens {
            minX = min(minX, screen.frame.minX)
            minY = min(minY, screen.frame.minY)
            maxX = max(maxX, screen.frame.maxX)
            maxY = max(maxY, screen.frame.maxY)
        }
        let frame = NSRect(x: minX, y: minY, width: max(1, maxX - minX), height: max(1, maxY - minY))
        panel.setFrame(frame, display: false)
        canvas.origin = CGPoint(x: minX, y: minY)
        canvas.strokes = strokes
        canvas.cubes = cubes
        canvas.block = block
        canvas.pencil = pencil
        canvas.needsDisplay = true
        panel.orderFrontRegardless()
    }
}

final class InkCanvas: NSView {
    var origin = CGPoint.zero
    var strokes: [InkStroke] = []
    var cubes: [BuiltCube] = []
    var block: CarryBlock?
    var pencil: Pencil?

    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        for stroke in strokes where stroke.xs.count == stroke.ys.count && !stroke.xs.isEmpty {
            let path = NSBezierPath()
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            for index in stroke.xs.indices {
                let point = CGPoint(x: stroke.xs[index] - origin.x, y: stroke.ys[index] - origin.y)
                if index == 0 { path.move(to: point) } else { path.line(to: point) }
            }
            path.lineWidth = 4
            NSColor(calibratedRed: stroke.red, green: stroke.green, blue: stroke.blue, alpha: 1).setStroke()
            path.stroke()
        }
        for cube in cubes {
            drawCube(at: CGPoint(x: cube.x - origin.x, y: cube.y - origin.y))
        }
        if let block {
            drawCube(at: CGPoint(x: block.x - origin.x, y: block.y - origin.y))
        }
        if let pencil {
            let tip = CGPoint(x: pencil.x - origin.x, y: pencil.y - origin.y)
            let tail = CGPoint(x: tip.x - 28, y: tip.y - 6)
            let body = NSBezierPath()
            body.move(to: tail)
            body.line(to: tip)
            body.lineCapStyle = .round
            body.lineWidth = 5
            NSColor(calibratedRed: 0.95, green: 0.78, blue: 0.2, alpha: 1).setStroke()
            body.stroke()
            NSColor(calibratedRed: 0.72, green: 0.45, blue: 0.16, alpha: 1).setFill()
            NSBezierPath(ovalIn: CGRect(x: tip.x - 3.5, y: tip.y - 3.5, width: 7, height: 7)).fill()
        }
    }

    private func drawCube(at point: CGPoint) {
        let size: CGFloat = 18
        let rect = CGRect(x: point.x - size / 2, y: point.y, width: size, height: size)
        NSColor(calibratedRed: 0.62, green: 0.40, blue: 0.22, alpha: 1).setFill()
        NSBezierPath(rect: rect).fill()
        NSColor(calibratedRed: 0.42, green: 0.72, blue: 0.28, alpha: 1).setFill()
        NSBezierPath(rect: CGRect(x: rect.minX, y: rect.maxY - 6, width: size, height: 6)).fill()
    }
}
