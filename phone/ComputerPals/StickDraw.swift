import SwiftUI

/// Draws the pals with the same poses as the Mac app. Original lines only.
enum StickDraw {
    static func render(
        context: inout GraphicsContext,
        size: CGSize,
        world: World,
        lines: [SolidStroke],
        card: DeskWindow?
    ) {
        let height = size.height
        context.translateBy(x: 0, y: height)
        context.scaleBy(x: 1, y: -1)

        if let card {
            let frame = CGRect(x: card.frame.x, y: card.frame.y, width: card.frame.w, height: card.frame.h)
            context.fill(
                Path(roundedRect: frame, cornerRadius: 18),
                with: .color(Color(red: 0.22, green: 0.45, blue: 0.72, opacity: 0.28))
            )
        }

        for line in lines {
            strokePoints(context: &context, xs: line.xs, ys: line.ys, red: line.red, green: line.green, blue: line.blue, width: line.width)
        }
        for stroke in world.ink {
            strokePoints(context: &context, xs: stroke.xs, ys: stroke.ys, red: stroke.red, green: stroke.green, blue: stroke.blue, width: 4)
        }
        for cube in world.cubes {
            drawCube(context: &context, at: CGPoint(x: cube.x, y: cube.y))
        }
        if let block = world.block {
            drawCube(context: &context, at: CGPoint(x: block.x, y: block.y))
        }
        if let hoop = world.hoop {
            drawHoop(context: &context, hoop: hoop)
        }
        if let ball = world.ball {
            drawBall(context: &context, ball: ball, floor: world.hoop?.floorY ?? ball.y)
        }
        if let pencil = world.pencil {
            drawPencil(context: &context, at: CGPoint(x: pencil.x, y: pencil.y))
        }
        for buddy in world.buddies {
            drawBuddy(context: &context, buddy: buddy)
        }
    }

    private static func strokePoints(
        context: inout GraphicsContext,
        xs: [Double],
        ys: [Double],
        red: Double,
        green: Double,
        blue: Double,
        width: Double
    ) {
        guard xs.count == ys.count, xs.count >= 2 else { return }
        var path = Path()
        path.move(to: CGPoint(x: xs[0], y: ys[0]))
        for index in 1..<xs.count {
            path.addLine(to: CGPoint(x: xs[index], y: ys[index]))
        }
        context.stroke(
            path,
            with: .color(Color(red: red, green: green, blue: blue)),
            style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
        )
    }

    private static func drawBuddy(context: inout GraphicsContext, buddy: Buddy) {
        let feet = CGPoint(x: buddy.x, y: buddy.y)
        let shadow = Path(ellipseIn: CGRect(x: feet.x - 16, y: feet.y - 3, width: 32, height: 7))
        context.fill(shadow, with: .color(Color.black.opacity(0.28)))

        let look = buddy.kind.look
        let color = Color(red: look.red, green: look.green, blue: look.blue)
        let facing: CGFloat = buddy.direction >= 0 ? 1 : -1
        let phase = CGFloat(buddy.phase)
        let hanging = buddy.pose == .ceiling
        var draw = context
        if hanging {
            draw.translateBy(x: feet.x, y: feet.y)
            draw.scaleBy(x: 1, y: -1)
            draw.translateBy(x: -feet.x, y: -feet.y)
        }
        let origin = CGPoint(x: feet.x, y: feet.y + CGFloat(buddy.lift))
        let climbing = buddy.pose == .climb || buddy.pose == .mantle || buddy.pose == .wall
        if climbing {
            let hug: CGFloat = 6 * facing
            let hip = CGPoint(x: origin.x + hug * 0.35, y: origin.y + 44)
            let shoulder = CGPoint(x: origin.x + hug, y: origin.y + 78)
            let headCenter = CGPoint(x: origin.x + hug * 0.7, y: origin.y + 93)
            let limbs = posedLimbs(pose: buddy.pose, phase: phase)
            strokeLimb(context: &draw, from: hip, swing: CGFloat(limbs.legA), length: 44, facing: facing, color: color, grip: limbs.holdLegA)
            strokeLimb(context: &draw, from: hip, swing: CGFloat(limbs.legB), length: 44, facing: facing, color: color, grip: limbs.holdLegB)
            strokeLimb(context: &draw, from: shoulder, swing: CGFloat(limbs.armA), length: 32, facing: facing, color: color, grip: limbs.holdArmA)
            strokeLimb(context: &draw, from: shoulder, swing: CGFloat(limbs.armB), length: 32, facing: facing, color: color, grip: limbs.holdArmB)
            strokeBone(context: &draw, from: hip, to: shoulder, color: color)
            drawHead(context: &draw, at: headCenter, radius: 15, look: look, color: color)
        } else {
            drawLiving(context: &draw, buddy: buddy, origin: origin, phase: phase, facing: facing, color: color, look: look)
        }
    }

