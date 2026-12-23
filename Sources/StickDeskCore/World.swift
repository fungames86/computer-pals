import Foundation

struct SplitMix64 {
    var state: UInt64

    init(seed: UInt64) {
        self.state = seed == 0 ? 0x123456789ABCDEF : seed
    }

    mutating func nextUnit() -> Double {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        z = z ^ (z >> 31)
        return Double(z % 10_000) / 10_000
    }

    mutating func chance(_ p: Double) -> Bool {
        nextUnit() < p
    }

    mutating func int(_ range: ClosedRange<Int>) -> Int {
        let span = range.upperBound - range.lowerBound + 1
        return range.lowerBound + Int(nextUnit() * Double(span)) % max(span, 1)
    }
}

public struct World {
    public var buddies: [Buddy] = []
    public var time: Double = 0
    public var paused = false
    public var pencil: Pencil?
    public var ink: [InkStroke] = []
    public var block: CarryBlock?
    public var cubes: [BuiltCube] = []
    public private(set) var nextID = 1
    var rng: SplitMix64
    var pointer: Pointer?

    public init(seed: UInt64 = 1) {
        self.rng = SplitMix64(seed: seed)
    }

    @discardableResult
    public mutating func add(_ kind: StickKind, screens: [DeskScreen]) -> Int {
        let id = nextID
        nextID += 1
        let pool = screens.sorted { ($0.frame.w * $0.frame.h) > ($1.frame.w * $1.frame.h) }
        let screen = pool.isEmpty ? nil : pool[buddies.count % pool.count]
        let x: Double
        let y: Double
        let direction: Double
        if let screen {
            let margin = StickMetrics.edgeMargin
            let lo = screen.frame.minX + margin
            let hi = max(lo, screen.frame.maxX - margin)
            let span = max(1, hi - lo)
            let slot = Double(buddies.count + 1)
            x = min(max(lo + span * slot / 8.0, lo), hi)
            y = screen.floorY
            if let biggest = pool.first, screen.id != biggest.id {
                direction = screen.frame.midX < biggest.frame.midX ? 1 : -1
            } else {
                direction = buddies.count % 2 == 0 ? 1 : -1
            }
        } else {
            x = 200
            y = 0
            direction = 1
        }
        let buddy = Buddy(
            id: id,
            kind: kind,
            x: x,
            y: y,
            direction: direction,
            phase: Double(id) * 0.7,
            nextIdea: time + 8 + Double(id),
            soloUntil: time + 0.6
        )
        buddies.append(buddy)
        return id
    }

    public mutating func remove(id: Int) {
        buddies.removeAll { $0.id == id }
    }

    public mutating func removeKind(_ kind: StickKind) {
        buddies.removeAll { $0.kind == kind }
    }

    public mutating func changeKind(id: Int, to kind: StickKind) {
        guard let i = buddies.firstIndex(where: { $0.id == id }) else { return }
        if let j = buddies.firstIndex(where: { $0.kind == kind && $0.id != id }) {
            let old = buddies[i].kind
            buddies[i].kind = kind
            buddies[j].kind = old
        } else {
            buddies[i].kind = kind
        }
    }

    public mutating func say(_ id: Int, _ text: String, seconds: Double) {
        // They stay quiet. Notes stay on the control window.
    }

    public mutating func placePencil(x: Double, y: Double) {
        pencil = Pencil(x: x, y: y, carrier: nil)
    }

    /// Puts the pencil in their hand and they start drawing.
    public mutating func givePencil(to id: Int) {
        guard let i = index(id) else { return }
        if block?.carrier == id {
            block?.x = buddies[i].x
            block?.y = buddies[i].y
            block?.carrier = nil
        }
        pencil = Pencil(x: buddies[i].x + 16, y: buddies[i].y + 68, carrier: id)
        startDraw(i)
    }

    public mutating func hold(id: Int, x: Double, y: Double) {
        guard let i = index(id) else { return }
        buddies[i].mode = .held
        buddies[i].x = x
        buddies[i].y = y - 72
        buddies[i].lift = 0
        if pencil?.carrier == id {
            pencil?.x = x
            pencil?.y = y - 8
        }
        if block?.carrier == id {
            block?.x = x + 14
            block?.y = y - 20
        }
    }

    public mutating func releaseHold(id: Int, screens: [DeskScreen], windows: [DeskWindow]) {
        guard let i = index(id), case .held = buddies[i].mode else { return }
        dropCarry(i)
        beginFall(i, left: nil, screens: screens, windows: windows)
    }

    public mutating func releaseLatches(screens: [DeskScreen], windows: [DeskWindow]) {
        for i in buddies.indices {
            if case .onPointer = buddies[i].mode {
                dropCarry(i)
                beginFall(i, left: nil, screens: screens, windows: windows)
            }
        }
    }

    private mutating func dropCarry(_ i: Int) {
        if pencil?.carrier == buddies[i].id {
            pencil?.x = buddies[i].x
            pencil?.y = buddies[i].y
            pencil?.carrier = nil
        }
        if block?.carrier == buddies[i].id {
            block?.x = buddies[i].x
            block?.y = buddies[i].y
            block?.carrier = nil
        }
    }

    public mutating func setMode(_ id: Int, _ mode: BuddyMode) {
        guard let i = index(id) else { return }
        buddies[i].mode = mode
        if case .seek(let target, _) = mode {
            buddies[i].direction = target >= buddies[i].x ? 1 : -1
        }
    }

