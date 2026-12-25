import XCTest
import StickDeskCore

final class StickDeskCoreTests: XCTestCase {
    func testHeightIsOneAndAHalfInches() {
        XCTAssertEqual(StickMetrics.heightPoints, 108, accuracy: 0.001)
        XCTAssertEqual(StickMetrics.heightPoints, 1.5 * 72, accuracy: 0.001)
    }

    func testHopFromMainScreenOntoSideScreen() {
        let move = floorStep(x: 30, y: 30, direction: -1, distance: 40, screens: deskScreens())
        guard case .hop(_, _, let toX, let toY) = move else {
            return XCTFail("expected a hop, got \(move)")
        }
        XCTAssertEqual(toY, 874, accuracy: 0.1)
        XCTAssertLessThan(toX, 0)
    }

    func testHopFromSideScreenBack() {
        let move = floorStep(x: -30, y: 874, direction: 1, distance: 40, screens: deskScreens())
        guard case .hop(_, _, let toX, let toY) = move else {
            return XCTFail("expected a hop, got \(move)")
        }
        XCTAssertEqual(toY, 30, accuracy: 0.1)
        XCTAssertGreaterThan(toX, 0)
    }

    func testTurnAroundAtFarEdge() {
        let move = floorStep(x: 2500, y: 30, direction: 1, distance: 80, screens: deskScreens())
        guard case .walk(_, _, let direction) = move else {
            return XCTFail("expected a turn, got \(move)")
        }
        XCTAssertEqual(direction, -1, accuracy: 0.1)
    }

    func testWorldHopsBetweenScreens() {
        var world = World(seed: 1)
        let screens = deskScreens()
        _ = world.add(.orange, screens: screens)
        world.buddies[0].x = 30
        world.buddies[0].y = 30
        world.buddies[0].direction = -1
        world.buddies[0].mode = .wander
        world.buddies[0].nextIdea = 10_000
        world.buddies[0].soloUntil = 10_000
        var sawHop = false
        for _ in 0..<20 {
            world.tick(dt: 0.05, screens: screens, windows: [])
            if case .hop = world.buddies[0].mode { sawHop = true }
        }
        XCTAssertTrue(sawHop)
    }

    func testSearchAllowsKidTopics() {
        guard case .open(let url) = kidSearch("blue whale") else {
            return XCTFail("blue whale should be allowed")
        }
        XCTAssertTrue(url.hasPrefix("https://duckduckgo.com/?q="))
        XCTAssertTrue(url.contains("blue%20whale"))
        guard case .open = kidSearch("alan becker stick figures") else {
            return XCTFail("the cartoon name should be allowed")
        }
        guard case .open = kidSearch("how do volcanoes work") else {
            return XCTFail("a school question should be allowed")
        }
    }

    func testSearchBlocksAdultAndEmpty() {
        if case .open = kidSearch("porn") {
            XCTFail("adult search should be blocked")
        }
        if case .open = kidSearch("   ") {
            XCTFail("empty search should be blocked")
        }
        if case .open = kidSearch("xxx") {
            XCTFail("xxx should be blocked")
        }
    }

    func testQuartzTopLeftBecomesAppKit() {
        let rect = appKitRect(fromQuartz: 10, originY: 0, width: 100, height: 80, primaryHeight: 1440)
        XCTAssertEqual(rect.x, 10, accuracy: 0.1)
        XCTAssertEqual(rect.y, 1360, accuracy: 0.1)
        XCTAssertEqual(rect.w, 100, accuracy: 0.1)
        XCTAssertEqual(rect.h, 80, accuracy: 0.1)
    }

    func testGameAndBrowserClassification() {
        let screen = DeskScreen(id: "main", frame: RectD(x: 0, y: 0, w: 2560, h: 1440), floorY: 30, isMain: true)
        XCTAssertTrue(isGameWindow(owner: "Minecraft", frame: RectD(x: 0, y: 0, w: 200, h: 200), screen: screen))
        XCTAssertFalse(isGameWindow(owner: "Safari", frame: RectD(x: 0, y: 0, w: 2400, h: 1300), screen: screen))
        XCTAssertFalse(isGameWindow(owner: "Notes", frame: RectD(x: 0, y: 0, w: 2400, h: 1300), screen: screen))
        XCTAssertTrue(isGameWindow(owner: "Hollow Knight", frame: RectD(x: 40, y: 40, w: 2400, h: 1300), screen: screen))
        XCTAssertTrue(isBrowserOwner("Google Chrome"))
        XCTAssertFalse(isBrowserOwner("Minecraft"))
    }

    func testBuddiesGreetWhenTheyMeet() {
        var world = World(seed: 1)
        let screen = DeskScreen(id: "main", frame: RectD(x: 0, y: 0, w: 2560, h: 1440), floorY: 30, isMain: true)
        _ = world.add(.orange, screens: [screen])
        _ = world.add(.red, screens: [screen])
        world.buddies[0].x = 500
        world.buddies[0].y = 30
        world.buddies[0].direction = 1
        world.buddies[0].mode = .wander
        world.buddies[0].soloUntil = 0
        world.buddies[1].x = 540
        world.buddies[1].y = 30
        world.buddies[1].direction = -1
        world.buddies[1].mode = .wander
        world.buddies[1].soloUntil = 0
        world.tick(dt: 0.05, screens: [screen], windows: [])
        guard case .social = world.buddies[0].mode else {
            return XCTFail("orange should greet, mode \(world.buddies[0].mode)")
        }
        guard case .social = world.buddies[1].mode else {
            return XCTFail("red should greet, mode \(world.buddies[1].mode)")
        }
        XCTAssertEqual(world.buddies[0].speech, "")
        XCTAssertEqual(world.buddies[1].speech, "")
    }

    func testClimbOntoAWindow() {
        var world = World(seed: 1)
        let screen = DeskScreen(id: "main", frame: RectD(x: 0, y: 0, w: 2560, h: 1440), floorY: 30, isMain: true)
        let window = DeskWindow(id: 5, pid: 9, owner: "Notes", frame: RectD(x: 400, y: 48, w: 500, h: 420))
        let id = world.add(.blue, screens: [screen])
        world.buddies[0].x = 100
        world.buddies[0].y = 30
        world.buddies[0].nextIdea = 10_000
        world.buddies[0].soloUntil = 10_000
        let job = ClimbPlanner.nearest(x: 100, y: 30, screens: [screen], windows: [window])
        XCTAssertNotNil(job)
        world.setMode(id, .seek(targetX: job!.edgeX, job: job!))
        for _ in 0..<240 {
            world.tick(dt: 0.05, screens: [screen], windows: [window])
        }
        switch world.buddies[0].mode {
        case .ledge, .edgeSit:
            break
        default:
            return XCTFail("expected to stand on the window, mode \(world.buddies[0].mode) y \(world.buddies[0].y)")
        }
        XCTAssertGreaterThan(world.buddies[0].y, 420)
    }

