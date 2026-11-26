import ClackKit
import SwiftUI

/// A keyboard picked up off the shelf: bigger, live, with a museum-style placard.
struct SpecimenDetail: View {
    let theme: ThemeID
    let model: ShelfModel
    @Environment(\.dismiss) private var dismiss

    private var spec: ThemeSpec { ThemeSpec.spec(theme) }

    var body: some View {
        ZStack {
            PlasterBackground()
            ScrollView {
                VStack(spacing: 0) {
                    ZStack(alignment: .bottom) {
                        Spotlight().frame(height: 300)
                        SpecimenView(theme: theme, rows: Self.detailRows(theme), diameter: 44, gap: theme == .mechanical ? 6 : 10,
                                     rowGap: 8)
                            .frame(height: theme == .typewriter ? 200 : 152)
                            .padding(.bottom, 4)
                    }
                    Ledge()
                    VStack(alignment: .leading, spacing: 0) {
                        BrassPlate(number: spec.number, name: spec.name)
                        Text(Self.headline(theme)).font(Shelf.serif(30)).foregroundStyle(Shelf.ink)
                            .padding(.top, 16).fixedSize(horizontal: false, vertical: true)
                        placard.padding(.top, 20)
                        statusBlock.padding(.top, 28)
                    }
                    .padding(.horizontal, 28)
                    .padding(.top, 22)
                    .padding(.bottom, 40)
                }
            }
            .scrollIndicators(.hidden)
        }
        .overlay(alignment: .topLeading) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left").font(.system(size: 16, weight: .semibold)).foregroundStyle(Shelf.ink)
                    .frame(width: 40, height: 40).background(Circle().fill(Shelf.ink.opacity(0.06)))
            }
            .buttonStyle(PressStyle())
            .padding(.leading, 20).padding(.top, 8)
            .accessibilityLabel("Back")
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var placard: some View {
        VStack(spacing: 0) {
            Divider().overlay(Shelf.ink.opacity(0.12))
            ForEach(spec.placard, id: \.label) { row in
                HStack {
                    Text(row.label).foregroundStyle(Shelf.ink3)
                    Spacer()
                    Text(row.value).foregroundStyle(Shelf.ink)
                }
                .font(Shelf.ui(14)).padding(.vertical, 11)
                Divider().overlay(Shelf.ink.opacity(0.08))
            }
            HStack {
                Text("Strikes").foregroundStyle(Shelf.ink3)
                Spacer()
                OdometerView(value: model.lifetimeStrikes(theme), digits: 6)
            }
            .font(Shelf.ui(14)).padding(.vertical, 9)
            Divider().overlay(Shelf.ink.opacity(0.08))
        }
    }

    @ViewBuilder private var statusBlock: some View {
        switch model.status(theme) {
        case "In your keyboard"?:
            HStack(spacing: 9) {
                Circle().fill(Shelf.green).frame(width: 7, height: 7)
                Text("In your keyboard").font(Shelf.ui(17, weight: .semibold)).foregroundStyle(Shelf.ink)
            }
            .frame(maxWidth: .infinity, minHeight: 56)
            .overlay(Capsule().strokeBorder(Shelf.ink.opacity(0.2), lineWidth: 1.5))
            .accessibilityElement(children: .combine)
        case let s?:
            VStack(alignment: .leading, spacing: 14) {
                Text(s).font(Shelf.ui(15)).foregroundStyle(Shelf.ink2).fixedSize(horizontal: false, vertical: true)
                ShelfButton(title: "Open Settings", action: openSettings)
            }
        case nil:
            ShelfButton(title: "Use this one") {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { model.choose(theme) }
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            }
        }
    }

    static func headline(_ id: ThemeID) -> String {
        switch id {
        case .typewriter: return "A 1960s portable,\nstruck for real."
        case .mechanical: return "A 1985 desk keyboard,\ncream caps and all."
        case .cashRegister: return "A brass shop register,\nbell and all."
        case .arcade: return "An after-school control panel,\nbuttons and all."
        }
    }

    static func detailRows(_ id: ThemeID) -> [[SpecimenKeysView.Key]] {
        let L = { (s: String) in s.map { SpecimenKeysView.Key.char(String($0)) } }
        switch id {
        case .typewriter: return [L("12345"), L("clack"), [.shift, .space(units: 2.6), .delete]]
        case .mechanical, .cashRegister: return [L("12345"), L("clack"), [.shift, .space(units: 2.4), .delete]]
        case .arcade: return [L("12345"), L("clack"), [.shift, .space(units: 2.6), .delete]]
        }
    }
}