    public mutating func tick(dt rawDt: Double, screens: [DeskScreen], windows: [DeskWindow], pointer: Pointer? = nil) {
        if paused { return }
        let dt = min(max(rawDt, 0), 0.05)
        time += dt
        self.pointer = pointer
        ink.removeAll { time - $0.born > 40 }
        if ink.count > 24 {
            ink.removeFirst(ink.count - 24)
        }
        cubes.removeAll { time - $0.born > 50 }
        if cubes.count > 48 {
            cubes.removeFirst(cubes.count - 48)
        }
        for i in buddies.indices where time > buddies[i].speechUntil {
            buddies[i].speech = ""
        }
        pairUp()
        for i in buddies.indices {
            update(i, dt: dt, screens: screens, windows: windows)
            applyPose(i)
        }
    }

    private func index(_ id: Int) -> Int? {
        buddies.firstIndex { $0.id == id }
    }

    private mutating func pairUp() {
        let free = buddies.indices.filter { index in
            if case .wander = buddies[index].mode {
                return time >= buddies[index].soloUntil
            }
            return false
        }
        var used = Set<Int>()
        for i in free {
            if used.contains(i) { continue }
            for j in free where j > i && !used.contains(j) {
                let a = buddies[i]
                let b = buddies[j]
                let near = hypot(a.x - b.x, a.y - b.y) < 64 && abs(a.y - b.y) < 36
                guard near else { continue }
                let facing = (a.direction > 0 && b.x >= a.x) || (a.direction < 0 && b.x <= a.x)
                let otherFacing = (b.direction > 0 && a.x >= b.x) || (b.direction < 0 && a.x <= b.x)
                let style: SocialStyle
                if facing && otherFacing {
                    style = rng.chance(0.82) ? .spar : .highFive
                } else if rng.chance(0.7) {
                    style = .spar
                } else {
                    style = .wave
                }
                let until = time + (style == .spar ? 3.4 : 1.0)
                buddies[i].mode = .social(partner: b.id, style: style, until: until)
                buddies[j].mode = .social(partner: a.id, style: style, until: until)
                buddies[i].direction = b.x >= a.x ? 1 : -1
                buddies[j].direction = a.x >= b.x ? 1 : -1
                used.insert(i)
                used.insert(j)
                break
            }
        }
    }

    private mutating func update(_ i: Int, dt: Double, screens: [DeskScreen], windows: [DeskWindow]) {
        switch buddies[i].mode {
        case .wander:
            wander(i, dt: dt, screens: screens, windows: windows, speed: StickMetrics.walkSpeed)
        case .hop(let fromX, let fromY, let toX, let toY, let t):
            let next = t + dt / 0.45
            if next >= 1 {
                buddies[i].x = toX
                buddies[i].y = toY
                buddies[i].lift = 0
                restoreAfterCrossing(i)
            } else {
                let p = min(max(next, 0), 1)
                buddies[i].x = fromX + (toX - fromX) * p
                buddies[i].y = fromY + (toY - fromY) * p
                buddies[i].mode = .hop(fromX: fromX, fromY: fromY, toX: toX, toY: toY, t: p)
                buddies[i].phase += dt * 7
            }
        case .jump(let fromX, let fromY, let toX, let toY, let t, let next):
            let p = min(1, t + dt / 0.34)
            let s = p * p * (3 - 2 * p)
            buddies[i].x = fromX + (toX - fromX) * s
            buddies[i].y = fromY + (toY - fromY) * s
            buddies[i].lift = 0
            if p >= 1 {
                buddies[i].x = toX
                buddies[i].y = toY
                switch next {
                case .climb(let job):
                    if supportGone(job, windows: windows) {
                        beginFall(i, left: job.windowID, screens: screens, windows: windows)
                    } else {
                        buddies[i].mode = .climb(job, t: 0)
                        buddies[i].phase = 0
                    }
                case .hang(let spot):
                    placeHang(i, spot, screens: screens, windows: windows)
                }
            } else {
                buddies[i].mode = .jump(fromX: fromX, fromY: fromY, toX: toX, toY: toY, t: p, next: next)
                buddies[i].phase += dt * 8
            }
        case .seek(let targetX, let job):
            seek(i, targetX: targetX, job: job, dt: dt, screens: screens, windows: windows)
        case .climb(let job, let elapsed):
            if supportGone(job, windows: windows) {
                beginFall(i, left: job.windowID, screens: screens, windows: windows)
                break
            }
            let sample = sampleClimb(fromY: job.fromY, toY: job.toY, elapsed: elapsed + dt)
            let mid = (job.minX + job.maxX) / 2
            let facingIn = job.edgeX < mid ? 1.0 : -1.0
            if sample.finished {
                let onTop = min(max(job.edgeX + facingIn * 14, job.minX), job.maxX)
                buddies[i].x = onTop
                buddies[i].y = job.toY
                buddies[i].direction = facingIn
                buddies[i].lift = 0
                if let hang = buddies[i].outing, hang.windowID == job.windowID {
                    placeHang(i, hang, screens: screens, windows: windows)
                    buddies[i].outing = nil
                } else {
                    buddies[i].mode = .ledge(job, stay: job.game ? 8 : 5.5)
                }
            } else {
                let outside = job.edgeX - facingIn * 10
                let onTop = min(max(job.edgeX + facingIn * 14, job.minX), job.maxX)
                buddies[i].x = outside + (onTop - outside) * sample.overEdge
                buddies[i].y = sample.y
                buddies[i].direction = facingIn
                if sample.mantle {
                    buddies[i].phase = -1 - sample.cycle
                } else {
                    buddies[i].phase = sample.leadLeft ? sample.cycle : sample.cycle + 10
                }
                buddies[i].mode = .climb(job, t: elapsed + dt)
            }
        case .fall(let speed, let left):
            fall(i, speed: speed, left: left, dt: dt, screens: screens, windows: windows)
        case .ledge(let job, let stay):
            ledge(i, job: job, stay: stay, dt: dt, screens: screens, windows: windows)
        case .social(let partner, let style, let until):
            social(i, partner: partner, style: style, until: until, dt: dt, screens: screens)
        case .chase(let leader, let until):
            chase(i, leader: leader, until: until, dt: dt, screens: screens)
        case .cheer(let until):
            buddies[i].phase += dt * 9
            if time >= until {
                buddies[i].mode = .wander
                buddies[i].nextIdea = time + 2
            }
        case .hangout(let spot):
            hangout(i, spot: spot, dt: dt, screens: screens, windows: windows)
        case .held:
            buddies[i].phase += dt * 7
        case .onPointer:
            guard let pointer else { break }
            buddies[i].x = pointer.x
            buddies[i].y = pointer.y - 72
            buddies[i].phase += dt * 11
            if pencil?.carrier == buddies[i].id {
                pencil?.x = pointer.x + 10
                pencil?.y = pointer.y - 6
            }
        case .chasePointer(let until):
            chasePointer(i, until: until, dt: dt, screens: screens)
        case .brawl(let windowID, let until, _):
            brawl(i, windowID: windowID, until: until, dt: dt, screens: screens, windows: windows)
        case .fetchPencil:
            fetchPencil(i, dt: dt, screens: screens)
        case .draw(let until, let kind, let step):
            draw(i, until: until, kind: kind, step: step, dt: dt, screens: screens)
        case .holdPencil(let until):
            parkPencil(i)
            if time >= until {
                startDraw(i)
            } else {
                buddies[i].phase += dt * 3
            }
        case .fetchBlock(let windowID):
            fetchBlock(i, windowID: windowID, dt: dt, screens: screens, windows: windows)
        case .mine(let until):
            mine(i, until: until, dt: dt)
        case .build(let until, let placed):
            build(i, until: until, placed: placed, dt: dt)
        }
    }

