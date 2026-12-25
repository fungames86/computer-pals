import AppKit
import SwiftUI
import StickDeskCore

enum Mission {
    case app(pid: Int32, buddyID: Int, until: Date)
    case search(buddyID: Int, before: Set<Int>, until: Date)
}

final class DeskSession: NSObject, ObservableObject {
    @Published var enabled: Set<StickKind> = []
    @Published var paused = false
    @Published var note = ""
    @Published var screenLine = "Looking at your screens…"
    @Published var query = ""
    @Published var appQuery = ""
    @Published var screenRecording = true

    let overlay = OverlayHost()
    let inkBoard = InkBoard()
    let solid = SolidBoard()
    let dock = DockBorrow()
    var world = World(seed: UInt64(Date().timeIntervalSince1970))
    private var timer: Timer?
    private var windows: [DeskWindow] = []
    private var lastWindowFetch = Date.distantPast
    private var lastAccessCheck = Date.distantPast
    private var mission: Mission?
    private var nextImpulse = Date().addingTimeInterval(100)
    private var monitors: [Any] = []
    private var menuOpen = false
    private var doodleSerial: [Int: Int] = [:]
    private var lastDrawStep: [Int: Int] = [:]
    private var dockLook = Date.distantPast
    private var armingHold: Int?
    private var armPoint: NSPoint?
    private var panel: NSWindow?
    private var pauseItem: NSMenuItem?
    private let defaultsKey = "StickDesk.kinds"

