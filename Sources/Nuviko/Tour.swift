import SwiftUI

/// The first time: a short walk through the window, that can be skipped at any moment. Nothing changes on the Mac.
final class Tour: ObservableObject {
    static let shared = Tour()

    /// A place in the window the tour points at.
    enum Spot: Hashable { case list, summary, page }

    enum Step: CaseIterable {
        case welcome, list, summary, look, ready

        var tab: Tab {
            switch self {
            case .look: return .look
            case .list: return .library
            default: return .home
            }
        }
        var spot: Spot? {
            switch self {
            case .welcome, .ready: return nil
            case .list: return .list
            case .summary: return .summary
            case .look: return .page
            }
        }
        var icon: String {
            switch self {
            case .welcome: return "square.stack.3d.up.fill"
            case .list: return "app.badge.checkmark.fill"
            case .summary: return "arrow.down.circle.fill"
            case .look: return "paintpalette.fill"
            case .ready: return "sparkles"
            }
        }
        var title: String {
            switch self {
            case .welcome: return L("Welcome to Nuviko")
            case .list: return L("All apps in one place")
            case .summary: return L("Always the newest version")
            case .look: return L("App style")
            case .ready: return L("Ready!")
            }
        }
        var text: String {
            switch self {
            case .welcome: return L("Nuviko installs, opens and updates all apps of the family. Shall I show you around? It takes less than a minute.")
            case .list: return L("Click Install and the app is on your Mac in a moment, without the warning of macOS. The small menu on an app has more, such as removing it.")
            case .summary where Hub.shared.isWelcoming: return L("Once you have apps, you see here whether there are new versions. One click updates them all; open apps are closed first and come back by themselves.")
            case .summary: return L("Here you see whether there are new versions. One click updates them all; open apps are closed first and come back by themselves.")
            case .look: return L("Click a theme and you see it right away: the same nine themes as the other apps. One button takes everything back to the standard look.")
            case .ready: return L("Nuviko keeps an eye out from the menu bar, and tells you when there is something new. Your apps and their settings stay as they are.")
            }
        }
    }

    @Published private(set) var step: Step?

    func start() { go(to: .welcome) }
    func next() { move(1) }
    func back() { move(-1) }

    private func move(_ by: Int) {
        guard let step, let now = Step.allCases.firstIndex(of: step) else { return }
        let new = now + by
        if Step.allCases.indices.contains(new) { go(to: Step.allCases[new]) } else if by > 0 { finish() }
    }

    private func go(to new: Step) {
        Navigation.shared.tab = new.tab
        Navigation.shared.detail = nil
        step = new
    }

    func finish() {
        step = nil
        // Without apps the first thing to do is choosing one.
        Navigation.shared.tab = Hub.shared.isWelcoming ? .library : .home
        AppSettings.shared.change { $0.knowsBasics = true }
    }

    /// Keys in the window. True when it did something with it.
    func handle(_ event: NSEvent) -> Bool {
        guard step != nil, event.modifierFlags.intersection([.command, .control, .option]).isEmpty else { return false }
        switch event.keyCode {
        case 53: finish()
        case 123: back()
        case 124, 36, 76: next()
        default: break
        }
        // Nothing below the tour may react.
        return true
    }
}

// MARK: - Pointing at places

struct TourSpots: PreferenceKey {
    static var defaultValue: [Tour.Spot: Anchor<CGRect>] = [:]
    static func reduce(value: inout [Tour.Spot: Anchor<CGRect>], nextValue: () -> [Tour.Spot: Anchor<CGRect>]) { value.merge(nextValue()) { $1 } }
}

extension View {
    /// Adds to the places inside it, instead of replacing them.
    func tourSpot(_ spot: Tour.Spot) -> some View { transformAnchorPreference(key: TourSpots.self, value: .bounds) { $0[spot] = $1 } }
}

/// Dims the window, except for the place it is about, with a card next to it.
struct TourView: View {
    let spots: [Tour.Spot: Anchor<CGRect>]
    @ObservedObject private var tour = Tour.shared
    @Environment(\.style) private var style
    @Environment(\.accessibilityReduceMotion) private var isStill
    private let width = 380.0

    var body: some View {
        if let step = tour.step {
            GeometryReader { space in
                let light = step.spot.flatMap { spots[$0] }.map { space[$0] }
                ZStack(alignment: .topLeading) {
                    Path { path in
                        path.addRect(CGRect(origin: .zero, size: space.size))
                        if let light { path.addPath(style.shape().path(in: light.insetBy(dx: -4, dy: -4))) }
                    }
                    .fill(Color.black.opacity(light == nil ? 0.62 : 0.55), style: FillStyle(eoFill: true))
                    if let light {
                        style.shape().path(in: light.insetBy(dx: -4, dy: -4)).stroke(style.accentColor, lineWidth: 2)
                    }
                    // Catches every click, also in the light part.
                    Color.white.opacity(0.001).contentShape(Rectangle()).onTapGesture {}
                    card(step).frame(width: width)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: place(light, space.size))
                        .padding(36)
                }
            }
            .transition(.opacity)
            .animation(isStill ? nil : .easeInOut(duration: 0.2), value: step)
        }
    }

    /// On the side with the most room.
    private func place(_ light: CGRect?, _ space: CGSize) -> Alignment {
        guard let light else { return .center }
        if light.minX > width + 60 { return .leading }
        return space.width - light.maxX > width + 60 ? .trailing : .bottom
    }

    private func card(_ step: Tour.Step) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                Image(systemName: step.icon).font(.system(size: 24, weight: .medium)).foregroundColor(style.accentColor).frame(height: 30)
                Spacer()
                if step != .ready { Button(L("Skip")) { tour.finish() }.buttonStyle(.plain).foregroundColor(.secondary).padding(.vertical, 6).padding(.leading, 12).contentShape(Rectangle()) }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(step.title).font(.system(size: 19, weight: .bold)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                Text(step.text).font(.system(size: 13)).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if step == .ready, !AppInfo.isRunningFromDownload { LoginSwitch() }
            buttons(step)
        }
        .padding(20)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color(nsColor: .windowBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.primary.opacity(0.14), lineWidth: 1))
        .shadow(color: .black.opacity(0.35), radius: 24, y: 8)
        .accessibilityElement(children: .contain).accessibilityAddTraits(.isModal)
    }

    private func buttons(_ step: Tour.Step) -> some View {
        HStack(spacing: 8) {
            HStack(spacing: 5) {
                ForEach(Tour.Step.allCases, id: \.self) { Circle().fill($0 == step ? style.accentColor : Color.primary.opacity(0.18)).frame(width: 6, height: 6) }
            }
            .accessibilityHidden(true)
            Spacer()
            if step != .welcome { Button(L("Back")) { tour.back() } }
            Button(step == .welcome ? L("Show me around") : step == .ready ? L("Begin") : L("Next")) { tour.next() }.buttonStyle(.borderedProminent)
        }
        .controlSize(.large)
    }

}

/// Without it nobody hears about new versions.
private struct LoginSwitch: View {
    @Local private var isOn = LoginItem.isOn

    var body: some View {
        Toggle(isOn: Binding(get: { isOn }, set: { on in
            LoginItem.set(on)
            isOn = LoginItem.isOn
        })) {
            VStack(alignment: .leading, spacing: 1) {
                Text(L("Open at login")).font(.system(size: 13, weight: .semibold))
                Text(L("Then you hear about new versions of your apps.")).font(.system(size: 12)).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
        .padding(12).background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.06)))
    }
}