    public mutating func beginHangout(id: Int, window: DeskWindow, screens: [DeskScreen], playing: Bool, seconds: Double) {
        guard let i = index(id), let spot = hangSpot(for: window, screens: screens) else { return }
        let already = buddies.filter {
            if case .hangout(let hang) = $0.mode { return hang.windowID == window.id }
            return false
        }.count
        let span = spot.maxX - spot.minX
        let x = spot.minX + span * (Double(already + 1) / 6.0)
        let hang = Hangout(
            windowID: window.id,
            minX: spot.minX,
            maxX: spot.maxX,
            y: spot.y,
            until: time + seconds,
            playing: playing,
            frame: window.frame
        )
        let gap = hang.y - buddies[i].y
        buddies[i].resume = nil
        if gap > StickMetrics.jumpReach + 2 {
            buddies[i].outing = hang
            buddies[i].nextIdea = time
            buddies[i].mode = .wander
            return
        }
        let landX = min(max(x, hang.minX), hang.maxX)
        if gap > 12 {
            buddies[i].mode = .jump(
                fromX: buddies[i].x,
                fromY: buddies[i].y,
                toX: landX,
                toY: hang.y,
                t: 0,
                next: .hang(hang)
            )
            buddies[i].direction = landX >= buddies[i].x ? 1 : -1
            return
        }
        buddies[i].x = landX
        placeHang(i, hang, screens: screens, windows: [window])
    }

    private mutating func placeHang(_ i: Int, _ spot: Hangout, screens: [DeskScreen], windows: [DeskWindow]) {
        if let window = windows.first(where: { $0.id == spot.windowID }),
           standingOn(spot, screens: screens),
           windowMoved(window, from: spot.frame) {
            beginFall(i, left: spot.windowID, screens: screens, windows: windows)
            return
        }
        buddies[i].x = min(max(buddies[i].x, spot.minX), spot.maxX)
        buddies[i].y = spot.y
        buddies[i].lift = 0
        buddies[i].outing = nil
        buddies[i].mode = .hangout(spot)
    }

    private func standingOn(_ spot: Hangout, screens: [DeskScreen]) -> Bool {
        guard let here = screen(atX: (spot.minX + spot.maxX) / 2, feetY: spot.y, screens: screens)
            ?? screens.first(where: { spot.minX < $0.frame.maxX && spot.maxX > $0.frame.minX })
        else { return spot.y > 40 }
        return spot.y > here.floorY + 24
    }

