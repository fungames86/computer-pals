import AppKit
import StickDeskCore

/// Each stick gets a small window, so the rest of the screen stays clickable.
final class StickCanvas: NSView {
    var buddy: Buddy?
    /// Feet sit here inside the window. The hop lifts the body above this point.
    static func footPad(for pose: StickPose) -> CGFloat {
        switch pose {
        case .ceiling: return 210
        case .edgeSit: return 78
        default: return 12
        }
    }

    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        guard let buddy else { return }
        let feet = CGPoint(x: 130, y: Self.footPad(for: buddy.pose))
        let shadow = NSBezierPath(ovalIn: CGRect(x: feet.x - 16, y: feet.y - 3, width: 32, height: 7))
        NSColor.black.withAlphaComponent(0.28).setFill()
        shadow.fill()

        let hanging = buddy.pose == .ceiling
        if hanging {
            NSGraphicsContext.saveGraphicsState()
            let flip = NSAffineTransform()
            flip.translateX(by: feet.x, yBy: feet.y)
            flip.scaleX(by: 1, yBy: -1)
            flip.translateX(by: -feet.x, yBy: -feet.y)
            flip.concat()
        }

        let origin = CGPoint(x: feet.x, y: feet.y + CGFloat(buddy.lift))
        let look = buddy.kind.look
        let color = NSColor(calibratedRed: look.red, green: look.green, blue: look.blue, alpha: 1)
        let facing: CGFloat = buddy.direction >= 0 ? 1 : -1
        let phase = CGFloat(buddy.phase)
        let climbing = buddy.pose == .climb || buddy.pose == .mantle || buddy.pose == .wall
        if climbing {
            let hug: CGFloat = 6 * facing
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
        } else {
            drawLiving(buddy: buddy, origin: origin, phase: phase, facing: facing, color: color, look: look)
        }
        if hanging {
            NSGraphicsContext.restoreGraphicsState()
        }
    }

    /// Two-part arms and legs, so a walk has knees and a sit has a lap.
    private func drawLiving(buddy: Buddy, origin: CGPoint, phase: CGFloat, facing: CGFloat, color: NSColor, look: StickLook) {
        let step = sin(phase)
        let pose = buddy.pose == .ceiling ? StickPose.walk : buddy.pose
        let bend = bodyBend(pose: pose, step: step)
        let hip = CGPoint(x: origin.x, y: origin.y + 44 - bend.drop)
        let spine: CGFloat
        if pose == .sit {
            spine = 34
        } else if pose == .creep || pose == .sprawl || pose == .reach {
            spine = bend.spine
        } else {
            spine = 34 - bend.drop * 0.15
        }
        let shoulder = CGPoint(x: origin.x + bend.lean * facing, y: hip.y + spine)
        let headExtra = pose == .sprawl ? bend.headX : bend.lean * 0.2
        let headUp: CGFloat = pose == .sprawl ? bend.headLift : 16
        let headCenter = CGPoint(x: shoulder.x + headExtra * facing, y: shoulder.y + headUp)
        if pose == .edgeSit {
            let kneeA = CGPoint(x: hip.x + 12 * facing, y: hip.y - 6)
            let kneeB = CGPoint(x: hip.x - 4 * facing, y: hip.y - 4)
            strokeBone(from: hip, to: kneeA, color: color)
            strokeBone(from: kneeA, to: CGPoint(x: kneeA.x, y: origin.y - 36), color: color)
            strokeBone(from: hip, to: kneeB, color: color)
            strokeBone(from: kneeB, to: CGPoint(x: kneeB.x, y: origin.y - 32), color: color)
        } else {
            strokeLeg(from: hip, thigh: bend.thighA, shin: bend.shinA, length: 44, facing: facing, color: color)
            strokeLeg(from: hip, thigh: bend.thighB, shin: bend.shinB, length: 44, facing: facing, color: color)
        }
        strokeArm(from: shoulder, upper: bend.armA, elbow: bend.elbowA, length: 32, facing: facing, color: color)
        strokeArm(from: shoulder, upper: bend.armB, elbow: bend.elbowB, length: 32, facing: facing, color: color)
        strokeBone(from: hip, to: shoulder, color: color)
        drawHead(at: headCenter, radius: 15, look: look, color: color)
    }

    private struct Bend {
        var thighA: CGFloat
        var shinA: CGFloat
        var thighB: CGFloat
        var shinB: CGFloat
        var armA: CGFloat
        var elbowA: CGFloat
        var armB: CGFloat
        var elbowB: CGFloat
        var drop: CGFloat
        var lean: CGFloat
        var spine: CGFloat = 34
        var headLift: CGFloat = 16
        var headX: CGFloat = 0
    }

    private func bodyBend(pose: StickPose, step: CGFloat) -> Bend {
        switch pose {
        case .run:
            return gait(step: step, swing: 0.9, lift: 0.7, arm: 1.25)
        case .sit:
            let sit = sitBend()
            return Bend(
                thighA: CGFloat(sit.thighA), shinA: CGFloat(sit.shinA),
                thighB: CGFloat(sit.thighB), shinB: CGFloat(sit.shinB),
                armA: 0.35, elbowA: 0.7, armB: 0.45, elbowB: 0.5,
                drop: CGFloat(sit.drop), lean: CGFloat(sit.lean)
            )
        case .sprawl:
            let sprawl = sprawlBend()
            return Bend(
                thighA: CGFloat(sprawl.thighA), shinA: CGFloat(sprawl.shinA),
                thighB: CGFloat(sprawl.thighB), shinB: CGFloat(sprawl.shinB),
                armA: CGFloat(sprawl.armA), elbowA: CGFloat(sprawl.elbowA),
                armB: CGFloat(sprawl.armB), elbowB: CGFloat(sprawl.elbowB),
                drop: CGFloat(sprawl.drop), lean: CGFloat(sprawl.lean),
                spine: CGFloat(sprawl.spine),
                headLift: CGFloat(sprawl.headLift), headX: CGFloat(sprawl.headX)
            )
        case .creep:
            let creep = creepBend(step: Double(step))
            return Bend(
                thighA: CGFloat(creep.thighA), shinA: CGFloat(creep.shinA),
                thighB: CGFloat(creep.thighB), shinB: CGFloat(creep.shinB),
                armA: CGFloat(creep.armA), elbowA: CGFloat(creep.elbowA),
                armB: CGFloat(creep.armB), elbowB: CGFloat(creep.elbowB),
                drop: CGFloat(creep.drop), lean: CGFloat(creep.lean),
                spine: CGFloat(creep.spine)
            )
        case .look:
            let look = lookBend()
            return Bend(
                thighA: CGFloat(look.thighA), shinA: CGFloat(look.shinA),
                thighB: CGFloat(look.thighB), shinB: CGFloat(look.shinB),
                armA: CGFloat(look.armA), elbowA: CGFloat(look.elbowA),
                armB: CGFloat(look.armB), elbowB: CGFloat(look.elbowB),
                drop: CGFloat(look.drop), lean: CGFloat(look.lean)
            )
        case .edgeSit:
            return Bend(
                thighA: 0.9, shinA: 0.15, thighB: 0.7, shinB: 0.1,
                armA: 0.4, elbowA: 0.45, armB: 0.55, elbowB: 0.35,
                drop: 18, lean: 0
            )
        case .reach:
            let reach = reachBend()
            return Bend(
                thighA: CGFloat(reach.thighA), shinA: CGFloat(reach.shinA),
                thighB: CGFloat(reach.thighB), shinB: CGFloat(reach.shinB),
                armA: CGFloat(reach.armA), elbowA: CGFloat(reach.elbowA),
                armB: CGFloat(reach.armB), elbowB: CGFloat(reach.elbowB),
                drop: CGFloat(reach.drop), lean: CGFloat(reach.lean),
                spine: CGFloat(reach.spine)
            )
        case .dangle:
            return Bend(
                thighA: 0.35, shinA: 0.15, thighB: -0.22, shinB: 0.2,
                armA: 2.55, elbowA: 0.35, armB: 2.4, elbowB: 0.4,
                drop: 0, lean: 0
            )
        case .hop, .cheer:
            let lift: CGFloat = pose == .cheer ? 0.2 : 0
            return Bend(
                thighA: 0.45, shinA: 0.7, thighB: -0.4, shinB: 0.65,
                armA: 2.2, elbowA: 0.4, armB: 2.05, elbowB: 0.45,
                drop: -lift, lean: 0
            )
        case .wave:
            return Bend(
                thighA: step * 0.15, shinA: 0.08, thighB: -step * 0.15, shinB: 0.08,
                armA: 2.7, elbowA: 0.35 + step * 0.2, armB: 0.3, elbowB: 0.25,
                drop: 0, lean: 0
            )
        case .highFive:
            return Bend(
                thighA: 0.12, shinA: 0.08, thighB: -0.1, shinB: 0.08,
                armA: 1.2, elbowA: 0.15, armB: 0.35, elbowB: 0.2,
                drop: 0, lean: 2
            )
        case .spar:
            return Bend(
                thighA: 0.28, shinA: 0.35, thighB: -0.22, shinB: 0.2,
                armA: sin(step * 3) * 1.1 + 0.8, elbowA: 0.7, armB: cos(step * 3) * 1.0 + 0.6, elbowB: 0.65,
                drop: 4, lean: 3
            )
        case .watch:
            return Bend(
                thighA: 0.06, shinA: 0.04, thighB: -0.05, shinB: 0.04,
                armA: 0.4, elbowA: 0.5, armB: 1.55, elbowB: 0.8,
                drop: 0, lean: 0
            )
        case .draw:
            return Bend(
                thighA: 0.1, shinA: 0.08, thighB: -0.08, shinB: 0.1,
                armA: 1.05, elbowA: 0.85, armB: 0.25, elbowB: 0.3,
                drop: 0, lean: 3
            )
        case .walk, .climb, .mantle, .wall, .ceiling:
            return gait(step: step, swing: 0.58, lift: 0.38, arm: 1.05)
        }
    }

    /// A side-view step. The knee stays in front. The lower foot lands on the ground.
    private func gait(step: CGFloat, swing: CGFloat, lift: CGFloat, arm: CGFloat) -> Bend {
        let bend = stepBend(step: Double(step), swing: Double(swing), lift: Double(lift))
        return Bend(
            thighA: CGFloat(bend.thighA), shinA: CGFloat(bend.shinA),
            thighB: CGFloat(bend.thighB), shinB: CGFloat(bend.shinB),
            armA: -step * arm, elbowA: 0.04,
            armB: step * arm, elbowB: 0.04,
            drop: CGFloat(bend.drop),
            lean: 2
        )
    }

    private func strokeLeg(from hip: CGPoint, thigh: CGFloat, shin: CGFloat, length: CGFloat, facing: CGFloat, color: NSColor) {
        let thighLen = length * 0.52
        let shinLen = length * 0.48
        let knee = CGPoint(x: hip.x + sin(thigh) * thighLen * facing, y: hip.y - cos(thigh) * thighLen)
        let foot = CGPoint(x: knee.x + sin(shin) * shinLen * facing, y: knee.y - cos(shin) * shinLen)
        strokeBone(from: hip, to: knee, color: color)
        strokeBone(from: knee, to: foot, color: color)
    }

    private func strokeArm(from shoulder: CGPoint, upper: CGFloat, elbow: CGFloat, length: CGFloat, facing: CGFloat, color: NSColor) {
        let upperLen = length * 0.55
        let foreLen = length * 0.45
        let joint = CGPoint(x: shoulder.x + sin(upper) * upperLen * facing, y: shoulder.y - cos(upper) * upperLen)
        let hand = CGPoint(x: joint.x + sin(upper + elbow) * foreLen * facing, y: joint.y - cos(upper + elbow) * foreLen)
        strokeBone(from: shoulder, to: joint, color: color)
        strokeBone(from: joint, to: hand, color: color)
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
        case .wall:
            swings = (0.55, 0.2, 2.4, 1.7)
        case .sit, .sprawl, .creep, .run, .ceiling, .edgeSit, .look, .reach:
            swings = (step * 0.62, -step * 0.62, -step * 0.85, step * 0.85)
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
            let pad = StickCanvas.footPad(for: buddy.pose)
            let placed = NSRect(
                x: buddy.x - 130,
                y: buddy.y - pad,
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
            let hanging = buddy.pose == .ceiling || buddy.pose == .edgeSit
            let top = hanging ? buddy.y + 20 : buddy.y + buddy.lift + StickMetrics.heightPoints
            let bottom = hanging ? buddy.y - StickMetrics.heightPoints : buddy.y - 12
            let dx = point.x - buddy.x
            let inX = abs(dx) <= 36
            let inY = point.y >= bottom && point.y <= top + 8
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