    func start() {
        if !CGPreflightScreenCaptureAccess() {
            CGRequestScreenCaptureAccess()
        }
        screenRecording = CGPreflightScreenCaptureAccess()
        dock.restoreIfBorrowed()
        if let app = AppList.best(matching: "Minecraft") {
            inkBoard.blockImage = NSWorkspace.shared.icon(forFile: app.url.path)
        }
        if let settings = AppList.best(matching: "System Settings") ?? AppList.best(matching: "System Preferences") {
            inkBoard.settingsImage = NSWorkspace.shared.icon(forFile: settings.url.path)
        }
        inkBoard.onCube = { [weak self] point in
            guard let self else { return }
            if self.world.undoBuild(atX: point.x, y: point.y) {
                self.note = "That part is back to normal."
            }
        }
        inkBoard.onBlock = { [weak self] _ in
            self?.openHeldBlock()
        }
        loadCast()
        buildPanel()
        buildStatusItem()
        let watched: NSEvent.EventTypeMask = [.leftMouseDown, .leftMouseUp, .leftMouseDragged, .rightMouseDown]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: watched, handler: { [weak self] event in
            self?.mouse(event)
        }) {
            monitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: watched, handler: { [weak self] event in
            if self?.mouse(event) == true { return nil }
            return event
        }) {
            monitors.append(local)
        }
        let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        tick()
        showWindow()
    }

    func showWindow() {
        panel?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func set(_ kind: StickKind, on: Bool) {
        let screens = ScreenProbe.current()
        if on {
            if !world.buddies.contains(where: { $0.kind == kind }) {
                world.add(kind, screens: screens)
            }
        } else {
            world.removeKind(kind)
        }
        syncEnabled()
    }

    func search() {
        lookUp(query, buddy: nil)
    }

    func openApp() {
        guard let app = AppList.best(matching: appQuery) else {
            note = "I can't find that app. Try its full name."
            return
        }
        launch(app, buddy: nil, playing: true)
    }

    private func lookUp(_ raw: String, buddy: Int?) {
        switch kidSearch(raw) {
        case .nope(let message):
            note = message
        case .open(let url):
            guard let link = URL(string: url) else {
                note = "That search did not open."
                return
            }
            let before = Set(windows.map(\.id))
            let id = buddy ?? speakerID() ?? world.add(.orange, screens: ScreenProbe.current())
            note = "Looking up \(raw)."
            NSWorkspace.shared.open(link)
            mission = .search(buddyID: id, before: before, until: Date().addingTimeInterval(8))
            nextImpulse = Date().addingTimeInterval(120)
            syncEnabled()
        }
    }

    private func launch(_ app: InstalledApp, buddy: Int?, playing: Bool) {
        let screens = ScreenProbe.current()
        let id = buddy ?? speakerID() ?? world.add(.orange, screens: screens)
        note = "Opening \(app.name)."
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        let known = Bundle(url: app.url)?.bundleIdentifier
        if let known, let running = NSRunningApplication.runningApplications(withBundleIdentifier: known).first {
            mission = .app(pid: running.processIdentifier, buddyID: id, until: Date().addingTimeInterval(8))
        }
        nextImpulse = Date().addingTimeInterval(120)
        NSWorkspace.shared.openApplication(at: app.url, configuration: config) { [weak self] running, error in
            DispatchQueue.main.async {
                guard let self else { return }
                if let error {
                    self.note = error.localizedDescription
                    self.mission = nil
                    return
                }
                let pid = running?.processIdentifier ?? 0
                if pid != 0 {
                    self.mission = .app(pid: pid, buddyID: id, until: Date().addingTimeInterval(8))
                }
            }
        }
        syncEnabled()
    }

    func togglePause() {
        paused.toggle()
        world.paused = paused
        pauseItem?.title = paused ? "Resume" : "Pause"
    }

    private func loadCast() {
        let screens = ScreenProbe.current()
        let kinds: [StickKind]
        if UserDefaults.standard.object(forKey: defaultsKey) != nil {
            kinds = (UserDefaults.standard.stringArray(forKey: defaultsKey) ?? []).compactMap(StickKind.init(rawValue:))
        } else {
            kinds = [.orange, .red, .blue]
        }
        for kind in kinds {
            world.add(kind, screens: screens)
        }
        syncEnabled()
    }

    private func syncEnabled() {
        enabled = Set(world.buddies.map(\.kind))
        UserDefaults.standard.set(StickKind.allCases.filter { enabled.contains($0) }.map(\.rawValue), forKey: defaultsKey)
    }

    private func speakerID() -> Int? {
        world.buddies.first?.id
    }

    private func tick() {
        let screens = ScreenProbe.current()
        let now = Date()
        if now.timeIntervalSince(lastWindowFetch) > 0.25 {
            windows = WindowProbe.current(screens: screens)
            lastWindowFetch = now
        }
        if now.timeIntervalSince(lastAccessCheck) > 2 {
            let allowed = CGPreflightScreenCaptureAccess()
            if allowed != screenRecording { screenRecording = allowed }
            lastAccessCheck = now
        }
        resolveMission(screens: screens)
        if !paused { maybeAct(screens: screens) }
        world.paused = paused
        solid.refresh()
        world.toolSpots = solid.tools
        if now.timeIntervalSince(dockLook) > 5 {
            dockLook = now
            DispatchQueue.global(qos: .utility).async { [weak self] in
                let pinned = self?.dockHasMinecraft() ?? false
                DispatchQueue.main.async {
                    self?.world.minecraftOnDock = pinned
                }
            }
        }
        let blocks = solid.windows()
        world.setDrawingBlocks(blocks, stamp: solid.collisionStamp)
        let scene = windows + world.drawingFloors
        let mouse = NSEvent.mouseLocation
        world.tick(dt: 1.0 / 30.0, screens: screens, windows: scene, pointer: Pointer(x: mouse.x, y: mouse.y))
        syncSolidInk()
        if world.block?.carrier != nil {
            dock.takeIfNeeded()
        } else {
            dock.putBackIfNeeded()
        }
        inkBoard.render(
            strokes: world.ink,
            cubes: world.cubes,
            block: world.block,
            pencil: world.pencil,
            hoop: world.hoop,
            ball: world.ball,
            screens: screens
        )
        overlay.render(world.buddies)
        let hovering = overlay.hit(NSEvent.mouseLocation, buddies: world.buddies) != nil
        overlay.clickThrough = !(hovering || menuOpen)
        let line = screens.count <= 1
            ? "One screen. They walk along the bottom."
            : "\(screens.count) screens. They hop across when the screens are side by side."
        if screenLine != line { screenLine = line }
    }

    private func resolveMission(screens: [DeskScreen]) {
        guard let mission else { return }
        switch mission {
        case .app(let pid, let buddyID, let until):
            if Date() > until {
                self.mission = nil
                return
            }
            guard let window = windows.first(where: { $0.pid == pid && $0.frame.w > 80 }) else { return }
            gather(buddyID, on: window, screens: screens, playing: true)
            self.mission = nil
        case .search(let buddyID, let before, let until):
            if Date() > until {
                self.mission = nil
                return
            }
            let fresh = windows.first { !before.contains($0.id) && $0.frame.w > 80 }
            let browser = windows.first { isBrowserOwner($0.owner) && $0.frame.w > 80 }
            guard let window = fresh ?? browser else { return }
            gather(buddyID, on: window, screens: screens, playing: false)
            self.mission = nil
        }
    }

    private func maybeAct(screens: [DeskScreen]) {
        guard mission == nil, Date() >= nextImpulse, let wish = world.playWish else { return }
        world.playWish = nil
        nextImpulse = Date().addingTimeInterval(Double.random(in: 100...160))
        guard world.buddies.contains(where: { $0.id == wish.buddyID }) else { return }
        let mine = Int32(getpid())
        switch wish.kind {
        case 0:
            if let show = windows.first(where: { $0.isGame && $0.pid != mine && isStage($0) }) {
                gather(wish.buddyID, on: show, screens: screens, playing: true)
            }
        case 1:
            if let topic = lookUpIdeas.randomElement() {
                lookUp(topic, buddy: wish.buddyID)
            }
        default:
            if let app = AppList.randomPlayable() {
                launch(app, buddy: wish.buddyID, playing: true)
            }
        }
    }

    private func gather(_ id: Int, on window: DeskWindow, screens: [DeskScreen], playing: Bool) {
        var ids = [id]
        for buddy in world.buddies where buddy.id != id {
            if case .wander = buddy.mode { ids.append(buddy.id) }
        }
        for (index, buddyID) in ids.prefix(4).enumerated() {
            world.beginHangout(
                id: buddyID,
                window: window,
                screens: screens,
                playing: playing,
                seconds: 22 + Double(index) * 3
            )
        }
    }

    private func isStage(_ window: DeskWindow) -> Bool {
        if window.owner == solidLineOwner { return false }
        return !window.owner.lowercased().contains("solid draw")
    }

    private func sceneWindows() -> [DeskWindow] {
        windows + solid.windows()
    }

    private func syncSolidInk() {
        if let id = world.pencil?.carrier,
           let buddy = world.buddies.first(where: { $0.id == id }),
           case .draw(_, _, let step) = buddy.mode,
           let pencil = world.pencil {
            if doodleSerial[id] == nil { doodleSerial[id] = 1 }
            let previous = lastDrawStep[id] ?? -1
            if step < previous {
                doodleSerial[id, default: 1] += 1
            }
            lastDrawStep[id] = step
            if step > 0 {
                let serial = doodleSerial[id] ?? 1
                let look = buddy.kind.look
                solid.addPoint(
                    id: 800_000 + id * 1_000 + serial,
                    x: pencil.x,
                    y: pencil.y,
                    width: world.thickLines ? 28 : 14,
                    red: look.red,
                    green: look.green,
                    blue: look.blue
                )
            }
        }
        if let eraserID = world.eraserCarrier,
           let buddy = world.buddies.first(where: { $0.id == eraserID }) {
            solid.erase(x: buddy.x, y: buddy.y + 36, radius: 26)
        }
    }

    private func dockHasMinecraft() -> Bool {
        guard let data = runDefaults(["export", "com.apple.dock", "-"]),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let apps = plist["persistent-apps"] as? [[String: Any]] else { return false }
        return apps.contains { tile in
            let data = tile["tile-data"] as? [String: Any]
            let label = (data?["file-label"] as? String ?? "").lowercased()
            let file = data?["file-data"] as? [String: Any]
            let url = (file?["_CFURLString"] as? String ?? "").lowercased()
            return label.contains("minecraft") || url.contains("minecraft")
        }
    }

    private func runDefaults(_ args: [String]) -> Data? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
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

    func openHeldBlock() {
        guard world.block?.carrier != nil else { return }
        guard let app = AppList.best(matching: "Minecraft") else {
            note = "Minecraft is not on this Mac."
            return
        }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: app.url, configuration: config)
        note = "They still have the block. Clicking it opens Minecraft."
    }

    /// Puts a pencil in one stick's hand. They draw only while they have it.
    func givePencil(to id: Int) {
        guard world.buddies.contains(where: { $0.id == id }) else {
            note = "Bring a stick out first."
            return
        }
        world.givePencil(to: id)
        note = "They have a pencil. They will draw with it."
    }

    func givePencilToFirst() {
        guard let id = world.buddies.first?.id else {
            note = "Bring a stick out first."
            return
        }
        givePencil(to: id)
    }

    func takePencilAway() {
        guard world.pencil != nil else {
            note = "Nobody has a pencil right now."
            return
        }
        world.takePencilAway()
        note = "The pencil is put away."
    }

    @discardableResult
    private func mouse(_ event: NSEvent) -> Bool {
        if menuOpen { return false }
        let point = NSEvent.mouseLocation
        switch event.type {
        case .rightMouseDown:
            guard let id = overlay.hit(point, buddies: world.buddies) else { return false }
            showMenu(for: id)
            return true
        case .leftMouseDown:
            if world.holdingBlock(atX: point.x, y: point.y) {
                openHeldBlock()
                return true
            }
            if world.undoBuild(atX: point.x, y: point.y) {
                note = "That part is back to normal."
                return true
            }
            if world.buddies.contains(where: { if case .onPointer = $0.mode { return true }; return false }) {
                world.releaseLatches(screens: ScreenProbe.current(), windows: sceneWindows())
                armingHold = nil
                return true
            }
            guard let id = overlay.hit(point, buddies: world.buddies) else { return false }
            armingHold = id
            armPoint = point
            return true
        case .leftMouseDragged:
            guard let id = armingHold, let start = armPoint else { return false }
            if hypot(point.x - start.x, point.y - start.y) > 6 {
                world.hold(id: id, x: point.x, y: point.y)
            }
            return true
        case .leftMouseUp:
            guard let id = armingHold else { return false }
            armingHold = nil
            let screens = ScreenProbe.current()
            if let buddy = world.buddies.first(where: { $0.id == id }), case .held = buddy.mode {
                world.releaseHold(id: id, screens: screens, windows: sceneWindows())
                return true
            }
            if overlay.hit(point, buddies: world.buddies) == id {
                showMenu(for: id)
            }
            return true
        default:
            return false
        }
    }

    private func showMenu(for id: Int) {
        guard let buddy = world.buddies.first(where: { $0.id == id }) else { return }
        guard let canvas = overlay.canvas(for: NSEvent.mouseLocation) else { return }
        menuOpen = true
        let menu = NSMenu()
        menu.autoenablesItems = false
        let title = NSMenuItem(title: buddy.kind.displayName, action: nil, keyEquivalent: "")
        title.isEnabled = false
        menu.addItem(title)
        menu.addItem(.separator())

        let swap = NSMenu(title: "Switch")
        for kind in StickKind.allCases {
            let item = NSMenuItem(title: kind.displayName, action: #selector(switchKind(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = "\(id)|\(kind.rawValue)"
            item.state = kind == buddy.kind ? .on : .off
            swap.addItem(item)
        }
        let swapItem = NSMenuItem(title: "Switch character", action: nil, keyEquivalent: "")
        swapItem.submenu = swap
        menu.addItem(swapItem)

        let friend = NSMenuItem(title: "Bring a friend", action: #selector(bringFriend(_:)), keyEquivalent: "")
        friend.target = self
        friend.isEnabled = StickKind.allCases.contains { kind in !world.buddies.contains { $0.kind == kind } }
        menu.addItem(friend)

        let climb = NSMenuItem(title: "Climb a window", action: #selector(climbNearest(_:)), keyEquivalent: "")
        climb.target = self
        climb.representedObject = NSNumber(value: id)
        menu.addItem(climb)

        let holdingPencil = world.pencil?.carrier == id
        let pencil = NSMenuItem(
            title: holdingPencil ? "Take the pencil" : "Give a pencil",
            action: #selector(handPencil(_:)),
            keyEquivalent: ""
        )
        pencil.target = self
        pencil.representedObject = NSNumber(value: id)
        menu.addItem(pencil)

        let look = NSMenuItem(title: "Look something up", action: #selector(focusSearch(_:)), keyEquivalent: "")
        look.target = self
        menu.addItem(look)

        menu.addItem(.separator())
        let remove = NSMenuItem(title: "Leave", action: #selector(removeBuddy(_:)), keyEquivalent: "")
        remove.target = self
        remove.representedObject = NSNumber(value: id)
        menu.addItem(remove)

        let windowPoint = canvas.window?.convertPoint(fromScreen: NSEvent.mouseLocation) ?? .zero
        let local = canvas.convert(windowPoint, from: nil)
        menu.popUp(positioning: nil, at: local, in: canvas)
        menuOpen = false
    }

    @objc private func switchKind(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String else { return }
        let parts = raw.split(separator: "|", maxSplits: 1).map(String.init)
        guard parts.count == 2, let id = Int(parts[0]), let kind = StickKind(rawValue: parts[1]) else { return }
        world.changeKind(id: id, to: kind)
        syncEnabled()
    }

    @objc private func bringFriend(_ sender: NSMenuItem) {
        guard let kind = StickKind.allCases.first(where: { kind in !world.buddies.contains { $0.kind == kind } }) else {
            note = "Everyone is already here."
            return
        }
        set(kind, on: true)
        note = "\(kind.displayName) jumped in."
    }

    @objc private func climbNearest(_ sender: NSMenuItem) {
        guard let id = (sender.representedObject as? NSNumber)?.intValue,
              let buddy = world.buddies.first(where: { $0.id == id }) else { return }
        let screens = ScreenProbe.current()
        guard let job = ClimbPlanner.nearest(x: buddy.x, y: buddy.y, screens: screens, windows: sceneWindows()) else {
            note = "No window close enough to climb."
            return
        }
        world.setMode(id, .seek(targetX: job.edgeX, job: job))
    }

    @objc private func handPencil(_ sender: NSMenuItem) {
        guard let id = (sender.representedObject as? NSNumber)?.intValue else { return }
        if world.pencil?.carrier == id {
            world.takePencilAway()
            note = "The pencil is put away."
        } else {
            givePencil(to: id)
        }
    }

    @objc private func focusSearch(_ sender: NSMenuItem) {
        showWindow()
    }

    @objc private func removeBuddy(_ sender: NSMenuItem) {
        guard let id = (sender.representedObject as? NSNumber)?.intValue,
              let kind = world.buddies.first(where: { $0.id == id })?.kind else { return }
        set(kind, on: false)
    }

    private var statusItem: NSStatusItem?

    private func buildStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.title = "Sticks"
        let menu = NSMenu()
        let show = NSMenuItem(title: "Show Stick Desk", action: #selector(showFromMenu(_:)), keyEquivalent: "")
        show.target = self
        menu.addItem(show)
        let pause = NSMenuItem(title: "Pause", action: #selector(pauseFromMenu(_:)), keyEquivalent: "")
        pause.target = self
        menu.addItem(pause)
        pauseItem = pause
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit Stick Desk", action: #selector(quitFromMenu(_:)), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
        item.menu = menu
        statusItem = item
    }

    @objc private func showFromMenu(_ sender: NSMenuItem) { showWindow() }

    @objc private func pauseFromMenu(_ sender: NSMenuItem) {
        togglePause()
        sender.title = paused ? "Resume" : "Pause"
    }

    @objc private func quitFromMenu(_ sender: NSMenuItem) {
        NSApp.terminate(nil)
    }

    private func buildPanel() {
        let host = NSHostingController(rootView: ControlPane(session: self))
        let panel = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 620),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        panel.title = "Stick Desk"
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.screenSaverWindow)) - 2)
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentViewController = host
        panel.delegate = self
        let biggest = NSScreen.screens.max {
            $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height
        }
        if let screen = biggest ?? NSScreen.screens.first {
            let vis = screen.visibleFrame
            let size = panel.frame.size
            var origin = NSPoint(x: vis.maxX - size.width - 16, y: vis.maxY - size.height - 16)
            origin.x = max(vis.minX + 8, origin.x)
            origin.y = max(vis.minY + 8, origin.y)
            panel.setFrameOrigin(origin)
        }
        self.panel = panel
    }

    func openScreenRecordingSettings() {
        let urls = [
            "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_ScreenCapture",
            "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture",
        ]
        for raw in urls {
            if let url = URL(string: raw) {
                NSWorkspace.shared.open(url)
                return
            }
        }
    }
}

extension DeskSession: NSWindowDelegate {
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        sender.orderOut(nil)
        note = "This window is hidden. The sticks stay. Click Stick Desk in the Dock to bring it back."
        return false
    }
}