    private mutating func hangout(_ i: Int, spot: Hangout, dt: Double, screens: [DeskScreen], windows: [DeskWindow]) {
        let window = windows.first { $0.id == spot.windowID }
        let onWindow = standingOn(spot, screens: screens)
        if window == nil || (onWindow && windowMoved(window!, from: spot.frame)) {
            if onWindow {
                beginFall(i, left: spot.windowID, screens: screens, windows: windows)
            } else {
                buddies[i].mode = .wander
                buddies[i].lift = 0
                buddies[i].nextIdea = time + 5
            }
            return
        }
        if time >= spot.until {
            buddies[i].outing = nil
            if onWindow {
                beginFall(i, left: spot.windowID, screens: screens, windows: windows)
            } else {
                buddies[i].mode = .wander
                buddies[i].lift = 0
                buddies[i].nextIdea = time + 5
            }
            return
        }
        let speed = spot.playing ? StickMetrics.walkSpeed * 0.75 : 48
        var dir = buddies[i].direction >= 0 ? 1.0 : -1.0
        var x = buddies[i].x + dir * speed * dt
        if x >= spot.maxX {
            x = spot.maxX
            dir = -1
        } else if x <= spot.minX {
            x = spot.minX
            dir = 1
        }
        buddies[i].x = x
        buddies[i].y = spot.y
        buddies[i].direction = dir
        buddies[i].phase += dt * (spot.playing ? 10 : 2.5)
        buddies[i].mode = .hangout(spot)
    }

    private mutating func wander(_ i: Int, dt: Double, screens: [DeskScreen], windows: [DeskWindow], speed: Double) {
        if buddies[i].outing != nil, chaseOuting(i, screens: screens, windows: windows) {
            return
        }
        if let here = screen(atX: buddies[i].x, feetY: buddies[i].y, screens: screens),
           buddies[i].y > here.floorY + 20 {
            beginFall(i, left: nil, screens: screens, windows: windows)
            return
        }
        if let launcher = windows.first(where: { isMinecraftLauncher($0.owner) }),
           block == nil,
           pencil?.carrier != buddies[i].id,
           closestWanderer(toX: launcher.frame.midX) == buddies[i].id {
            buddies[i].mode = .fetchBlock(windowID: launcher.id)
            buddies[i].direction = launcher.frame.midX >= buddies[i].x ? 1 : -1
            return
        }
        if let block, block.carrier == nil, closestWanderer(toX: block.x) == buddies[i].id {
            buddies[i].mode = .fetchBlock(windowID: -1)
            buddies[i].direction = block.x >= buddies[i].x ? 1 : -1
            return
        }
        if let pointer, hypot(pointer.x - buddies[i].x, pointer.y - buddies[i].y) < 120, rng.chance(0.02) {
            buddies[i].mode = .onPointer
            return
        }
        if time >= buddies[i].nextIdea {
            buddies[i].nextIdea = time + Double(rng.int(3...6))
            if let pointer, abs(pointer.x - buddies[i].x) < 640, rng.chance(0.2) {
                buddies[i].mode = .chasePointer(until: time + 3.5)
                buddies[i].direction = pointer.x >= buddies[i].x ? 1 : -1
                return
            }
            if pencil?.carrier == buddies[i].id {
                startDraw(i)
                return
            }
            if let pencil, pencil.carrier == nil, canDoodle(hasPencil: true) {
                buddies[i].mode = .fetchPencil
                buddies[i].direction = pencil.x >= buddies[i].x ? 1 : -1
                return
            }
            if block?.carrier == buddies[i].id {
                if (block?.stock ?? 0) > 0 {
                    startBuild(i)
                } else {
                    startMine(i)
                }
                return
            }
            if rng.chance(0.5), let window = windows.min(by: { abs($0.frame.midX - buddies[i].x) < abs($1.frame.midX - buddies[i].x) }) {
                buddies[i].mode = .brawl(windowID: window.id, until: time + 3.2, punching: false)
                return
            }
            if let here = screen(atX: buddies[i].x, feetY: buddies[i].y, screens: screens),
               let game = windows.first(where: { $0.isFront && $0.isGame && intersectionArea($0.frame, here.frame) > 0 }),
               rng.chance(0.55) {
                buddies[i].mode = .cheer(until: time + 1.5)
                buddies[i].direction = game.frame.midX >= buddies[i].x ? 1 : -1
                return
            }
            if rng.chance(0.7),
               let job = ClimbPlanner.nearest(x: buddies[i].x, y: buddies[i].y, screens: screens, windows: windows) {
                buddies[i].mode = .seek(targetX: job.edgeX, job: job)
                buddies[i].direction = job.edgeX >= buddies[i].x ? 1 : -1
                return
            }
        }
        let move = floorStep(
            x: buddies[i].x,
            y: buddies[i].y,
            direction: buddies[i].direction,
            distance: speed * dt,
            screens: screens
        )
        buddies[i].resume = nil
        apply(move, to: i)
        if case .wander = buddies[i].mode {
            buddies[i].phase += dt * 9
        }
    }