    func testAJumpOnlyReachesTheWindowBottom() {
        let screen = DeskScreen(id: "main", frame: RectD(x: 0, y: 0, w: 2560, h: 1440), floorY: 30, isMain: true)
        let high = DeskWindow(id: 1, pid: 2, owner: "Notes", frame: RectD(x: 300, y: 400, w: 500, h: 300))
        XCTAssertNil(ClimbPlanner.nearest(x: 100, y: 30, screens: [screen], windows: [high]))
        let low = DeskWindow(id: 2, pid: 3, owner: "TextEdit", frame: RectD(x: 320, y: 60, w: 420, h: 240))
        let step = ClimbPlanner.nearest(x: 100, y: 30, screens: [screen], windows: [high, low])
        XCTAssertEqual(step?.windowID, low.id)
        XCTAssertLessThanOrEqual((step?.fromY ?? 999) - 30, StickMetrics.jumpReach + 0.01)
    }

    func testGrippingHandStaysWhileTheBodyRises() {
        let step = StickMetrics.climbStepSeconds
        let start = sampleClimb(fromY: 0, toY: 222, elapsed: step * 0.40)
        let mid = sampleClimb(fromY: 0, toY: 222, elapsed: step * 0.75)
        let end = sampleClimb(fromY: 0, toY: 222, elapsed: step * 0.98)
        XCTAssertGreaterThan(mid.y, start.y)
        XCTAssertFalse(start.mantle)
        let a = climbLimbs(cycle: start.cycle, leadLeft: start.leadLeft, mantle: false)
        let b = climbLimbs(cycle: mid.cycle, leadLeft: mid.leadLeft, mantle: false)
        let c = climbLimbs(cycle: end.cycle, leadLeft: end.leadLeft, mantle: false)
        func hand(_ y: Double, _ swing: Double) -> Double {
            y + 78 - cos(swing) * 32
        }
        let held = hand(start.y, a.armA)
        XCTAssertEqual(hand(mid.y, b.armA), held, accuracy: 0.8)
        XCTAssertEqual(hand(end.y, c.armA), held, accuracy: 0.8)
        XCTAssertGreaterThan(hand(end.y, c.armB), hand(start.y, a.armB) + 8)
    }

    func testTheyFallWhenTheWindowIsTakenAway() {
        var world = World(seed: 1)
        let screen = DeskScreen(id: "main", frame: RectD(x: 0, y: 0, w: 2560, h: 1440), floorY: 30, isMain: true)
        let window = DeskWindow(id: 5, pid: 9, owner: "Notes", frame: RectD(x: 400, y: 200, w: 500, h: 400))
        let id = world.add(.orange, screens: [screen])
        let job = ClimbJob(
            windowID: window.id, edgeX: 400, fromY: 200, toY: 600,
            minX: 418, maxX: 882, game: false, frame: window.frame
        )
        world.buddies[0].x = 520
        world.buddies[0].y = 600
        world.setMode(id, .ledge(job, stay: 20))
        for _ in 0..<50 {
            world.tick(dt: 0.05, screens: [screen], windows: [])
        }
        XCTAssertEqual(world.buddies[0].y, 30, accuracy: 1)
        if case .fall = world.buddies[0].mode {
            XCTFail("they should have landed, mode \(world.buddies[0].mode)")
        }
    }

    func testTheyFallWhenTheWindowMoves() {
        var world = World(seed: 1)
        let screen = DeskScreen(id: "main", frame: RectD(x: 0, y: 0, w: 2560, h: 1440), floorY: 30, isMain: true)
        let window = DeskWindow(id: 5, pid: 9, owner: "Notes", frame: RectD(x: 400, y: 200, w: 500, h: 400))
        let id = world.add(.red, screens: [screen])
        let job = ClimbJob(
            windowID: window.id, edgeX: 400, fromY: 200, toY: 600,
            minX: 418, maxX: 882, game: false, frame: window.frame
        )
        world.buddies[0].x = 520
        world.buddies[0].y = 600
        world.setMode(id, .ledge(job, stay: 20))
        let moved = DeskWindow(id: 5, pid: 9, owner: "Notes", frame: RectD(x: 1100, y: 260, w: 500, h: 400))
        for _ in 0..<50 {
            world.tick(dt: 0.05, screens: [screen], windows: [moved])
        }
        XCTAssertEqual(world.buddies[0].y, 30, accuracy: 1)
    }

    func testTheyLandOnAWindowBelow() {
        var world = World(seed: 1)
        let screen = DeskScreen(id: "main", frame: RectD(x: 0, y: 0, w: 2560, h: 1440), floorY: 30, isMain: true)
        let high = DeskWindow(id: 5, pid: 9, owner: "Notes", frame: RectD(x: 400, y: 320, w: 500, h: 280))
        let lower = DeskWindow(id: 6, pid: 8, owner: "TextEdit", frame: RectD(x: 380, y: 40, w: 560, h: 240))
        let id = world.add(.blue, screens: [screen])
        let job = ClimbJob(
            windowID: high.id, edgeX: 400, fromY: 320, toY: 600,
            minX: 418, maxX: 882, game: false, frame: high.frame
        )
        world.buddies[0].x = 520
        world.buddies[0].y = 600
        world.setMode(id, .ledge(job, stay: 20))
        for _ in 0..<45 {
            world.tick(dt: 0.05, screens: [screen], windows: [lower])
        }
        guard case .ledge(let landed, _) = world.buddies[0].mode else {
            return XCTFail("expected to land on the lower window, mode \(world.buddies[0].mode) y \(world.buddies[0].y)")
        }
        XCTAssertEqual(landed.windowID, lower.id)
        XCTAssertEqual(world.buddies[0].y, lower.frame.maxY, accuracy: 1)
    }

    func testClimbPausesThenPulls() {
        let holdA = sampleClimb(fromY: 0, toY: 180, elapsed: 0.08)
        let holdB = sampleClimb(fromY: 0, toY: 180, elapsed: 0.16)
        XCTAssertEqual(holdA.y, holdB.y, accuracy: 0.01)
        XCTAssertFalse(holdA.mantle)
        let pulling = sampleClimb(fromY: 0, toY: 180, elapsed: 0.40)
        XCTAssertGreaterThan(pulling.y, holdA.y)
        let done = sampleClimb(fromY: 0, toY: 180, elapsed: 20)
        XCTAssertTrue(done.finished)
        XCTAssertEqual(done.y, 180, accuracy: 0.1)
        let mid = sampleClimb(fromY: 30, toY: 600, elapsed: 0.5)
        XCTAssertFalse(mid.finished)
        XCTAssertGreaterThan(mid.y, 30)
        XCTAssertLessThan(mid.y, 600)
    }

    func testTheyPickAGameToOpen() {
        XCTAssertEqual(pickAppToOpen(names: ["Calculator", "Minecraft", "Notes"], unit: 0), "Minecraft")
        XCTAssertEqual(pickAppToOpen(names: ["Notes", "TextEdit"], unit: 0), "Notes")
    }