struct ControlPane: View {
    @ObservedObject var session: DeskSession

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Stick Desk")
                    .font(.title.bold())
                Text("Fan-drawn stick figures with no black outline. They walk, run, sit, climb walls and windows, and walk on the ceiling. They stay quiet. Drag one to hold it, and a quick toss sends them flying. If one grabs your mouse, click and it lets go. They pretend to grab windows, and your windows stay put.")
                    .fixedSize(horizontal: false, vertical: true)
                Text(session.screenLine)
                    .font(.callout)
                    .foregroundStyle(.secondary)

                Text("Who's out")
                    .font(.headline)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 8) {
                    ForEach(StickKind.allCases) { kind in
                        Toggle(isOn: binding(kind)) {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(color(kind))
                                    .frame(width: 12, height: 12)
                                Text(kind.displayName)
                            }
                        }
                        .toggleStyle(.checkbox)
                    }
                }

                Text("Look something up")
                    .font(.headline)
                HStack {
                    TextField("Anything you want", text: $session.query)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { session.search() }
                    Button("Search") { session.search() }
                }
                Text("They look things up on their own, too. A search you type opens right away, then they stay and watch.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Text("Open an app or a game")
                    .font(.headline)
                HStack {
                    TextField("Minecraft, Safari, Notes", text: $session.appQuery)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { session.openApp() }
                    Button("Open") { session.openApp() }
                }
                Text("They open games and apps by themselves, then play and watch. You can still click through them.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                HStack {
                    Button("Give a pencil") {
                        session.givePencilToFirst()
                    }
                    Button("Take the pencil") {
                        session.takePencilAway()
                    }
                }
                Text("Give a pencil and that stick draws. Take the pencil puts it away. Open Solid Draw to make lines they can stand on. They can take the pencil, marker, or eraser on its side.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("If Minecraft is on the Dock, one of them picks up that launcher icon. It leaves the Dock while they build, then they put it back in the same spot. Click a block they placed and that spot goes back. Click the one in their hand and Minecraft still opens.")
                Text("They open an app or a search when they feel like playing, not all the time. Sometimes they pull a hoop out from the side and play basketball. The ball is the Settings icon. They bounce it, then shoot. Lines you draw in Solid Draw are solid, so they stop and turn instead of walking through them.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Button(session.paused ? "Resume" : "Pause") {
                    session.togglePause()
                }

                if !session.note.isEmpty {
                    Text(session.note)
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if !session.screenRecording {
                    Text("To climb on windows, allow Screen Recording for Stick Desk. They can still walk without it.")
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Open Screen Recording settings") {
                        session.openScreenRecordingSettings()
                    }
                }

                Text("Click a stick for the menu. Drag a stick to hold it. Closing this window keeps them out. Quit from the Sticks menu at the top of the screen.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(width: 460, height: 700)
    }

    private func binding(_ kind: StickKind) -> Binding<Bool> {
        Binding(
            get: { session.enabled.contains(kind) },
            set: { session.set(kind, on: $0) }
        )
    }

    private func color(_ kind: StickKind) -> Color {
        let look = kind.look
        return Color(red: look.red, green: look.green, blue: look.blue)
    }
}