    private mutating func seek(_ i: Int, targetX: Double, job: ClimbJob, dt: Double, screens: [DeskScreen], windows: [DeskWindow]) {
        if supportGone(job, windows: windows) {
            buddies[i].mode = .wander
            buddies[i].nextIdea = time + 1
            return
        }
        guard let here = screen(atX: buddies[i].x, feetY: buddies[i].y, screens: screens) else {
            let move = floorStep(x: buddies[i].x, y: buddies[i].y, direction: buddies[i].direction, distance: StickMetrics.walkSpeed * dt, screens: screens)
            apply(move, to: i)
            return
        }
        let above = buddies[i].y > here.floorY + 16
        if above && abs(buddies[i].x - targetX) > 48 {
            buddies[i].resume = .seek(targetX: targetX, job: job)
            beginFall(i, left: nil, screens: screens, windows: windows)
            return
        }
        let onScreen = targetX >= here.frame.minX && targetX <= here.frame.maxX
        if onScreen && abs(buddies[i].x - targetX) < 12 {
            arrive(i, job: job)
            return
        }
        if onScreen {
            let toward = targetX >= buddies[i].x ? 1.0 : -1.0
            buddies[i].direction = toward
            let step = StickMetrics.walkSpeed * dt
            let lo = here.frame.minX + StickMetrics.edgeMargin
            let hi = here.frame.maxX - StickMetrics.edgeMargin
            let clamped = min(max(buddies[i].x + toward * step, lo), hi)
            buddies[i].x = clamped
            if !above {
                buddies[i].y = here.floorY
            }
            buddies[i].phase += dt * 9
            let stuckAtEdge = (clamped == lo && targetX < lo) || (clamped == hi && targetX > hi)
            if abs(clamped - targetX) < 16 || stuckAtEdge {
                arrive(i, job: job)
            }
            return
        }
        buddies[i].direction = targetX >= buddies[i].x ? 1 : -1
        let move = floorStep(
            x: buddies[i].x,
            y: buddies[i].y,
            direction: buddies[i].direction,
            distance: StickMetrics.chaseSpeed * dt,
            screens: screens
        )
        switch move {
        case .hop:
            buddies[i].resume = .seek(targetX: targetX, job: job)
            apply(move, to: i)
        default:
            apply(move, to: i)
            if case .wander = buddies[i].mode {
                buddies[i].mode = .seek(targetX: targetX, job: job)
            }
            buddies[i].phase += dt * 9
        }
    }

    private mutating func ledge(_ i: Int, job: ClimbJob, stay: Double, dt: Double, screens: [DeskScreen], windows: [DeskWindow]) {
        if supportGone(job, windows: windows) {
            beginFall(i, left: job.windowID, screens: screens, windows: windows)
            return
        }
        let nextStay = stay - dt
        if nextStay <= 0 {
            if chaseOuting(i, screens: screens, windows: windows) {
                return
            }
            if let next = ClimbPlanner.nearest(x: buddies[i].x, y: buddies[i].y, screens: screens, windows: windows),
               next.windowID != job.windowID, next.toY > buddies[i].y + 36 {
                buddies[i].mode = .seek(targetX: next.edgeX, job: next)
                buddies[i].direction = next.edgeX >= buddies[i].x ? 1 : -1
                return
            }
            beginFall(i, left: job.windowID, screens: screens, windows: windows)
            return
        }
        let dir = buddies[i].direction >= 0 ? 1.0 : -1.0
        var x = buddies[i].x + dir * StickMetrics.walkSpeed * dt
        var newDir = dir
        if x > job.maxX {
            x = job.maxX
            newDir = -1
        } else if x < job.minX {
            x = job.minX
            newDir = 1
        }
        buddies[i].x = x
        buddies[i].y = job.toY
        buddies[i].direction = newDir
        buddies[i].mode = .ledge(job, stay: nextStay)
        buddies[i].phase += dt * 9
    }

    private func supportGone(_ job: ClimbJob, windows: [DeskWindow]) -> Bool {
        guard let window = windows.first(where: { $0.id == job.windowID }) else { return true }
        return windowMoved(window, from: job.frame)
    }

    private mutating func arrive(_ i: Int, job: ClimbJob) {
        buddies[i].resume = nil
        let gap = job.fromY - buddies[i].y
        if gap > 8 {
            let toY = min(job.fromY, buddies[i].y + StickMetrics.jumpReach)
            buddies[i].mode = .jump(
                fromX: buddies[i].x,
                fromY: buddies[i].y,
                toX: job.edgeX,
                toY: toY,
                t: 0,
                next: .climb(job)
            )
            return
        }
        buddies[i].x = job.edgeX
        buddies[i].y = job.fromY
        buddies[i].mode = .climb(job, t: 0)
        buddies[i].phase = 0
    }

    private mutating func beginFall(_ i: Int, left: Int?, screens: [DeskScreen], windows: [DeskWindow]) {
        let y = buddies[i].y
        if let landing = landingBelow(x: buddies[i].x, y: y, screens: screens, windows: windows, ignoring: left),
           y - landing.y < 10 {
            finishFall(i, landing: landing, screens: screens, windows: windows)
            return
        }
        buddies[i].lift = 0
        buddies[i].mode = .fall(speed: 0, left: left)
    }

    private mutating func fall(_ i: Int, speed: Double, left: Int?, dt: Double, screens: [DeskScreen], windows: [DeskWindow]) {
        let landing = landingBelow(x: buddies[i].x, y: buddies[i].y + 2, screens: screens, windows: windows, ignoring: left)
        let target = landing?.y ?? buddies[i].y
        let velocity = min(980, speed + 1700 * dt)
        let nextY = buddies[i].y - velocity * dt
        if nextY <= target + 0.5 {
            buddies[i].y = target
            buddies[i].lift = 0
            if let landing {
                finishFall(i, landing: landing, screens: screens, windows: windows)
            } else {
                buddies[i].mode = .wander
            }
            return
        }
        buddies[i].y = nextY
        buddies[i].lift = 0
        buddies[i].mode = .fall(speed: velocity, left: left)
        buddies[i].phase += dt * 9
    }