    func testHangoutOnAGame() {
        var world = World(seed: 1)
        let screen = DeskScreen(id: "main", frame: RectD(x: 0, y: 0, w: 2560, h: 1440), floorY: 30, isMain: true)
        let game = DeskWindow(id: 9, pid: 4, owner: "Minecraft", frame: RectD(x: 200, y: 40, w: 1600, h: 900), isGame: true, isFront: true)
        let id = world.add(.orange, screens: [screen])
        world.beginHangout(id: id, window: game, screens: [screen], playing: true, seconds: 5)
        world.tick(dt: 0.05, screens: [screen], windows: [game])
        guard case .hangout(let spot) = world.buddies[0].mode else {
            return XCTFail("expected them to stay and play, mode \(world.buddies[0].mode)")
        }
        XCTAssertTrue(spot.playing)
        XCTAssertEqual(world.buddies[0].pose, .cheer)
    }

    func testBestAppName() {
        XCTAssertEqual(bestAppName(matching: "notes", names: ["Notes", "Stickies", "Voice Memos"]), "Notes")
        XCTAssertEqual(bestAppName(matching: "Minecraft", names: ["Minecraft", "Mail"]), "Minecraft")
        XCTAssertNil(bestAppName(matching: "   ", names: ["Notes"]))
    }

    func testFriendsStartOnBothScreens() {
        var world = World(seed: 1)
        let screens = deskScreens()
        _ = world.add(.orange, screens: screens)
        _ = world.add(.red, screens: screens)
        XCTAssertGreaterThan(world.buddies[0].x, 0)
        XCTAssertLessThan(world.buddies[1].x, 0)
        XCTAssertEqual(world.buddies[1].direction, 1, accuracy: 0.1)
        XCTAssertEqual(world.buddies[1].y, 874, accuracy: 0.1)
    }

    func testLongWalkStaysOnTheDesk() {
        var world = World(seed: 2)
        let screens = deskScreens()
        _ = world.add(.orange, screens: screens)
        _ = world.add(.red, screens: screens)
        _ = world.add(.blue, screens: screens)
        let window = DeskWindow(id: 3, pid: 4, owner: "TextEdit", frame: RectD(x: 200, y: 80, w: 640, h: 420), isFront: true)
        for _ in 0..<300 {
            world.tick(dt: 1.0 / 30.0, screens: screens, windows: [window])
        }
        XCTAssertEqual(world.buddies.count, 3)
        for buddy in world.buddies {
            XCTAssertTrue(buddy.x.isFinite && buddy.y.isFinite)
            XCTAssertGreaterThan(buddy.x, -1800)
            XCTAssertLessThan(buddy.x, 2700)
        }
    }

    func testTheyDrawOnlyWhenTheyHaveAPencil() {
        XCTAssertFalse(canDoodle(hasPencil: false))
        XCTAssertTrue(canDoodle(hasPencil: true))
        XCTAssertTrue(isMinecraftLauncher("Minecraft Launcher"))
        XCTAssertFalse(isMinecraftLauncher("Notes"))
        XCTAssertTrue(isDrawingTool("Freeform"))
        XCTAssertFalse(isDrawingTool("Minecraft"))
        let first = doodleOffset(kind: 1, step: 0)
        let later = doodleOffset(kind: 1, step: 6)
        XCTAssertNotEqual(first.x, later.x)
    }

    func testWindowsAloneDoNotMakeThemDraw() {
        var world = World(seed: 1)
        let screen = DeskScreen(id: "main", frame: RectD(x: 0, y: 0, w: 2560, h: 1440), floorY: 30, isMain: true)
        _ = world.add(.orange, screens: [screen])
        world.buddies[0].x = 100
        world.buddies[0].y = 30
        world.buddies[0].nextIdea = 0
        let window = DeskWindow(id: 3, pid: 1, owner: "Notes", frame: RectD(x: 400, y: 40, w: 300, h: 220))
        for _ in 0..<80 {
            world.tick(dt: 0.05, screens: [screen], windows: [window])
        }
        XCTAssertTrue(world.ink.isEmpty)
        XCTAssertNil(world.pencil)
    }

    func testGivePencilStartsADrawing() {
        var world = World(seed: 1)
        let screen = DeskScreen(id: "main", frame: RectD(x: 0, y: 0, w: 2560, h: 1440), floorY: 30, isMain: true)
        let id = world.add(.green, screens: [screen])
        world.buddies[0].x = 100
        world.buddies[0].y = 30
        world.givePencil(to: id)
        XCTAssertEqual(world.pencil?.carrier, id)
        for _ in 0..<20 {
            world.tick(dt: 0.05, screens: [screen], windows: [])
        }
        XCTAssertGreaterThan(world.ink.first?.xs.count ?? 0, 2)
        XCTAssertEqual(world.buddies[0].speech, "")
    }

    func testTheyTakeABlockFromTheMinecraftLauncherAndBuild() {
        var world = World(seed: 1)
        let screen = DeskScreen(id: "main", frame: RectD(x: 0, y: 0, w: 2560, h: 1440), floorY: 30, isMain: true)
        let id = world.add(.yellow, screens: [screen])
        world.buddies[0].x = 100
        world.buddies[0].y = 30
        world.buddies[0].nextIdea = 10_000
        world.buddies[0].soloUntil = 10_000
        let launcher = DeskWindow(
            id: 9,
            pid: 2,
            owner: "Minecraft Launcher",
            frame: RectD(x: 400, y: 40, w: 200, h: 300)
        )
        for _ in 0..<180 {
            world.tick(dt: 0.05, screens: [screen], windows: [launcher])
        }
        XCTAssertEqual(world.block?.carrier, id)
        XCTAssertFalse(world.cubes.isEmpty)
    }

    func testTheyPickUpAPencilAndDraw() {
        var world = World(seed: 1)
        let screen = DeskScreen(id: "main", frame: RectD(x: 0, y: 0, w: 2560, h: 1440), floorY: 30, isMain: true)
        let id = world.add(.green, screens: [screen])
        world.buddies[0].x = 100
        world.buddies[0].y = 30
        world.buddies[0].nextIdea = 10_000
        world.buddies[0].soloUntil = 10_000
        world.placePencil(x: 150, y: 30)
        world.setMode(id, .fetchPencil)
        for _ in 0..<30 {
            world.tick(dt: 0.05, screens: [screen], windows: [])
        }
        let count = world.ink.first?.xs.count ?? 0
        XCTAssertGreaterThan(count, 4)
        XCTAssertEqual(world.buddies[0].speech, "")
    }

    func testTheyFightAWindow() {
        var world = World(seed: 1)
        let screen = DeskScreen(id: "main", frame: RectD(x: 0, y: 0, w: 2560, h: 1440), floorY: 30, isMain: true)
        let window = DeskWindow(id: 3, pid: 1, owner: "Notes", frame: RectD(x: 400, y: 40, w: 300, h: 220))
        let id = world.add(.red, screens: [screen])
        world.buddies[0].x = 80
        world.buddies[0].y = 30
        world.buddies[0].nextIdea = 10_000
        world.buddies[0].soloUntil = 10_000
        world.setMode(id, .brawl(windowID: window.id, until: 100, punching: false))
        world.tick(dt: 0.05, screens: [screen], windows: [window])
        XCTAssertGreaterThan(world.buddies[0].x, 80)
    }

