import SwiftUI

@main
struct ComputerPalsApp: App {
    var body: some Scene {
        WindowGroup {
            DeskScreenView()
        }
    }
}

struct DeskScreenView: View {
    @StateObject private var desk = PhoneDesk()
    @Environment(\.openURL) private var openURL
    @State private var search = ""
    @State private var dragID: Int?
    @State private var holding = false
    @State private var menuID: Int?

    var body: some View {
        GeometryReader { geo in
            let floor: CGFloat = 18
            ZStack(alignment: .top) {
                let _ = desk.frame
                Color(red: 0.86, green: 0.91, blue: 0.95)
                    .ignoresSafeArea()
                Canvas { context, size in
                    var context = context
                    StickDraw.render(
                        context: &context,
                        size: size,
                        world: desk.world,
                        lines: desk.lines,
                        card: desk.card
                    )
                }
                .gesture(drag(height: geo.size.height))

                VStack(spacing: 8) {
                    HStack(spacing: 8) {
                        TextField("Look something up", text: $search)
                            .textFieldStyle(.roundedBorder)
                            .submitLabel(.search)
                            .onSubmit { runSearch() }
                        Button(desk.drawing ? "Done" : "Draw") {
                            desk.drawing.toggle()
                            if !desk.drawing { desk.endLine() }
                        }
                        .buttonStyle(.borderedProminent)
                        if !desk.lines.isEmpty {
                            Button("Clear") { desk.clearLines() }
                                .buttonStyle(.bordered)
                        }
                    }
                    if !desk.note.isEmpty {
                        Text(desk.note)
                            .font(.footnote)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(StickKind.allCases) { kind in
                                Button(kind.displayName) { desk.toggle(kind) }
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 6)
                                    .background(chip(kind), in: Capsule())
                                    .foregroundStyle(kind == .yellow || kind == .victim ? Color.black : Color.white)
                            }
                        }
                    }
                    if let menuID, let buddy = desk.world.buddies.first(where: { $0.id == menuID }) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(buddy.kind.displayName).font(.headline)
                            Button("Give a pencil") {
                                desk.givePencil(to: buddy.id)
                                self.menuID = nil
                            }
                            Button("Take the pencil") {
                                desk.takePencil()
                                self.menuID = nil
                            }
                            Button("Send away") {
                                desk.remove(id: buddy.id)
                                self.menuID = nil
                            }
                            Button("Close") { self.menuID = nil }
                        }
                        .font(.body)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.white, in: RoundedRectangle(cornerRadius: 14))
                    }
                    if let card = desk.card {
                        Text(card.owner)
                            .font(.headline)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(.white.opacity(0.9), in: Capsule())
                            .padding(.top, 80)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, geo.safeAreaInsets.top + 8)
            }
            .onAppear {
                desk.layout(width: geo.size.width, height: geo.size.height, floor: floor)
            }
            .onChange(of: geo.size) { _, size in
                desk.layout(width: size.width, height: size.height, floor: floor)
            }
        }
    }

    private func chip(_ kind: StickKind) -> Color {
        let look = kind.look
        let base = Color(red: look.red, green: look.green, blue: look.blue)
        return desk.has(kind) ? base : base.opacity(0.28)
    }

    private func drag(height: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                let (x, y) = desk.point(from: value.location, height: height)
                if desk.drawing {
                    if !holding {
                        desk.beginLine(x: x, y: y)
                        holding = true
                    } else {
                        desk.extendLine(x: x, y: y)
                    }
                    return
                }
                desk.finger = Pointer(x: x, y: y)
                if dragID == nil {
                    dragID = desk.buddy(atX: x, y: y)
                }
                guard let id = dragID else { return }
                let moved = hypot(value.translation.width, value.translation.height)
                if moved > 12 {
                    holding = true
                    desk.hold(id: id, x: x, y: y)
                }
            }
            .onEnded { value in
                let (x, y) = desk.point(from: value.location, height: height)
                if desk.drawing {
                    desk.endLine()
                } else if holding, let id = dragID {
                    desk.release(id: id)
                } else if let id = dragID {
                    menuID = id
                } else if desk.world.undoBuild(atX: x, y: y) {
                    menuID = nil
                }
                dragID = nil
                holding = false
                desk.finger = nil
            }
    }

    private func runSearch() {
        switch kidSearch(search) {
        case .open(let url):
            if let link = URL(string: url) {
                openURL(link)
            }
            search = ""
            desk.note = ""
        case .nope(let message):
            desk.note = message
        }
    }
}
