import UIKit

/// One phone screen. The pals use the same world as the Mac app.
final class PhoneDesk: NSObject, ObservableObject {
    @Published private(set) var frame = 0
    @Published var drawing = false
    @Published var note = ""
    @Published private(set) var card: DeskWindow?

    var world = World(seed: 7)
    var finger: Pointer?
    private(set) var lines: [SolidStroke] = []

    private var link: CADisplayLink?
    private var lastTime: CFTimeInterval?
    private var started = false
    private var width: Double = 390
    private var height: Double = 844
    private var floorPad: Double = 34
    private var strokeID = 1
    private var drawingStroke = false
    private var stamp = 0
    private var cardUntil: Double = 0
    private let castKey = "computerPals.cast"

    var screen: DeskScreen {
        DeskScreen(
            id: "phone",
            frame: RectD(x: 0, y: 0, w: max(width, 1), h: max(height, 1)),
            floorY: floorPad,
            isMain: true
        )
    }

    func layout(width: CGFloat, height: CGFloat, floor: CGFloat) {
        guard width > 20, height > 20 else { return }
        self.width = Double(width)
        self.height = Double(height)
        floorPad = max(28, Double(floor))
        guard !started else { return }
        started = true
        let saved = UserDefaults.standard.stringArray(forKey: castKey)
        let kinds = saved?.compactMap(StickKind.init(rawValue:)) ?? [.orange, .red, .blue]
        let cast = kinds.isEmpty ? [StickKind.orange, .red, .blue] : kinds
        for kind in cast where !world.buddies.contains(where: { $0.kind == kind }) {
            world.add(kind, screens: [screen])
        }
        saveCast()
        let link = CADisplayLink(target: self, selector: #selector(step(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 30, preferred: 30)
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    func point(from location: CGPoint, height: CGFloat) -> (Double, Double) {
        (Double(location.x), Double(height - location.y))
    }

    func buddy(atX x: Double, y: Double) -> Int? {
        for buddy in world.buddies.reversed() {
            if abs(buddy.x - x) < 42, y >= buddy.y - 24, y <= buddy.y + 130 {
                return buddy.id
            }
        }
        return nil
    }

    func hold(id: Int, x: Double, y: Double) {
        world.hold(id: id, x: x, y: y)
    }

    func release(id: Int) {
        world.releaseHold(id: id, screens: [screen], windows: sceneWindows())
        world.releaseLatches(screens: [screen], windows: sceneWindows())
    }

    func toggle(_ kind: StickKind) {
        if world.buddies.contains(where: { $0.kind == kind }) {
            world.removeKind(kind)
        } else {
            world.add(kind, screens: [screen])
        }
        saveCast()
        frame += 1
    }

    func remove(id: Int) {
        world.remove(id: id)
        saveCast()
        frame += 1
    }

    func givePencil(to id: Int) {
        world.givePencil(to: id)
    }

    func takePencil() {
        world.takePencilAway()
    }

    func has(_ kind: StickKind) -> Bool {
        world.buddies.contains { $0.kind == kind }
    }

    func beginLine(x: Double, y: Double) {
        drawingStroke = true
        lines.append(SolidStroke(id: strokeID, width: 16, red: 0.12, green: 0.45, blue: 0.62, xs: [x], ys: [y]))
        strokeID += 1
        rebuildLines()
    }

    func extendLine(x: Double, y: Double) {
        guard drawingStroke, !lines.isEmpty else { return }
        let lastX = lines[lines.count - 1].xs.last ?? x
        let lastY = lines[lines.count - 1].ys.last ?? y
        if hypot(x - lastX, y - lastY) < 2 { return }
        lines[lines.count - 1].xs.append(x)
        lines[lines.count - 1].ys.append(y)
        rebuildLines()
    }

    func endLine() {
        drawingStroke = false
        rebuildLines()
    }

    func clearLines() {
        lines.removeAll()
        drawingStroke = false
        rebuildLines()
    }

    @objc private func step(_ link: CADisplayLink) {
        let dt: Double
        if let lastTime {
            dt = min(0.05, max(0, link.timestamp - lastTime))
        } else {
            dt = 1.0 / 30.0
        }
        lastTime = link.timestamp
        if card != nil, world.time >= cardUntil {
            card = nil
        }
        world.tick(dt: dt, screens: [screen], windows: sceneWindows(), pointer: drawing ? nil : finger)
        if let wish = world.playWish {
            world.playWish = nil
            grant(wish)
        }
        frame += 1
    }

    private func sceneWindows() -> [DeskWindow] {
        var windows: [DeskWindow] = []
        if let card {
            windows.append(card)
        }
        windows.append(contentsOf: world.drawingFloors)
        return windows
    }

    private func grant(_ wish: PlayWish) {
        let title: String
        let game: Bool
        switch wish.kind {
        case 1:
            title = "DuckDuckGo"
            game = false
            note = "Looking something up."
        case 2:
            title = "Game"
            game = true
            note = "Opening a game."
        default:
            title = "Game"
            game = true
            note = "Going to play."
        }
        let cardWidth = min(280, width - 48)
        let cardHeight = min(180, height * 0.24)
        let frame = RectD(
            x: (width - cardWidth) / 2,
            y: min(height - cardHeight - 80, floorPad + 160),
            w: cardWidth,
            h: cardHeight
        )
        card = DeskWindow(id: 9001, pid: 0, owner: title, frame: frame, isGame: game, isFront: true)
        cardUntil = world.time + 16
    }

    private func rebuildLines() {
        stamp += 1
        world.setDrawingBlocks(solidWindows(strokes: lines), stamp: stamp)
    }

    private func saveCast() {
        let names = StickKind.allCases.filter { kind in
            world.buddies.contains { $0.kind == kind }
        }.map(\.rawValue)
        UserDefaults.standard.set(names, forKey: castKey)
    }
}