    func testTheyHangOnThePointerUntilYouClick() {
        var world = World(seed: 1)
        let screen = DeskScreen(id: "main", frame: RectD(x: 0, y: 0, w: 2560, h: 1440), floorY: 30, isMain: true)
        let id = world.add(.orange, screens: [screen])
        world.setMode(id, .onPointer)
        world.tick(dt: 0.05, screens: [screen], windows: [], pointer: Pointer(x: 500, y: 400))
        XCTAssertEqual(world.buddies[0].x, 500, accuracy: 0.1)
        XCTAssertEqual(world.buddies[0].y, 328, accuracy: 0.1)
        XCTAssertEqual(world.buddies[0].pose, .dangle)
        world.releaseLatches(screens: [screen], windows: [])
        if case .onPointer = world.buddies[0].mode {
            XCTFail("a click should make them let go")
        }
    }

    func testYouCanHoldThemWithTheMouse() {
        var world = World(seed: 1)
        let screen = DeskScreen(id: "main", frame: RectD(x: 0, y: 0, w: 2560, h: 1440), floorY: 30, isMain: true)
        let id = world.add(.blue, screens: [screen])
        world.hold(id: id, x: 300, y: 250)
        world.tick(dt: 0.05, screens: [screen], windows: [])
        XCTAssertEqual(world.buddies[0].x, 300, accuracy: 0.1)
        XCTAssertEqual(world.buddies[0].y, 178, accuracy: 0.1)
        guard case .held = world.buddies[0].mode else {
            return XCTFail("they should stay in your hand, mode \(world.buddies[0].mode)")
        }
    }

    func testWalkKneesPointForward() {
        let pose = stepBend(step: 1, swing: 0.58, lift: 0.38)
        XCTAssertGreaterThan(pose.thighA, 0.3)
        XCTAssertLessThan(pose.shinA, pose.thighA)
        XCTAssertGreaterThan(pose.shinA, 0)
        XCTAssertLessThan(pose.thighB, 0)
        XCTAssertLessThan(pose.shinB, pose.thighB)
        XCTAssertGreaterThan(pose.shinB, -1.05)
        let ground = 44 - pose.drop
        let front = cos(pose.thighA) * 22.88 + cos(pose.shinA) * 21.12
        XCTAssertEqual(ground, front, accuracy: 0.2)
    }

    func testSitBackIsUprightKneesUpBottomOnGround() {
        let pose = sitBend()
        XCTAssertEqual(pose.lean, 0, accuracy: 0.001)
        let hip = 44 - pose.drop
        XCTAssertGreaterThan(hip, -1)
        XCTAssertLessThan(hip, 6)
        func planted(_ thigh: Double, _ shin: Double) {
            let kneeX = sin(thigh) * 22.88
            let kneeY = hip - cos(thigh) * 22.88
            let footY = kneeY - cos(shin) * 21.12
            XCTAssertGreaterThan(kneeX, 0)
            XCTAssertGreaterThan(kneeY, hip + 8)
            XCTAssertEqual(footY, 0, accuracy: 0.6)
        }
        planted(pose.thighA, pose.shinA)
        planted(pose.thighB, pose.shinB)
    }

    func testCreepStaysLowKneesForwardAndMoves() {
        for step in [-1.0, 0.0, 1.0] {
            let pose = creepBend(step: step)
            let hip = 44 - pose.drop
            XCTAssertGreaterThan(hip, 4)
            XCTAssertLessThan(hip, 22)
            XCTAssertLessThan(pose.spine, 14)
            XCTAssertGreaterThan(pose.lean, 12)
            func kneeForward(_ thigh: Double, _ shin: Double) {
                let kneeX = sin(thigh) * 22.88
                let kneeY = hip - cos(thigh) * 22.88
                let footX = kneeX + sin(shin) * 21.12
                let footY = kneeY - cos(shin) * 21.12
                XCTAssertGreaterThan(kneeX, 6)
                XCTAssertGreaterThan(kneeX, footX)
                XCTAssertLessThan(kneeY, hip)
                XCTAssertEqual(footY, 0, accuracy: 0.6)
            }
            kneeForward(pose.thighA, pose.shinA)
            kneeForward(pose.thighB, pose.shinB)
        }
        var world = World(seed: 1)
        let screen = DeskScreen(id: "main", frame: RectD(x: 0, y: 0, w: 2560, h: 1440), floorY: 30, isMain: true)
        let id = world.add(.orange, screens: [screen])
        world.buddies[0].x = 400
        world.buddies[0].y = 30
        world.buddies[0].direction = 1
        world.setMode(id, .creep(until: 100))
        world.tick(dt: 0.05, screens: [screen], windows: [])
        XCTAssertEqual(world.buddies[0].pose, .creep)
        let start = world.buddies[0].x
        for _ in 0..<20 {
            world.tick(dt: 0.05, screens: [screen], windows: [])
        }
        XCTAssertEqual(world.buddies[0].pose, .creep)
        XCTAssertGreaterThan(world.buddies[0].x, start + 15)
    }

    func testSprawlLiesDownWithLegsOut() {
        let pose = sprawlBend()
        let sit = sitBend()
        let hip = 44 - pose.drop
        XCTAssertGreaterThan(hip, 0)
        XCTAssertLessThan(hip, 12)
        XCTAssertLessThan(pose.spine, 8)
        XCTAssertGreaterThan(pose.lean, 24)
        XCTAssertEqual(sit.lean, 0, accuracy: 0.001)
        let shoulderY = hip + pose.spine
        let headBottom = shoulderY + pose.headLift - 15
        XCTAssertLessThan(pose.headLift, 12)
        XCTAssertGreaterThan(headBottom, -2)
        XCTAssertLessThan(headBottom, 4)
        let sitHip = 44 - sit.drop
        let sitKnee = sitHip - cos(sit.thighA) * 22.88
        XCTAssertGreaterThan(sitKnee, sitHip + 8)
        func legOut(_ thigh: Double, _ shin: Double) {
            let kneeX = sin(thigh) * 22.88
            let kneeY = hip - cos(thigh) * 22.88
            let footX = kneeX + sin(shin) * 21.12
            let footY = kneeY - cos(shin) * 21.12
            XCTAssertGreaterThan(abs(footX), 36)
            XCTAssertGreaterThan(abs(footX), abs(kneeX))
            XCTAssertLessThan(kneeY, hip + 4)
            XCTAssertGreaterThan(footY, -2)
            XCTAssertLessThan(footY, 10)
        }
        legOut(pose.thighA, pose.shinA)
        legOut(pose.thighB, pose.shinB)
        var world = World(seed: 1)
        let screen = DeskScreen(id: "main", frame: RectD(x: 0, y: 0, w: 2560, h: 1440), floorY: 30, isMain: true)
        let id = world.add(.blue, screens: [screen])
        world.buddies[0].x = 400
        world.buddies[0].y = 30
        world.setMode(id, .sprawl(until: 100))
        world.tick(dt: 0.05, screens: [screen], windows: [])
        XCTAssertEqual(world.buddies[0].pose, .sprawl)
        for _ in 0..<10 {
            world.tick(dt: 0.05, screens: [screen], windows: [])
        }
        XCTAssertEqual(world.buddies[0].pose, .sprawl)
        XCTAssertEqual(world.buddies[0].x, 400, accuracy: 0.1)
    }