    private mutating func finishFall(_ i: Int, landing: (y: Double, window: DeskWindow?), screens: [DeskScreen], windows: [DeskWindow]) {
        buddies[i].y = landing.y
        buddies[i].lift = 0
        if let window = landing.window,
           let screen = screens.first(where: { intersectionArea($0.frame, window.frame) > 0 }) {
            let minX = max(window.frame.minX + 18, screen.frame.minX + StickMetrics.edgeMargin)
            let maxX = min(window.frame.maxX - 18, screen.frame.maxX - StickMetrics.edgeMargin)
            guard maxX - minX > 24 else {
                restoreAfterCrossing(i)
                return
            }
            let job = ClimbJob(
                windowID: window.id,
                edgeX: window.frame.minX,
                fromY: window.frame.maxY,
                toY: window.frame.maxY,
                minX: minX,
                maxX: maxX,
                game: window.isGame,
                frame: window.frame
            )
            buddies[i].x = min(max(buddies[i].x, minX), maxX)
            buddies[i].resume = nil
            buddies[i].mode = .ledge(job, stay: 3.5)
            return
        }
        restoreAfterCrossing(i)
    }

    private mutating func restoreAfterCrossing(_ i: Int) {
        let resume = buddies[i].resume
        buddies[i].resume = nil
        switch resume {
        case .seek(let target, let job):
            buddies[i].mode = .seek(targetX: target, job: job)
        case .chase(let leader, let until) where time < until:
            buddies[i].mode = .chase(leader: leader, until: until)
        default:
            buddies[i].mode = .wander
            buddies[i].soloUntil = time + 0.4
        }
    }

    /// Climb or jump toward a window they mean to hang out on.
    private mutating func chaseOuting(_ i: Int, screens: [DeskScreen], windows: [DeskWindow]) -> Bool {
        guard let hang = buddies[i].outing else { return false }
        if time > hang.until {
            buddies[i].outing = nil
            return false
        }
        let gap = hang.y - buddies[i].y
        let mid = (hang.minX + hang.maxX) / 2
        if gap <= StickMetrics.jumpReach + 2, abs(buddies[i].x - mid) < 900 {
            if gap > 12 {
                let x = min(max(buddies[i].x, hang.minX), hang.maxX)
                buddies[i].mode = .jump(
                    fromX: buddies[i].x,
                    fromY: buddies[i].y,
                    toX: x,
                    toY: hang.y,
                    t: 0,
                    next: .hang(hang)
                )
            } else {
                buddies[i].x = min(max(buddies[i].x, hang.minX), hang.maxX)
                placeHang(i, hang, screens: screens, windows: windows)
            }
            return true
        }
        if let job = ClimbPlanner.nearest(x: buddies[i].x, y: buddies[i].y, screens: screens, windows: windows),
           job.toY > buddies[i].y + 24 {
            buddies[i].mode = .seek(targetX: job.edgeX, job: job)
            buddies[i].direction = job.edgeX >= buddies[i].x ? 1 : -1
            return true
        }
        return false
    }

    private mutating func social(_ i: Int, partner: Int, style: SocialStyle, until: Double, dt: Double, screens: [DeskScreen]) {
        if let other = buddies.first(where: { $0.id == partner }) {
            buddies[i].direction = other.x >= buddies[i].x ? 1 : -1
        }
        buddies[i].phase += dt * (style == .spar ? 18 : 5)
        guard time >= until else { return }
        let nx = buddies[i].x - buddies[i].direction * (style == .spar ? 30 : 18)
        if screen(atX: nx, feetY: buddies[i].y, screens: screens) != nil {
            buddies[i].x = nx
        }
        buddies[i].soloUntil = time + 2.4
        if style != .spar && buddies[i].id > partner && rng.chance(0.5) {
            buddies[i].mode = .chase(leader: partner, until: time + 6)
        } else {
            buddies[i].mode = .wander
            buddies[i].nextIdea = time + 2
        }
    }

    private mutating func chase(_ i: Int, leader: Int, until: Double, dt: Double, screens: [DeskScreen]) {
        guard time < until, let other = buddies.first(where: { $0.id == leader }) else {
            buddies[i].mode = .wander
            buddies[i].nextIdea = time + 2
            return
        }
        if abs(other.y - buddies[i].y) < 40 && abs(other.x - buddies[i].x) < 56 {
            switch other.mode {
            case .wander, .chase, .cheer, .chasePointer:
                let until = time + 3.2
                buddies[i].mode = .social(partner: other.id, style: .spar, until: until)
                buddies[i].direction = other.x >= buddies[i].x ? 1 : -1
                if let j = index(other.id) {
                    buddies[j].mode = .social(partner: buddies[i].id, style: .spar, until: until)
                    buddies[j].direction = buddies[i].x >= buddies[j].x ? 1 : -1
                }
            default:
                buddies[i].direction = other.direction
                if time >= buddies[i].soloUntil {
                    buddies[i].mode = .wander
                }
                buddies[i].phase += dt * 6
            }
            return
        }
        buddies[i].direction = other.x >= buddies[i].x ? 1 : -1
        let move = floorStep(
            x: buddies[i].x,
            y: buddies[i].y,
            direction: buddies[i].direction,
            distance: StickMetrics.chaseSpeed * dt,
            screens: screens
        )
        if case .hop = move {
            buddies[i].resume = .chase(leader: leader, until: until)
        }
        apply(move, to: i)
        if case .wander = buddies[i].mode {
            buddies[i].mode = .chase(leader: leader, until: until)
        }
        buddies[i].phase += dt * 10
    }

