import ClackKit
import SwiftUI

/// Home: keyboards as objects on lit shelves. The one in your keyboard sits in the light,
/// others you own sit unlit, sealed boxes are the store, and Paper peeks up from below.
struct ShelfHome: View {
    @State private var model = ShelfModel()
    @State private var path: [ThemeID] = []
    @State private var sealedBox: ThemeID?
    @State private var showPaper = false
    @State private var toast: String?
    @Environment(\.scenePhase) private var phase

    var body: some View {
        NavigationStack(path: $path) {
            ZStack(alignment: .bottom) {
                PlasterBackground()
                ScrollView {
                    VStack(spacing: 0) {
                        header
                        litShelf(model.lit)
                        ForEach(model.ownedOthers, id: \.self) { ownedShelf($0) }
                        boxShelf
                        Color.clear.frame(height: 150)
                    }
                }
                .scrollIndicators(.hidden)
                PaperTab(theme: model.lit, weekly: model.weeklyStrikes(model.lit)) { showPaper = true }
                if let toast {
                    Text(toast)
                        .font(Shelf.ui(14, weight: .semibold)).foregroundStyle(Shelf.cream)
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(Capsule().fill(Shelf.ink))
                        .padding(.bottom, 200)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: ThemeID.self) { SpecimenDetail(theme: $0, model: model) }
        }
        .fullScreenCover(item: $sealedBox) { SealedBoxScreen(theme: $0, model: model) }
        .fullScreenCover(isPresented: $showPaper) { PaperScreen(theme: model.lit, pro: model.pro) }
        .onChange(of: phase) { _, p in if p == .active { model.refresh() } }
        .onAppear { model.refresh() }
        .preferredColorScheme(.light)
    }

    private var header: some View {
        HStack {
            Text(Brand.name).font(Shelf.serif(26)).foregroundStyle(Shelf.ink)
            Spacer()
            Button(action: openSettings) {
                Image(systemName: "gearshape").font(.system(size: 17, weight: .medium)).foregroundStyle(Shelf.ink)
                    .frame(width: 40, height: 40).background(Circle().fill(Shelf.ink.opacity(0.06)))
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel("Keyboard settings")
        }
        .padding(.horizontal, 24)
        .padding(.top, 8)
    }

    private func plateRow(_ id: ThemeID, trailing: some View) -> some View {
        HStack {
            Button { path.append(id) } label: {
                BrassPlate(number: ThemeSpec.spec(id).number, name: ThemeSpec.spec(id).name)
            }
            .buttonStyle(PressStyle())
            Spacer()
            trailing
        }
        .padding(.horizontal, 24)
        .padding(.top, 14)
    }

    private func litShelf(_ id: ThemeID) -> some View {
        VStack(spacing: 0) {
            ZStack(alignment: .bottom) {
                Spotlight().frame(height: 200)
                SpecimenView(theme: id, rows: SpecimenView.shelfRows(id), diameter: 24, gap: id == .mechanical ? 4 : 6,
                             rowGap: 4, stagger: id == .typewriter ? 6 : 0)
                    .fixedSize(horizontal: false, vertical: true)
                    .id(id)   // a different theme is a different object, not an update
                    .padding(.bottom, -6)   // key shadows rest on the ledge
            }
            Ledge()
            plateRow(id, trailing: Group {
                if let s = model.status(id), s == "In your keyboard" {
                    Chip(text: s, dot: true)
                } else if model.status(id) != nil {
                    // the full sentence is on the detail view; the shelf gets the short form
                    Button { path.append(id) } label: {
                        Text(model.keyboardAdded ? "Needs Full Access" : "Not turned on yet")
                            .font(Shelf.ui(12, weight: .semibold)).foregroundStyle(Shelf.red)
                    }
                }
            })
        }
        .padding(.top, 8)
    }

    private func ownedShelf(_ id: ThemeID) -> some View {
        VStack(spacing: 0) {
            ZStack(alignment: .bottom) {
                Spotlight(strength: 0.4).frame(height: 180)
                SpecimenView(theme: id, rows: SpecimenView.shelfRows(id), diameter: 22, gap: id == .mechanical ? 4 : 5,
                             rowGap: 4, stagger: id == .typewriter ? 6 : 0)
                    .fixedSize(horizontal: false, vertical: true)
                    .id(id)   // a different theme is a different object, not an update
                    .saturation(0.85).brightness(-0.03)
                    .padding(.bottom, -6)
            }
            Ledge()
            plateRow(id, trailing: Button("Use this one") { withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { model.choose(id) } }
                .font(Shelf.ui(13, weight: .semibold)).foregroundStyle(Shelf.ink)
                .padding(.horizontal, 12).frame(height: 30)
                .background(Capsule().strokeBorder(Shelf.ink.opacity(0.2), lineWidth: 1.5))
                .buttonStyle(PressStyle()))
        }
        .padding(.top, 18)
    }

    private var boxShelf: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .bottom) {
                Spotlight(strength: 0.55).frame(height: 190)
                HStack(alignment: .bottom, spacing: 6) {
                    ForEach(model.sealed, id: \.self) { id in
                        Button { sealedBox = id } label: { SealedBox(theme: id, width: 162) }
                            .buttonStyle(PressStyle())
                            .accessibilityLabel("Sealed box, \(ThemeSpec.spec(id).name). Open")
                    }
                    Button {
                        withAnimation(.spring) { toast = "More keyboards are on the way." }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { withAnimation { toast = nil } }
                    } label: {
                        rendered("box_workshop").resizable().scaledToFit().frame(width: model.sealed.isEmpty ? 190 : 150)
                    }
                    .buttonStyle(PressStyle())
                    .accessibilityLabel("In the workshop. More keyboards are on the way.")
                }
                .padding(.bottom, -22)   // the boxes' rendered shadow sits on the ledge
            }
            Ledge()
            HStack {
                if let id = model.sealed.first {
                    BrassPlate(number: ThemeSpec.spec(id).number, name: ThemeSpec.spec(id).name, dimmed: true)
                    Spacer()
                    Text("Sealed · tap to open").font(Shelf.ui(12, weight: .semibold)).foregroundStyle(Shelf.ink3)
                } else {
                    Spacer()
                    Text("In the workshop").font(Shelf.ui(12, weight: .semibold)).foregroundStyle(Shelf.ink3)
                }
            }
            .padding(.horizontal, 24).padding(.top, 14)
        }
        .padding(.top, 18)
    }
}