    func testLookHandAtForeheadFeetOnGround() {
        let pose = lookBend()
        let hip = 44 - pose.drop
        XCTAssertEqual(pose.lean, 0, accuracy: 0.001)
        func planted(_ thigh: Double, _ shin: Double) {
            let kneeY = hip - cos(thigh) * 22.88
            let footY = kneeY - cos(shin) * 21.12
            XCTAssertEqual(footY, 0, accuracy: 0.6)
            XCTAssertLessThan(footY, hip - 30)
        }
        planted(pose.thighA, pose.shinA)
        planted(pose.thighB, pose.shinB)

        let shoulderY = hip + (34 - pose.drop * 0.15)
        let shoulderX = pose.lean
        let headY = shoulderY + 16
        let foreheadX = shoulderX + sin(0.52) * 17.5
        let foreheadY = headY + cos(0.52) * 17.5
        let upper = 17.6
        let fore = 14.4
        let jointX = shoulderX + sin(pose.armA) * upper
        let jointY = shoulderY - cos(pose.armA) * upper
        let handX = jointX + sin(pose.armA + pose.elbowA) * fore
        let handY = jointY - cos(pose.armA + pose.elbowA) * fore
        XCTAssertEqual(handX, foreheadX, accuracy: 3)
        XCTAssertEqual(handY, foreheadY, accuracy: 3)
        let reach = hypot(handX - shoulderX, handY - shoulderY)
        XCTAssertGreaterThan(reach, 28)
        XCTAssertLessThan(abs(pose.elbowA), 0.25)
        XCTAssertGreaterThan(handY, jointY + 8)
        XCTAssertGreaterThan(handX, shoulderX + 4)
        XCTAssertGreaterThan(pose.armA, 2.4)

        let downJointY = shoulderY - cos(pose.armB) * upper
        let downHandY = downJointY - cos(pose.armB + pose.elbowB) * fore
        XCTAssertLessThan(pose.armB, 0.8)
        XCTAssertLessThan(downHandY, shoulderY - 16)

        var world = World(seed: 1)
        let screen = DeskScreen(id: "main", frame: RectD(x: 0, y: 0, w: 2560, h: 1440), floorY: 30, isMain: true)
        let id = world.add(.orange, screens: [screen])
        world.buddies[0].x = 400
        world.buddies[0].y = 30
        world.buddies[0].direction = -1
        world.setMode(id, .look(until: 100))
        world.tick(dt: 0.05, screens: [screen], windows: [], pointer: Pointer(x: 900, y: 400))
        XCTAssertEqual(world.buddies[0].pose, .look)
        XCTAssertGreaterThan(world.buddies[0].direction, 0)
        XCTAssertEqual(world.buddies[0].x, 400, accuracy: 0.1)
        XCTAssertEqual(world.buddies[0].y, 30, accuracy: 0.1)
        world.tick(dt: 0.05, screens: [screen], windows: [], pointer: Pointer(x: 80, y: 400))
        XCTAssertEqual(world.buddies[0].pose, .look)
        XCTAssertLessThan(world.buddies[0].direction, 0)
        XCTAssertEqual(world.buddies[0].y, 30, accuracy: 0.1)
    }

    func testReachArmPointsDownFeetOnTheWindow() {
        let pose = reachBend()
        let hip = 44 - pose.drop
        XCTAssertGreaterThan(hip, 12)
        XCTAssertLessThan(hip, 36)
        func planted(_ thigh: Double, _ shin: Double) {
            let kneeX = sin(thigh) * 22.88
            let kneeY = hip - cos(thigh) * 22.88
            let footY = kneeY - cos(shin) * 21.12
            XCTAssertEqual(footY, 0, accuracy: 0.6)
            XCTAssertGreaterThan(kneeY, 4)
            XCTAssertGreaterThan(kneeX, 4)
            XCTAssertLessThan(shin, thigh)
        }
        planted(pose.thighA, pose.shinA)
        planted(pose.thighB, pose.shinB)

        let shoulderY = hip + pose.spine
        let shoulderX = pose.lean
        let upper = 17.6
        let fore = 14.4
        let jointX = shoulderX + sin(pose.armA) * upper
        let jointY = shoulderY - cos(pose.armA) * upper
        let handX = jointX + sin(pose.armA + pose.elbowA) * fore
        let handY = jointY - cos(pose.armA + pose.elbowA) * fore
        XCTAssertLessThan(handY, 0)
        XCTAssertLessThan(handY, jointY)
        XCTAssertLessThan(jointY, shoulderY)
        XCTAssertGreaterThan(handX, shoulderX)
        XCTAssertLessThan(abs(pose.elbowA), 0.25)
        XCTAssertGreaterThan(hypot(handX - shoulderX, handY - shoulderY), 28)
        XCTAssertLessThan(pose.armA, 0.8)

        let otherY = shoulderY - cos(pose.armB) * upper - cos(pose.armB + pose.elbowB) * fore
        XCTAssertGreaterThan(otherY, shoulderY)

        var world = World(seed: 1)
        let screen = DeskScreen(id: "main", frame: RectD(x: 0, y: 0, w: 2560, h: 1440), floorY: 30, isMain: true)
        let window = DeskWindow(id: 4, pid: 1, owner: "Notes", frame: RectD(x: 400, y: 70, w: 360, h: 200))
        let id = world.add(.yellow, screens: [screen])
        world.buddies[0].x = 520
        world.buddies[0].y = 180
        world.setMode(id, .pull(partner: 99, until: 100, windowID: window.id, frame: window.frame))
        world.tick(dt: 0.05, screens: [screen], windows: [window])
        XCTAssertEqual(world.buddies[0].pose, .reach)
        XCTAssertEqual(world.buddies[0].y, window.frame.maxY, accuracy: 0.1)
        for _ in 0..<8 {
            world.tick(dt: 0.05, screens: [screen], windows: [window])
        }
        XCTAssertEqual(world.buddies[0].pose, .reach)
        XCTAssertEqual(world.buddies[0].y, window.frame.maxY, accuracy: 0.1)
    }