    private static func drawLiving(
        context: inout GraphicsContext,
        buddy: Buddy,
        origin: CGPoint,
        phase: CGFloat,
        facing: CGFloat,
        color: Color,
        look: StickLook
    ) {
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
        strokeLeg(context: &context, from: hip, thigh: bend.thighA, shin: bend.shinA, length: 44, facing: facing, color: color)
        strokeLeg(context: &context, from: hip, thigh: bend.thighB, shin: bend.shinB, length: 44, facing: facing, color: color)
        strokeArm(context: &context, from: shoulder, upper: bend.armA, elbow: bend.elbowA, length: 32, facing: facing, color: color)
        strokeArm(context: &context, from: shoulder, upper: bend.armB, elbow: bend.elbowB, length: 32, facing: facing, color: color)
        strokeBone(context: &context, from: hip, to: shoulder, color: color)
        drawHead(context: &context, at: headCenter, radius: 15, look: look, color: color)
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

    private static func bodyBend(pose: StickPose, step: CGFloat) -> Bend {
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

    private static func gait(step: CGFloat, swing: CGFloat, lift: CGFloat, arm: CGFloat) -> Bend {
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

    private static func strokeLeg(
        context: inout GraphicsContext,
        from hip: CGPoint,
        thigh: CGFloat,
        shin: CGFloat,
        length: CGFloat,
        facing: CGFloat,
        color: Color
    ) {
        let thighLen = length * 0.52
        let shinLen = length * 0.48
        let knee = CGPoint(x: hip.x + sin(thigh) * thighLen * facing, y: hip.y - cos(thigh) * thighLen)
        let foot = CGPoint(x: knee.x + sin(shin) * shinLen * facing, y: knee.y - cos(shin) * shinLen)
        strokeBone(context: &context, from: hip, to: knee, color: color)
        strokeBone(context: &context, from: knee, to: foot, color: color)
    }

    private static func strokeArm(
        context: inout GraphicsContext,
        from shoulder: CGPoint,
        upper: CGFloat,
        elbow: CGFloat,
        length: CGFloat,
        facing: CGFloat,
        color: Color
    ) {
        let upperLen = length * 0.55
        let foreLen = length * 0.45
        let joint = CGPoint(x: shoulder.x + sin(upper) * upperLen * facing, y: shoulder.y - cos(upper) * upperLen)
        let hand = CGPoint(x: joint.x + sin(upper + elbow) * foreLen * facing, y: joint.y - cos(upper + elbow) * foreLen)
        strokeBone(context: &context, from: shoulder, to: joint, color: color)
        strokeBone(context: &context, from: joint, to: hand, color: color)
    }

    private static func posedLimbs(pose: StickPose, phase: CGFloat) -> ClimbLimbs {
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

    private static func strokeLimb(
        context: inout GraphicsContext,
        from joint: CGPoint,
        swing: CGFloat,
        length: CGFloat,
        facing: CGFloat,
        color: Color,
        grip: Bool
    ) {
        let end = CGPoint(
            x: joint.x + sin(swing) * length * facing,
            y: joint.y - cos(swing) * length
        )
        strokeBone(context: &context, from: joint, to: end, color: color)
        if grip {
            context.fill(
                Path(ellipseIn: CGRect(x: end.x - 3.5, y: end.y - 3.5, width: 7, height: 7)),
                with: .color(color)
            )
        }
    }

    private static func strokeBone(context: inout GraphicsContext, from start: CGPoint, to end: CGPoint, color: Color) {
        var path = Path()
        path.move(to: start)
        path.addLine(to: end)
        context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 6.5, lineCap: .round))
    }

    private static func drawHead(context: inout GraphicsContext, at center: CGPoint, radius: CGFloat, look: StickLook, color: Color) {
        let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        let head = Path(ellipseIn: rect)
        if look.hollow {
            context.stroke(head, with: .color(color), style: StrokeStyle(lineWidth: 5.5))
        } else {
            context.fill(head, with: .color(color))
        }
        if look.horns {
            var left = Path()
            left.move(to: CGPoint(x: center.x - radius * 0.55, y: center.y + radius * 0.35))
            left.addLine(to: CGPoint(x: center.x - radius * 0.2, y: center.y + radius * 1.15))
            left.addLine(to: CGPoint(x: center.x + radius * 0.05, y: center.y + radius * 0.45))
            left.closeSubpath()
            var right = Path()
            right.move(to: CGPoint(x: center.x + radius * 0.55, y: center.y + radius * 0.35))
            right.addLine(to: CGPoint(x: center.x + radius * 0.2, y: center.y + radius * 1.15))
            right.addLine(to: CGPoint(x: center.x - radius * 0.05, y: center.y + radius * 0.45))
            right.closeSubpath()
            context.fill(left, with: .color(color))
            context.fill(right, with: .color(color))
        }
    }

    private static func drawHoop(context: inout GraphicsContext, hoop: Hoop) {
        let rim = CGPoint(x: hoop.x, y: hoop.rimY)
        let foot = CGPoint(x: hoop.anchorX, y: hoop.floorY)
        var pole = Path()
        pole.move(to: foot)
        pole.addLine(to: CGPoint(x: rim.x, y: foot.y))
        pole.addLine(to: rim)
        context.stroke(pole, with: .color(Color(white: 0.25)), style: StrokeStyle(lineWidth: 4, lineCap: .round))
        let ring = Path(ellipseIn: CGRect(x: rim.x - 16, y: rim.y - 6, width: 32, height: 12))
        context.stroke(ring, with: .color(Color(red: 0.95, green: 0.45, blue: 0.1)), style: StrokeStyle(lineWidth: 3))
        var net = Path()
        for index in 0..<4 {
            let x = rim.x - 12 + CGFloat(index) * 8
            net.move(to: CGPoint(x: x, y: rim.y - 2))
            net.addLine(to: CGPoint(x: rim.x + CGFloat(index - 2) * 3, y: rim.y - 18))
        }
        context.stroke(net, with: .color(Color.white.opacity(0.85)), style: StrokeStyle(lineWidth: 1))
    }

    /// Original round ball. The Mac app uses the Settings icon at runtime. This one is drawn here.
    private static func drawBall(context: inout GraphicsContext, ball: GameBall, floor: Double) {
        let size: CGFloat = 22
        let lift = CGFloat(ball.y - floor)
        let near = max(0, min(1, (28 - lift) / 18))
        let squash = 1 - near * 0.16
        let stretch = 1 + near * 0.08
        let center = CGPoint(x: ball.x, y: ball.y + size / 2)
        var spun = context
        spun.translateBy(x: center.x, y: center.y)
        spun.rotate(by: .radians(ball.spin))
        spun.scaleBy(x: stretch, y: squash)
        let rect = CGRect(x: -size / 2, y: -size / 2, width: size, height: size)
        spun.fill(Path(ellipseIn: rect), with: .color(Color(red: 0.55, green: 0.58, blue: 0.62)))
        var gear = Path()
        for spoke in 0..<6 {
            let angle = CGFloat(spoke) * .pi / 3
            gear.move(to: CGPoint(x: cos(angle) * 3, y: sin(angle) * 3))
            gear.addLine(to: CGPoint(x: cos(angle) * 8, y: sin(angle) * 8))
        }
        spun.stroke(gear, with: .color(Color.white), style: StrokeStyle(lineWidth: 2, lineCap: .round))
    }

    private static func drawCube(context: inout GraphicsContext, at point: CGPoint) {
        let size: CGFloat = 22
        let rect = CGRect(x: point.x - size / 2, y: point.y, width: size, height: size)
        context.fill(Path(rect), with: .color(Color(red: 0.62, green: 0.40, blue: 0.22)))
        context.fill(
            Path(CGRect(x: rect.minX, y: rect.maxY - 6, width: size, height: 6)),
            with: .color(Color(red: 0.42, green: 0.72, blue: 0.28))
        )
    }

    private static func drawPencil(context: inout GraphicsContext, at tip: CGPoint) {
        let tail = CGPoint(x: tip.x - 28, y: tip.y - 6)
        var body = Path()
        body.move(to: tail)
        body.addLine(to: tip)
        context.stroke(
            body,
            with: .color(Color(red: 0.95, green: 0.78, blue: 0.2)),
            style: StrokeStyle(lineWidth: 5, lineCap: .round)
        )
        context.fill(
            Path(ellipseIn: CGRect(x: tip.x - 3.5, y: tip.y - 3.5, width: 7, height: 7)),
            with: .color(Color(red: 0.72, green: 0.45, blue: 0.16))
        )
    }
}