    private mutating func apply(_ move: FloorMove, to i: Int) {
        switch move {
        case .walk(let x, let y, let direction):
            buddies[i].x = x
            buddies[i].y = y
            buddies[i].direction = direction
            if case .hop = buddies[i].mode {
                buddies[i].mode = .wander
            }
        case .hop(let fromX, let fromY, let toX, let toY):
            buddies[i].mode = .hop(fromX: fromX, fromY: fromY, toX: toX, toY: toY, t: 0)
        case .recover(let x, let y):
            buddies[i].x = x
            buddies[i].y = y
            buddies[i].mode = .wander
            buddies[i].lift = 0
        }
    }

    private mutating func chasePointer(_ i: Int, until: Double, dt: Double, screens: [DeskScreen]) {
        guard time < until, let pointer else {
            buddies[i].mode = .wander
            buddies[i].nextIdea = time + 1.2
            return
        }
        if hypot(pointer.x - buddies[i].x, pointer.y - buddies[i].y) < 46 {
            buddies[i].mode = .onPointer
            return
        }
        buddies[i].direction = pointer.x >= buddies[i].x ? 1 : -1
        let move = floorStep(
            x: buddies[i].x,
            y: buddies[i].y,
            direction: buddies[i].direction,
            distance: StickMetrics.chaseSpeed * dt,
            screens: screens
        )
        apply(move, to: i)
        if case .wander = buddies[i].mode {
            buddies[i].mode = .chasePointer(until: until)
        }
        buddies[i].phase += dt * 10
    }

    private mutating func brawl(
        _ i: Int,
        windowID: Int,
        until: Double,
        dt: Double,
        screens: [DeskScreen],
        windows: [DeskWindow]
    ) {
        guard time < until, let window = windows.first(where: { $0.id == windowID }) else {
            buddies[i].mode = .wander
            buddies[i].nextIdea = time + 1.5
            return
        }
        let edge = abs(buddies[i].x - window.frame.minX) <= abs(buddies[i].x - window.frame.maxX)
            ? window.frame.minX
            : window.frame.maxX
        if abs(buddies[i].x - edge) > 20 {
            buddies[i].direction = edge >= buddies[i].x ? 1 : -1
            let move = floorStep(
                x: buddies[i].x,
                y: buddies[i].y,
                direction: buddies[i].direction,
                distance: StickMetrics.walkSpeed * dt,
                screens: screens
            )
            apply(move, to: i)
            if case .wander = buddies[i].mode {
                buddies[i].mode = .brawl(windowID: windowID, until: until, punching: false)
            }
            buddies[i].phase += dt * 9
            return
        }
        buddies[i].x = edge
        buddies[i].direction = window.frame.midX >= buddies[i].x ? 1 : -1
        buddies[i].phase += dt * 16
        buddies[i].mode = .brawl(windowID: windowID, until: until, punching: true)
    }

    private mutating func fetchPencil(_ i: Int, dt: Double, screens: [DeskScreen]) {
        guard var pencil, pencil.carrier == nil else {
            buddies[i].mode = .wander
            buddies[i].nextIdea = time + 1
            return
        }
        if hypot(pencil.x - buddies[i].x, pencil.y - buddies[i].y) < 28 {
            pencil.carrier = buddies[i].id
            self.pencil = pencil
            startDraw(i)
            return
        }
        buddies[i].direction = pencil.x >= buddies[i].x ? 1 : -1
        let move = floorStep(
            x: buddies[i].x,
            y: buddies[i].y,
            direction: buddies[i].direction,
            distance: StickMetrics.walkSpeed * dt,
            screens: screens
        )
        apply(move, to: i)
        if case .wander = buddies[i].mode {
            buddies[i].mode = .fetchPencil
        }
        buddies[i].phase += dt * 9
    }

    private mutating func startDraw(_ i: Int) {
        let look = buddies[i].kind.look
        let kind = rng.int(0...4)
        ink.append(InkStroke(
            xs: [],
            ys: [],
            red: look.red,
            green: look.green,
            blue: look.blue,
            born: time,
            owner: buddies[i].id
        ))
        if ink.count > 24 {
            ink.removeFirst(ink.count - 24)
        }
        buddies[i].mode = .draw(until: time + 2.6, kind: kind, step: 0)
    }

    private mutating func draw(_ i: Int, until: Double, kind: Int, step: Int, dt: Double, screens: [DeskScreen]) {
        if time >= until || step > 72 {
            if pencil?.carrier == buddies[i].id {
                buddies[i].mode = .holdPencil(until: time + 0.7)
            } else {
                buddies[i].mode = .wander
                buddies[i].nextIdea = time + 2
            }
            return
        }
        let spot = doodleOffset(kind: kind, step: step)
        let facing = buddies[i].direction >= 0 ? 1.0 : -1.0
        let x = buddies[i].x + spot.x * facing
        let y = buddies[i].y + spot.y
        if let index = ink.lastIndex(where: { $0.owner == buddies[i].id }) {
            ink[index].xs.append(x)
            ink[index].ys.append(y)
        }
        if pencil?.carrier == buddies[i].id {
            pencil?.x = x
            pencil?.y = y
        }
        buddies[i].phase += dt * 8
        buddies[i].mode = .draw(until: until, kind: kind, step: step + 1)
        if let here = screen(atX: buddies[i].x, feetY: buddies[i].y, screens: screens) {
            buddies[i].y = here.floorY
        }
    }

    private mutating func parkPencil(_ i: Int) {
        guard pencil?.carrier == buddies[i].id else { return }
        let facing = buddies[i].direction >= 0 ? 1.0 : -1.0
        pencil?.x = buddies[i].x + facing * 18
        pencil?.y = buddies[i].y + 68
    }