    func testEdgeSitBottomOnTheWindowLegsHangDown() {
        let pose = edgeSitBend()
        let sit = sitBend()
        let hip = 44 - pose.drop
        XCTAssertEqual(pose.lean, 0, accuracy: 0.001)
        XCTAssertGreaterThan(hip, -1)
        XCTAssertLessThan(hip, 6)
        let sitKnee = (44 - sit.drop) - cos(sit.thighA) * 22.88
        XCTAssertGreaterThan(sitKnee, 44 - sit.drop)
        func hanging(_ thigh: Double, _ shin: Double) {
            let kneeX = sin(thigh) * 22.88
            let kneeY = hip - cos(thigh) * 22.88
            let footX = kneeX + sin(shin) * 21.12
            let footY = kneeY - cos(shin) * 21.12
            XCTAssertLessThan(kneeY, hip - 10)
            XCTAssertLessThan(footY, kneeY)
            XCTAssertLessThan(footY, -24)
            XCTAssertGreaterThan(footX, 2)
            XCTAssertGreaterThan(thigh, 0)
            XCTAssertLessThan(thigh, 1.2)
        }
        hanging(pose.thighA, pose.shinA)
        hanging(pose.thighB, pose.shinB)

        var world = World(seed: 1)
        let screen = DeskScreen(id: "main", frame: RectD(x: 0, y: 0, w: 2560, h: 1440), floorY: 30, isMain: true)
        let window = DeskWindow(id: 4, pid: 1, owner: "Notes", frame: RectD(x: 400, y: 70, w: 360, h: 200))
        let id = world.add(.blue, screens: [screen])
        world.buddies[0].x = 500
        world.buddies[0].y = 100
        world.setMode(id, .edgeSit(windowID: window.id, until: 100, frame: window.frame))
        world.tick(dt: 0.05, screens: [screen], windows: [window])
        XCTAssertEqual(world.buddies[0].pose, .edgeSit)
        XCTAssertEqual(world.buddies[0].y, window.frame.maxY, accuracy: 0.1)
        XCTAssertEqual(world.buddies[0].x, 500, accuracy: 0.1)
        for _ in 0..<8 {
            world.tick(dt: 0.05, screens: [screen], windows: [window])
        }
        XCTAssertEqual(world.buddies[0].pose, .edgeSit)
        XCTAssertEqual(world.buddies[0].y, window.frame.maxY, accuracy: 0.1)
        XCTAssertEqual(world.buddies[0].x, 500, accuracy: 0.1)
    }

    func testWaveOneArmUpOtherDownFeetOnGround() {
        for step in [-1.0, 0.0, 1.0] {
            let pose = waveBend(step: step)
            let hip = 44 - pose.drop
            XCTAssertEqual(pose.lean, 0, accuracy: 0.001)
            func planted(_ thigh: Double, _ shin: Double) {
                let kneeY = hip - cos(thigh) * 22.88
                let footY = kneeY - cos(shin) * 21.12
                XCTAssertEqual(footY, 0, accuracy: 0.6)
                XCTAssertLessThan(footY, hip - 30)
            }
            planted(pose.thighA, pose.shinA)
            planted(pose.thighB, pose.shinB)

            let shoulderY = hip + (34 - pose.drop * 0.15)
            let upper = 17.6
            let fore = 14.4
            let jointY = shoulderY - cos(pose.armA) * upper
            let handX = sin(pose.armA) * upper + sin(pose.armA + pose.elbowA) * fore
            let handY = jointY - cos(pose.armA + pose.elbowA) * fore
            XCTAssertGreaterThan(pose.armA, 2.4)
            XCTAssertLessThan(pose.armA, 3.2)
            XCTAssertLessThan(abs(pose.elbowA), 0.25)
            XCTAssertGreaterThan(handY, shoulderY + 24)
            XCTAssertGreaterThan(handY, jointY + 8)
            XCTAssertGreaterThan(hypot(handX, handY - shoulderY), 28)

            let downY = shoulderY - cos(pose.armB) * upper - cos(pose.armB + pose.elbowB) * fore
            XCTAssertLessThan(pose.armB, 0.8)
            XCTAssertLessThan(downY, shoulderY - 16)
            XCTAssertGreaterThan(handY, downY + 40)
        }

        var world = World(seed: 1)
        let screen = DeskScreen(id: "main", frame: RectD(x: 0, y: 0, w: 2560, h: 1440), floorY: 30, isMain: true)
        let id = world.add(.green, screens: [screen])
        world.buddies[0].x = 400
        world.buddies[0].y = 30
        world.setMode(id, .social(partner: 99, style: .wave, until: 100))
        world.tick(dt: 0.05, screens: [screen], windows: [])
        XCTAssertEqual(world.buddies[0].pose, .wave)
        XCTAssertEqual(world.buddies[0].y, 30, accuracy: 0.1)
        XCTAssertEqual(world.buddies[0].x, 400, accuracy: 0.1)
        for _ in 0..<8 {
            world.tick(dt: 0.05, screens: [screen], windows: [])
        }
        XCTAssertEqual(world.buddies[0].pose, .wave)
        XCTAssertEqual(world.buddies[0].y, 30, accuracy: 0.1)
        XCTAssertEqual(world.buddies[0].x, 400, accuracy: 0.1)
    }

    func testVictimIsAPlainGrayStick() {
        XCTAssertEqual(StickKind.victim.displayName, "Victim")
        XCTAssertFalse(StickKind.victim.look.hollow)
        XCTAssertFalse(StickKind.victim.look.horns)
        XCTAssertEqual(StickKind.allCases.count, 9)
    }

    func testTheySitStillAndThenWalk() {
        var world = World(seed: 1)
        let screen = DeskScreen(id: "main", frame: RectD(x: 0, y: 0, w: 2560, h: 1440), floorY: 30, isMain: true)
        let id = world.add(.victim, screens: [screen])
        world.buddies[0].x = 400
        world.buddies[0].y = 30
        world.setMode(id, .sit(until: 0.2))
        world.tick(dt: 0.05, screens: [screen], windows: [])
        XCTAssertEqual(world.buddies[0].pose, .sit)
        XCTAssertEqual(world.buddies[0].x, 400, accuracy: 0.1)
        for _ in 0..<6 {
            world.tick(dt: 0.05, screens: [screen], windows: [])
        }
        if case .wander = world.buddies[0].mode {} else {
            XCTFail("sitting should end, mode \(world.buddies[0].mode)")
        }
    }

    func testTheyClimbTheScreenWallOntoTheCeiling() {
        var world = World(seed: 1)
        let screen = DeskScreen(id: "main", frame: RectD(x: 0, y: 0, w: 800, h: 400), floorY: 20, isMain: true)
        let id = world.add(.red, screens: [screen])
        world.buddies[0].x = 780
        world.buddies[0].y = 20
        world.buddies[0].direction = 1
        world.setMode(id, .wall(until: 100))
        for _ in 0..<120 {
            world.tick(dt: 0.05, screens: [screen], windows: [])
        }
        XCTAssertEqual(world.buddies[0].pose, .ceiling)
        XCTAssertEqual(world.buddies[0].y, 400 - 16, accuracy: 1)
        XCTAssertGreaterThan(world.buddies[0].x, 20)
        XCTAssertLessThan(world.buddies[0].x, 780)
    }