/// A theme's box with its lid on.
struct SealedBox: View {
    let theme: ThemeID
    var width: CGFloat
    var lidLift: CGFloat = 0
    var body: some View {
        ZStack {
            rendered("box_\(theme.rawValue)_body").resizable().scaledToFit()
            rendered("box_\(theme.rawValue)_lid").resizable().scaledToFit().offset(y: -lidLift)
        }
        .frame(width: width)
    }
}

extension ThemeID: @retroactive Identifiable {
    public var id: String { rawValue }
}

/// The sheet of Paper peeking up from the bottom of the Shelf.
struct PaperTab: View {
    let theme: ThemeID
    let weekly: Int
    var open: () -> Void
    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Eyebrow(text: "Paper")
                    Spacer()
                    OdometerView(value: weekly)
                }
                HStack(spacing: 2) {
                    Text("Write something").font(.custom(ThemeSpec.spec(theme).paperFontName, size: 19)).foregroundStyle(Color(hex: 0x2A2724))
                    Caret()
                }
                .padding(.top, 14)
                Text(ShelfCopy.weeklyLine(strikes: weekly, theme: theme))
                    .font(Shelf.ui(12)).foregroundStyle(Shelf.ink3).padding(.top, 8)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 24).padding(.top, 22)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 170)
            .background(UnevenRoundedRectangle(topLeadingRadius: 6, topTrailingRadius: 6).fill(Shelf.paper)
                .shadow(color: Color(red: 0.24, green: 0.16, blue: 0.08).opacity(0.3), radius: 18, y: -6))
            .rotationEffect(.degrees(-1.2))
            .padding(.horizontal, 18)
            .offset(y: 62)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("Paper. Write something. \(ShelfCopy.weeklyLine(strikes: weekly, theme: theme))")
    }
}

struct Caret: View {
    @State private var on = true
    var color = Shelf.red
    var body: some View {
        Rectangle().fill(color).frame(width: 2, height: 20).opacity(on ? 1 : 0)
            .onAppear { withAnimation(.easeInOut(duration: 0.5).repeatForever()) { on = false } }
            .accessibilityHidden(true)
    }
}