    private func closestWanderer(toX x: Double) -> Int? {
        buddies
            .filter { buddy in
                guard pencil?.carrier != buddy.id, block?.carrier != buddy.id else { return false }
                if case .wander = buddy.mode { return true }
                return false
            }
            .min { abs($0.x - x) < abs($1.x - x) }?
            .id
    }

    private mutating func parkBlock(_ i: Int) {
        guard block?.carrier == buddies[i].id else { return }
        let facing = buddies[i].direction >= 0 ? 1.0 : -1.0
        block?.x = buddies[i].x + facing * 16
        block?.y = buddies[i].y + 56
    }

    private mutating func takeBlock(_ i: Int) {
        block = CarryBlock(x: buddies[i].x, y: buddies[i].y + 56, carrier: buddies[i].id, stock: 0)
        parkBlock(i)
        startMine(i)
    }

    private mutating func startMine(_ i: Int) {
        buddies[i].mode = .mine(until: time + 1.8)
    }

    private mutating func startBuild(_ i: Int) {
        guard (block?.stock ?? 0) > 0 else {
            startMine(i)
            return
        }
        buddies[i].mode = .build(until: time + 0.28, placed: 0)
    }

    private mutating func fetchBlock(_ i: Int, windowID: Int, dt: Double, screens: [DeskScreen], windows: [DeskWindow]) {
        let targetX: Double
        if windowID >= 0 {
            guard let window = windows.first(where: { $0.id == windowID }) else {
                buddies[i].mode = .wander
                buddies[i].nextIdea = time + 1
                return
            }
            targetX = window.frame.midX
        } else if let block, block.carrier == nil {
            targetX = block.x
        } else {
            buddies[i].mode = .wander
            return
        }
        if abs(buddies[i].x - targetX) < 34 {
            takeBlock(i)
            return
        }
        buddies[i].direction = targetX >= buddies[i].x ? 1 : -1
        let move = floorStep(
            x: buddies[i].x,
            y: buddies[i].y,
            direction: buddies[i].direction,
            distance: StickMetrics.walkSpeed * dt,
            screens: screens
        )
        apply(move, to: i)
        if case .wander = buddies[i].mode {
            buddies[i].mode = .fetchBlock(windowID: windowID)
        }
        buddies[i].phase += dt * 9
    }

    private mutating func mine(_ i: Int, until: Double, dt: Double) {
        guard block?.carrier == buddies[i].id else {
            buddies[i].mode = .wander
            return
        }
        parkBlock(i)
        buddies[i].phase += dt * 16
        if time < until { return }
        if var carried = block {
            carried.stock = min(12, carried.stock + 4)
            block = carried
        }
        startBuild(i)
    }

    private mutating func build(_ i: Int, until: Double, placed: Int, dt: Double) {
        guard block?.carrier == buddies[i].id else {
            buddies[i].mode = .wander
            return
        }
        parkBlock(i)
        buddies[i].phase += dt * 6
        guard time >= until else { return }
        guard var carried = block, carried.stock > 0 else {
            startMine(i)
            return
        }
        let facing = buddies[i].direction >= 0 ? 1.0 : -1.0
        let column = placed % 4
        let row = placed / 4
        cubes.append(BuiltCube(
            x: buddies[i].x + facing * (30 + Double(column) * 22),
            y: buddies[i].y + Double(row) * 22,
            born: time
        ))
        carried.stock -= 1
        block = carried
        parkBlock(i)
        if carried.stock == 0 || placed >= 7 {
            startMine(i)
        } else {
            buddies[i].mode = .build(until: time + 0.28, placed: placed + 1)
        }
    }

    private mutating func applyPose(_ i: Int) {
        switch buddies[i].mode {
        case .wander, .seek, .ledge, .chase, .chasePointer, .fetchPencil, .fetchBlock, .holdPencil:
            buddies[i].pose = .walk
            buddies[i].lift = 0
        case .brawl(_, _, let punching):
            buddies[i].pose = punching ? .spar : .walk
            buddies[i].lift = 0
        case .draw, .build:
            buddies[i].pose = .draw
            buddies[i].lift = 0
        case .mine:
            buddies[i].pose = .spar
            buddies[i].lift = 0
        case .held, .onPointer:
            buddies[i].pose = .dangle
            buddies[i].lift = 0
        case .hop(_, let fromY, _, let toY, let t):
            buddies[i].pose = .hop
            let rise = toY - fromY
            let arc = rise > 10 ? min(16, rise * 0.15) : 0
            buddies[i].lift = sin(min(max(t, 0), 1) * .pi) * arc
        case .jump:
            buddies[i].pose = .hop
            buddies[i].lift = 0
        case .fall:
            buddies[i].pose = .hop
            buddies[i].lift = 0
        case .climb:
            buddies[i].pose = buddies[i].phase < 0 ? .mantle : .climb
            buddies[i].lift = 0
        case .social(_, let style, _):
            switch style {
            case .wave: buddies[i].pose = .wave
            case .highFive: buddies[i].pose = .highFive
            case .spar: buddies[i].pose = .spar
            }
            buddies[i].lift = 0
        case .cheer:
            buddies[i].pose = .cheer
            buddies[i].lift = abs(sin(buddies[i].phase)) * 28
        case .hangout(let spot):
            if spot.playing {
                buddies[i].pose = .cheer
                buddies[i].lift = abs(sin(buddies[i].phase)) * 24
            } else {
                buddies[i].pose = .watch
                buddies[i].lift = 0
            }
        }
    }
}