    func testTheyTurnAtTheScreenEdgeAndKeepWalking() {
        var world = World(seed: 1)
        let screen = DeskScreen(id: "main", frame: RectD(x: 0, y: 0, w: 800, h: 400), floorY: 20, isMain: true)
        let id = world.add(.orange, screens: [screen])
        world.buddies[0].x = 790
        world.buddies[0].y = 20
        world.buddies[0].direction = 1
        world.buddies[0].nextIdea = 10_000
        world.setMode(id, .wander)
        let start = world.buddies[0].x
        var turned = false
        var walkedBack = false
        for _ in 0..<40 {
            world.tick(dt: 0.05, screens: [screen], windows: [])
            if world.buddies[0].direction < 0 { turned = true }
            if world.buddies[0].x < start - 20 { walkedBack = true }
        }
        XCTAssertTrue(turned)
        XCTAssertTrue(walkedBack)
        XCTAssertEqual(world.buddies[0].pose, .walk)
        XCTAssertEqual(world.buddies[0].y, 20, accuracy: 0.1)

        world.buddies[0].x = 790
        world.buddies[0].y = 400 - 16
        world.buddies[0].direction = 1
        world.setMode(id, .ceiling(until: 100))
        world.tick(dt: 0.05, screens: [screen], windows: [])
        XCTAssertEqual(world.buddies[0].pose, .ceiling)
        XCTAssertLessThan(world.buddies[0].direction, 0)
        let ceilingTurn = world.buddies[0].x
        for _ in 0..<8 {
            world.tick(dt: 0.05, screens: [screen], windows: [])
        }
        XCTAssertEqual(world.buddies[0].pose, .ceiling)
        XCTAssertLessThan(world.buddies[0].x, ceilingTurn - 15)
        XCTAssertEqual(world.buddies[0].y, 400 - 16, accuracy: 1)
    }

    func testARunCoversMoreGroundThanAWalk() {
        func travel(_ mode: BuddyMode) -> Double {
            var world = World(seed: 3)
            let screen = DeskScreen(id: "main", frame: RectD(x: 0, y: 0, w: 2560, h: 1440), floorY: 30, isMain: true)
            let id = world.add(.blue, screens: [screen])
            world.buddies[0].x = 200
            world.buddies[0].y = 30
            world.buddies[0].direction = 1
            world.setMode(id, mode)
            for _ in 0..<20 {
                world.tick(dt: 0.05, screens: [screen], windows: [])
            }
            return world.buddies[0].x
        }
        XCTAssertGreaterThan(travel(.run(until: 100)), travel(.wander) + 40)
    }

    func testAFlingCarriesThemSideways() {
        var world = World(seed: 1)
        let screen = DeskScreen(id: "main", frame: RectD(x: 0, y: 0, w: 2560, h: 1440), floorY: 30, isMain: true)
        let id = world.add(.orange, screens: [screen])
        world.buddies[0].x = 200
        world.buddies[0].y = 400
        world.hold(id: id, x: 200, y: 472)
        world.hold(id: id, x: 280, y: 472)
        world.releaseHold(id: id, screens: [screen], windows: [])
        let start = world.buddies[0].x
        world.tick(dt: 0.05, screens: [screen], windows: [])
        XCTAssertGreaterThan(world.buddies[0].x, start + 5)
    }

    func testTheyHangUnderAWindowThenDrop() {
        var world = World(seed: 1)
        let screen = DeskScreen(id: "main", frame: RectD(x: 0, y: 0, w: 2560, h: 1440), floorY: 30, isMain: true)
        let window = DeskWindow(id: 4, pid: 1, owner: "Notes", frame: RectD(x: 300, y: 80, w: 400, h: 240))
        let id = world.add(.green, screens: [screen])
        world.buddies[0].x = 420
        world.buddies[0].y = 80
        world.buddies[0].direction = 1
        world.setMode(id, .under(windowID: window.id, until: 0.4, frame: window.frame))
        world.tick(dt: 0.05, screens: [screen], windows: [window])
        XCTAssertEqual(world.buddies[0].pose, .ceiling)
        XCTAssertEqual(world.buddies[0].y, 80, accuracy: 0.1)
        XCTAssertGreaterThan(world.buddies[0].x, 420)
        for _ in 0..<30 {
            world.tick(dt: 0.05, screens: [screen], windows: [window])
        }
        XCTAssertEqual(world.buddies[0].y, 30, accuracy: 1)
    }

    func testTheyPullAFriendUp() {
        var world = World(seed: 1)
        let screen = DeskScreen(id: "main", frame: RectD(x: 0, y: 0, w: 2560, h: 1440), floorY: 30, isMain: true)
        let window = DeskWindow(id: 4, pid: 1, owner: "Notes", frame: RectD(x: 400, y: 70, w: 360, h: 200))
        let top = world.add(.yellow, screens: [screen])
        let friend = world.add(.purple, screens: [screen])
        let job = ClimbJob(
            windowID: window.id, edgeX: 400, fromY: 70, toY: 270,
            minX: 418, maxX: 742, game: false, frame: window.frame
        )
        world.buddies[0].x = 500
        world.buddies[0].y = 270
        world.buddies[1].x = 500
        world.buddies[1].y = 30
        world.buddies[1].nextIdea = 10_000
        world.setMode(top, .ledge(job, stay: 8))
        var pulled = false
        for _ in 0..<400 {
            world.tick(dt: 0.05, screens: [screen], windows: [window])
            if case .seek = world.buddies.first(where: { $0.id == friend })?.mode {
                pulled = true
                break
            }
            if case .climb = world.buddies.first(where: { $0.id == friend })?.mode {
                pulled = true
                break
            }
        }
        XCTAssertTrue(pulled)
    }

    func testADrawnLineIsAFloor() {
        let stroke = SolidStroke(
            id: 3, width: 16, red: 0.1, green: 0.6, blue: 0.6,
            xs: [300, 520], ys: [140, 140]
        )
        let lines = solidWindows(strokes: [stroke])
        XCTAssertEqual(lines.count, 1)
        XCTAssertGreaterThanOrEqual(lines[0].frame.w, 72)
        XCTAssertEqual(lines[0].frame.maxY, 140, accuracy: 1)
        XCTAssertEqual(lines[0].owner, solidLineOwner)

        var world = World(seed: 1)
        let screen = DeskScreen(id: "main", frame: RectD(x: 0, y: 0, w: 2560, h: 1440), floorY: 30, isMain: true)
        _ = world.add(.orange, screens: [screen])
        world.buddies[0].x = 400
        world.buddies[0].y = 220
        world.buddies[0].mode = .fall(speed: 0, left: nil)
        world.buddies[0].nextIdea = 10_000
        for _ in 0..<40 {
            world.tick(dt: 0.05, screens: [screen], windows: lines)
        }
        XCTAssertEqual(world.buddies[0].y, lines[0].frame.maxY, accuracy: 2)
    }

