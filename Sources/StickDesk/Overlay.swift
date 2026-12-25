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
        let pose = buddy.pose == .ceiling ? StickPose.walk : buddy.pose
        let step: CGFloat
        switch pose {
        case .fall, .spar, .shoot:
            step = phase
        default:
            step = sin(phase)
        }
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
        strokeLeg(from: hip, thigh: bend.thighA, shin: bend.shinA, length: 44, facing: facing, color: color)
        strokeLeg(from: hip, thigh: bend.thighB, shin: bend.shinB, length: 44, facing: facing, color: color)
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
            let edge = edgeSitBend()
            return Bend(
                thighA: CGFloat(edge.thighA), shinA: CGFloat(edge.shinA),
                thighB: CGFloat(edge.thighB), shinB: CGFloat(edge.shinB),
                armA: 0.4, elbowA: 0.45, armB: 0.55, elbowB: 0.35,
                drop: CGFloat(edge.drop), lean: CGFloat(edge.lean)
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
        case .fall:
            let flail = sin(step * 9)
            return Bend(
                thighA: 0.95, shinA: 1.15, thighB: -0.45, shinB: 0.85,
                armA: 2.45 + flail * 0.35, elbowA: 0.12,
                armB: 2.15 - flail * 0.4, elbowB: 0.35,
                drop: 0, lean: 12
            )
        case .spar:
            let snap = pow(max(0, sin(step)), 2)
            return Bend(
                thighA: 0.55, shinA: 0.7, thighB: -0.2, shinB: 0.32,
                armA: 0.35 + snap * 1.5, elbowA: 1.15 * (1 - snap),
                armB: 1.9, elbowB: 1.05,
                drop: 6, lean: 5 + snap * 10
            )
        case .shoot:
            let bounce = abs(sin(step))
            return Bend(
                thighA: 0.62, shinA: 0.9, thighB: -0.16, shinB: 0.4,
                armA: 0.2 + bounce * 2.35, elbowA: 0.2 + 0.85 * (1 - bounce),
                armB: 0.55, elbowB: 0.4,
                drop: 8 * (1 - bounce), lean: 4
            )
        case .wave:
            let wave = waveBend(step: Double(step))
            return Bend(
                thighA: CGFloat(wave.thighA), shinA: CGFloat(wave.shinA),
                thighB: CGFloat(wave.thighB), shinB: CGFloat(wave.shinB),
                armA: CGFloat(wave.armA), elbowA: CGFloat(wave.elbowA),
                armB: CGFloat(wave.armB), elbowB: CGFloat(wave.elbowB),
                drop: CGFloat(wave.drop), lean: CGFloat(wave.lean)
            )
        case .highFive:
            return Bend(
                thighA: 0.12, shinA: 0.08, thighB: -0.1, shinB: 0.08,
                armA: 1.2, elbowA: 0.15, armB: 0.35, elbowB: 0.2,
                drop: 0, lean: 2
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
            return gait(step: step, swing: 0.7, lift: 0.48, arm: 1.28)
        }
    }

    /// A side-view step. The knee stays in front. The lower foot lands on the ground.
    private func gait(step: CGFloat, swing: CGFloat, lift: CGFloat, arm: CGFloat) -> Bend {
        let bend = stepBend(step: Double(step), swing: Double(swing), lift: Double(lift))
        return Bend(
            thighA: CGFloat(bend.thighA), shinA: CGFloat(bend.shinA),
            thighB: CGFloat(bend.thighB), shinB: CGFloat(bend.shinB),
            armA: -step * arm, elbowA: 0.08,
            armB: step * arm, elbowB: 0.08,
            drop: CGFloat(bend.drop),
            lean: step * 4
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
            swings = (0.4, -0.15, sin(phase) * 1.4, 1.8)
        case .fall:
            swings = (0.8, -0.4, 2.4, 2.1)
        case .shoot:
            let bounce = abs(sin(phase))
            swings = (0.5, -0.15, 0.2 + bounce * 2.35, 0.55)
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
    private var frameCount = 0
    var clickThrough = true

    func render(_ buddies: [Buddy]) {
        frameCount += 1
        let lift = frameCount % 45 == 0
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
            let frame = pane.panel.frame
            if abs(frame.origin.x - placed.origin.x) > 0.4 || abs(frame.origin.y - placed.origin.y) > 0.4 {
                pane.panel.setFrame(placed, display: false)
            }
            pane.panel.ignoresMouseEvents = clickThrough
            pane.canvas.buddy = buddy
            pane.canvas.needsDisplay = true
            if !pane.panel.isVisible || lift {
                pane.panel.orderFrontRegardless()
            }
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

/// Sheet for doodles, built blocks, and the pencil. Clicks land on blocks. Empty space passes through.
final class InkBoard {
    private let panel: NSPanel
    private let canvas: InkCanvas
    private var frameCount = 0
    var blockImage: NSImage?
    var settingsImage: NSImage?
    var onCube: ((NSPoint) -> Void)?
    var onBlock: ((NSPoint) -> Void)?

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

    func render(
        strokes: [InkStroke],
        cubes: [BuiltCube],
        block: CarryBlock?,
        pencil: Pencil?,
        hoop: Hoop?,
        ball: GameBall?,
        screens: [DeskScreen]
    ) {
        let busy = !strokes.isEmpty || !cubes.isEmpty || block != nil || pencil != nil || hoop != nil || ball != nil
        guard !screens.isEmpty, busy else {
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
        let moved = abs(panel.frame.origin.x - frame.origin.x) > 0.5
            || abs(panel.frame.origin.y - frame.origin.y) > 0.5
            || abs(panel.frame.width - frame.width) > 0.5
            || abs(panel.frame.height - frame.height) > 0.5
        if moved {
            panel.setFrame(frame, display: false)
        }
        canvas.origin = CGPoint(x: minX, y: minY)
        let inkToken = strokes.reduce(0) { $0 + $1.xs.count + $1.ys.count }
        frameCount += 1
        let structureChanged = inkToken != canvas.inkToken
            || canvas.cubes.count != cubes.count
            || canvas.block?.x != block?.x
            || canvas.block?.y != block?.y
            || canvas.pencil?.x != pencil?.x
            || canvas.pencil?.y != pencil?.y
            || moved
            || !panel.isVisible
        canvas.strokes = strokes
        canvas.cubes = cubes
        canvas.block = block
        canvas.pencil = pencil
        canvas.blockImage = blockImage
        canvas.settingsImage = settingsImage
        canvas.hoop = hoop
        canvas.ball = ball
        canvas.onCube = onCube
        canvas.onBlock = onBlock
        canvas.inkToken = inkToken
        if structureChanged {
            canvas.needsDisplay = true
            canvas.rememberMotion()
        } else {
            canvas.invalidateMotion()
        }
        let accepts = !cubes.isEmpty || block != nil
        panel.ignoresMouseEvents = !accepts
        if !panel.isVisible || frameCount % 45 == 0 {
            panel.orderFrontRegardless()
        }
    }
}

final class InkCanvas: NSView {
    var origin = CGPoint.zero
    var strokes: [InkStroke] = []
    var cubes: [BuiltCube] = []
    var block: CarryBlock?
    var pencil: Pencil?
    var blockImage: NSImage?
    var settingsImage: NSImage?
    var hoop: Hoop?
    var ball: GameBall?
    var inkToken = -1
    var onCube: ((NSPoint) -> Void)?
    var onBlock: ((NSPoint) -> Void)?
    private var lastBallRect: NSRect?
    private var lastHoopRect: NSRect?
    private var smallSettings: NSImage?

    override var isOpaque: Bool { false }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        let screen = CGPoint(x: local.x + origin.x, y: local.y + origin.y)
        if blockHit(screen) || cubeHit(screen) != nil {
            return self
        }
        return nil
    }

    override func mouseDown(with event: NSEvent) {
        let local = convert(event.locationInWindow, from: nil)
        let screen = NSPoint(x: local.x + origin.x, y: local.y + origin.y)
        if blockHit(screen) {
            onBlock?(screen)
            return
        }
        if cubeHit(screen) != nil {
            onCube?(screen)
        }
    }

    private func blockHit(_ screen: CGPoint) -> Bool {
        guard let block else { return false }
        let x = Double(screen.x)
        let y = Double(screen.y)
        return abs(block.x - x) <= 18 && y >= block.y - 8 && y <= block.y + 28
    }

    private func cubeHit(_ screen: CGPoint) -> Int? {
        let x = Double(screen.x)
        let y = Double(screen.y)
        for (index, cube) in cubes.enumerated() {
            if abs(cube.x - x) <= 16 && y >= cube.y - 8 && y <= cube.y + 26 {
                return index
            }
        }
        return nil
    }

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
        if let hoop {
            drawHoop(hoop)
        }
        if let ball {
            drawBall(ball)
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

    private func drawHoop(_ hoop: Hoop) {
        let rim = CGPoint(x: hoop.x - origin.x, y: hoop.rimY - origin.y)
        let foot = CGPoint(x: hoop.anchorX - origin.x, y: hoop.floorY - origin.y)
        let pole = NSBezierPath()
        pole.move(to: foot)
        pole.line(to: CGPoint(x: rim.x, y: foot.y))
        pole.line(to: rim)
        pole.lineWidth = 4
        NSColor(calibratedWhite: 0.25, alpha: 1).setStroke()
        pole.stroke()
        let ring = NSBezierPath(ovalIn: CGRect(x: rim.x - 16, y: rim.y - 6, width: 32, height: 12))
        ring.lineWidth = 3
        NSColor(calibratedRed: 0.95, green: 0.45, blue: 0.1, alpha: 1).setStroke()
        ring.stroke()
        NSColor(calibratedWhite: 0.95, alpha: 0.85).setStroke()
        for index in 0..<4 {
            let net = NSBezierPath()
            let x = rim.x - 12 + CGFloat(index) * 8
            net.move(to: CGPoint(x: x, y: rim.y - 2))
            net.line(to: CGPoint(x: rim.x + CGFloat(index - 2) * 3, y: rim.y - 18))
            net.lineWidth = 1
            net.stroke()
        }
    }

    /// Repaints only the ball and the hoop. The big clear panel stays put the rest of the time.
    func rememberMotion() {
        lastBallRect = ball.map(ballBounds)
        lastHoopRect = hoop.map(hoopBounds)
    }

    func invalidateMotion() {
        let previousBall = lastBallRect
        let previousHoop = lastHoopRect
        rememberMotion()
        if let previousBall { setNeedsDisplay(previousBall) }
        if let previousHoop { setNeedsDisplay(previousHoop) }
        if let lastBallRect, lastBallRect != previousBall { setNeedsDisplay(lastBallRect) }
        if let lastHoopRect, lastHoopRect != previousHoop { setNeedsDisplay(lastHoopRect) }
    }

    private func ballBounds(_ ball: GameBall) -> NSRect {
        let pad: CGFloat = 26
        return NSRect(
            x: ball.x - origin.x - pad,
            y: ball.y - origin.y - pad,
            width: pad * 2,
            height: pad * 2 + 8
        )
    }

    private func hoopBounds(_ hoop: Hoop) -> NSRect {
        let minX = min(hoop.anchorX, hoop.x) - origin.x - 24
        let maxX = max(hoop.anchorX, hoop.x) - origin.x + 24
        let minY = hoop.floorY - origin.y - 8
        let maxY = hoop.rimY - origin.y + 20
        return NSRect(x: minX, y: minY, width: max(1, maxX - minX), height: max(1, maxY - minY))
    }

    private func ballIcon() -> NSImage? {
        guard let settingsImage else {
            smallSettings = nil
            return nil
        }
        if let smallSettings { return smallSettings }
        let side: CGFloat = 32
        let icon = NSImage(size: NSSize(width: side, height: side))
        icon.lockFocus()
        settingsImage.draw(in: NSRect(x: 0, y: 0, width: side, height: side))
        icon.unlockFocus()
        smallSettings = icon
        return icon
    }

    private func drawBall(_ ball: GameBall) {
        let size: CGFloat = 22
        let floor = hoop?.floorY ?? ball.y
        let lift = CGFloat(ball.y - floor)
        let near = max(0, min(1, (28 - lift) / 18))
        let squash = 1 - near * 0.16
        let stretch = 1 + near * 0.08
        let center = CGPoint(x: ball.x - origin.x, y: ball.y - origin.y + size / 2)
        NSGraphicsContext.saveGraphicsState()
        let transform = NSAffineTransform()
        transform.translateX(by: center.x, yBy: center.y)
        transform.rotate(byRadians: CGFloat(ball.spin))
        transform.scaleX(by: stretch, yBy: squash)
        transform.concat()
        let rect = CGRect(x: -size / 2, y: -size / 2, width: size, height: size)
        if let icon = ballIcon() {
            icon.draw(in: rect)
        } else {
            NSColor(calibratedRed: 0.95, green: 0.55, blue: 0.12, alpha: 1).setFill()
            NSBezierPath(ovalIn: rect).fill()
        }
        NSGraphicsContext.restoreGraphicsState()
    }

    private func drawCube(at point: CGPoint) {
        let size: CGFloat = 22
        let rect = CGRect(x: point.x - size / 2, y: point.y, width: size, height: size)
        if let blockImage {
            blockImage.draw(in: rect)
            return
        }
        NSColor(calibratedRed: 0.62, green: 0.40, blue: 0.22, alpha: 1).setFill()
        NSBezierPath(rect: rect).fill()
        NSColor(calibratedRed: 0.42, green: 0.72, blue: 0.28, alpha: 1).setFill()
        NSBezierPath(rect: CGRect(x: rect.minX, y: rect.maxY - 6, width: size, height: 6)).fill()
    }
}