    func testTheyTakeAPencilFromTheSideAndCanLoseIt() {
        var world = World(seed: 1)
        let screen = DeskScreen(id: "main", frame: RectD(x: 0, y: 0, w: 2560, h: 1440), floorY: 30, isMain: true)
        let id = world.add(.blue, screens: [screen])
        world.buddies[0].x = 100
        world.buddies[0].y = 30
        world.buddies[0].nextIdea = 10_000
        world.toolSpots = [ToolSpot(name: "pencil", frame: RectD(x: 70, y: 10, w: 70, h: 80))]
        world.tick(dt: 0.05, screens: [screen], windows: [])
        XCTAssertEqual(world.pencil?.carrier, id)
        world.takePencilAway()
        XCTAssertNil(world.pencil)
        if case .draw = world.buddies[0].mode {
            XCTFail("they should stop drawing when the pencil is taken")
        }
    }

    func testTheyTakeTheEraserFromTheSide() {
        var world = World(seed: 1)
        let screen = DeskScreen(id: "main", frame: RectD(x: 0, y: 0, w: 2560, h: 1440), floorY: 30, isMain: true)
        let id = world.add(.red, screens: [screen])
        world.buddies[0].x = 100
        world.buddies[0].y = 30
        world.buddies[0].nextIdea = 10_000
        world.toolSpots = [ToolSpot(name: "eraser", frame: RectD(x: 70, y: 10, w: 70, h: 80))]
        world.tick(dt: 0.05, screens: [screen], windows: [])
        XCTAssertEqual(world.eraserCarrier, id)
        XCTAssertNil(world.pencil)
    }

    func testClickingABuiltBlockPutsItBack() {
        var world = World(seed: 1)
        world.cubes = [BuiltCube(x: 100, y: 40, born: 0), BuiltCube(x: 200, y: 40, born: 0)]
        XCTAssertTrue(world.undoBuild(atX: 100, y: 50))
        XCTAssertEqual(world.cubes.count, 1)
        XCTAssertEqual(world.cubes[0].x, 200, accuracy: 0.1)
        XCTAssertFalse(world.undoBuild(atX: 800, y: 50))
    }

    func testTheyPopOutFromTheSide() {
        var world = World(seed: 1)
        let screen = DeskScreen(id: "main", frame: RectD(x: 0, y: 0, w: 2560, h: 1440), floorY: 30, isMain: true)
        _ = world.add(.orange, screens: [screen])
        world.buddies[0].x = 40
        world.buddies[0].y = 30
        world.buddies[0].nextIdea = 10_000
        world.buddies[0].mode = .pop(edgeX: -56, floorY: 30, inward: 1, until: 10, hiding: false)
        world.tick(dt: 0.05, screens: [screen], windows: [])
        XCTAssertLessThan(world.buddies[0].x, 0)
        for _ in 0..<24 {
            world.tick(dt: 0.05, screens: [screen], windows: [])
        }
        XCTAssertGreaterThan(world.buddies[0].x, 0)
        if case .wander = world.buddies[0].mode {
        } else {
            XCTFail("expected them back on the floor, mode \(world.buddies[0].mode)")
        }
    }

    func testTheHoopSlidesOutAndTheyShoot() {
        var world = World(seed: 1)
        let screen = DeskScreen(id: "main", frame: RectD(x: 0, y: 0, w: 1200, h: 800), floorY: 30, isMain: true)
        _ = world.add(.orange, screens: [screen])
        world.buddies[0].x = 200
        world.buddies[0].y = 30
        world.buddies[0].nextIdea = 10_000
        world.hoop = Hoop(anchorX: 0, inward: 1, floorY: 30, slide: 0, until: 20, away: false)
        world.buddies[0].mode = .hoop(until: 20)
        var low = 10_000.0
        var high = 0.0
        var shot = false
        for _ in 0..<80 {
            world.tick(dt: 0.05, screens: [screen], windows: [])
            if let ball = world.ball {
                low = min(low, ball.y)
                high = max(high, ball.y)
                if ball.shooting { shot = true }
            }
        }
        XCTAssertGreaterThan(world.hoop?.slide ?? 0, 0.8)
        XCTAssertNotNil(world.ball)
        XCTAssertGreaterThan(world.ball?.y ?? 0, 40)
        XCTAssertGreaterThan(high - low, 30)
        XCTAssertTrue(shot)
    }

    func testTheyCannotWalkThroughADrawing() {
        let stroke = SolidStroke(
            id: 9, width: 18, red: 0.2, green: 0.75, blue: 0.3,
            xs: [400, 400], ys: [10, 240]
        )
        let lines = solidWindows(strokes: [stroke])
        XCTAssertGreaterThan(lines.count, 2)
        let floor = SolidStroke(
            id: 4, width: 16, red: 0.1, green: 0.6, blue: 0.6,
            xs: [300, 520], ys: [140, 140]
        )
        let floors = solidWindows(strokes: [floor])
        let along = drawingStop(fromX: 360, toX: 420, feetY: 140, windows: floors)
        XCTAssertEqual(along, 420, accuracy: 1)

        var world = World(seed: 1)
        let screen = DeskScreen(id: "main", frame: RectD(x: 0, y: 0, w: 2560, h: 1440), floorY: 30, isMain: true)
        _ = world.add(.blue, screens: [screen])
        world.buddies[0].x = 120
        world.buddies[0].y = 30
        world.buddies[0].direction = 1
        world.buddies[0].nextIdea = 10_000
        for _ in 0..<80 {
            world.tick(dt: 0.05, screens: [screen], windows: lines)
        }
        XCTAssertLessThan(world.buddies[0].x, 390)
        XCTAssertLessThan(world.buddies[0].direction, 0)

        var xs: [Double] = []
        var ys: [Double] = []
        for i in 0..<500 {
            xs.append(Double(i) * 4)
            ys.append(200 + Double((i % 24) - 12) * 6)
        }
        let wavy = solidWindows(strokes: [
            SolidStroke(id: 11, width: 16, red: 0.2, green: 0.4, blue: 0.9, xs: xs, ys: ys)
        ])
        XCTAssertLessThan(wavy.count, 140)
        XCTAssertGreaterThan(wavy.count, 4)
    }

    func testTheyDoNotBuildWithoutTheBlock() {
        var world = World(seed: 1)
        let screen = DeskScreen(id: "main", frame: RectD(x: 0, y: 0, w: 800, h: 600), floorY: 30, isMain: true)
        _ = world.add(.yellow, screens: [screen])
        world.buddies[0].x = 200
        world.buddies[0].y = 30
        world.buddies[0].nextIdea = 0
        for _ in 0..<40 {
            world.tick(dt: 0.05, screens: [screen], windows: [])
        }
        XCTAssertTrue(world.cubes.isEmpty)
        XCTAssertNil(world.block)
    }

    private func deskScreens() -> [DeskScreen] {
        [
            DeskScreen(id: "benq", frame: RectD(x: 0, y: 0, w: 2560, h: 1440), floorY: 30, isMain: true),
            DeskScreen(id: "air", frame: RectD(x: -1710, y: 874, w: 1710, h: 1107), floorY: 874),
        ]
    }
}
