import SwiftUI

/// The other apps of the family on this Mac, to take their look over. Only reads their settings.
struct Relative {
    let name: String, theme: UITheme, look: UILook, appearance: UIAppearance

    private struct Settings: Decodable { let uiTheme: UITheme; let uiAppearance: UIAppearance?; let uiLook: UILook? }

    static func all() -> [Relative] {
        guard !AppInfo.isTest else { return [] }
        return Catalog.builtIn.map(\.name).compactMap { name in
            let file = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/\(name)/settings.json")
            guard let data = try? Data(contentsOf: file), let settings = try? JSONDecoder().decode(Settings.self, from: data) else { return nil }
            return Relative(name: name, theme: settings.uiTheme, look: settings.uiLook ?? UILook(), appearance: settings.uiAppearance ?? .system)
        }
    }
}

// MARK: - Look

struct LookPage: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject private var links = Links.shared
    @Environment(\.style) private var style
    private let family = Relative.all()
    @Local private var sent = false
    @Local private var naming = false
    @Local private var name = ""
    @Local private var styleProblem: String?
    /// The look before "Back to the standard look", to undo it while you are on this page.
    @Local private var beforeStandard: (theme: UITheme, appearance: UIAppearance, look: UILook)?

    private func bind<T>(_ path: WritableKeyPath<UILook, T>) -> Binding<T> {
        Binding(get: { settings.values.uiLook[keyPath: path] }, set: { new in settings.change { $0.uiLook[keyPath: path] = new } })
    }

    var body: some View {
        FindablePage {
            HStack(alignment: .top, spacing: 24) {
                VStack(spacing: 14) { themes }.frame(maxWidth: .infinity)
                VStack(spacing: 14) { own }.frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 24).padding(.vertical, 6).frame(maxWidth: 1100).frame(maxWidth: .infinity)
        }
        // Otherwise the first number field starts selected, as if you were typing in it.
        .onAppear { DispatchQueue.main.async { NSApp.keyWindow?.makeFirstResponder(nil) } }
    }

    @ViewBuilder private var themes: some View {
        Heading(title: L("Start with a theme")) {
            Picker(L("Light or dark"), selection: Binding(get: { settings.values.uiAppearance }, set: { new in settings.change { $0.uiAppearance = new } })) {
                ForEach(UIAppearance.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden().fixedSize()
            .explained(L("Light, dark, or the same as your Mac"))
        }
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
            ForEach(UITheme.allCases, id: \.self) { theme in
                Button { settings.change { $0.uiTheme = theme; $0.uiLook.followTheme() } } label: {
                    VStack(spacing: 5) {
                        ThemeCard(theme: theme, dark: style.dark).frame(height: 84)
                            .clipShape(style.shape(0.75))
                            .overlay(style.shape(0.75).strokeBorder(theme == settings.values.uiTheme ? style.accentColor : Color.primary.opacity(0.15), lineWidth: theme == settings.values.uiTheme ? 3 : 1))
                        Text(theme.title).font(.system(size: 12, weight: theme == settings.values.uiTheme ? .semibold : .regular)).lineLimit(1)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel(theme.title).accessibilityAddTraits(theme == settings.values.uiTheme ? .isSelected : [])
            }
        }
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(L("Surprise me")).font(.system(size: 14, weight: .semibold)).spot(L("Surprise me"))
                Text(L("A new look with one click")).font(.system(size: 12))
            }
            Spacer()
            if settings.beforeSurprise != nil { pill(L("Back")) { settings.undoSurprise() }.explained(L("Back to the look you had before the surprise")) }
            pill(L("Try")) { settings.surprise() }.explained(L("Picks a theme and colours for you. You can go back."))
        }
        .foregroundColor(.white).padding(.horizontal, 16).frame(height: 60)
        .background(style.shape().fill(LinearGradient(colors: ["#7A4DFF", "#D0336B", "#C2521D"].map { Color(hex: $0) }, startPoint: .leading, endPoint: .trailing)))
        Panel {
            let bar = settings.values.uiLook.progress
            Text(L("Progress bar")).font(.system(size: 14, weight: .semibold)).frame(maxWidth: .infinity, alignment: .leading).spot(L("Progress bar"))
            Note(L("How far an install or update is. The example shows how it looks."))
            ProgressPreview(look: bar).padding(.vertical, 2)
            Row(L("Shape"), help: L("The shape of the progress bar")) { segments(L("Shape"), bind(\.progress.shape), ProgressLook.Shape.allCases.map { ($0, $0.title) }) }
            if bar.shape == .shapes { Row(L("Kind"), help: L("Which little shapes the bar is made of")) { segments(L("Kind"), bind(\.progress.pieces), ProgressLook.Pieces.allCases.map { ($0, $0.title) }) } }
            if bar.shape.canWave { SwitchRow(L("Wavy"), bind(\.progress.wavy), help: L("Lets the bar move like a small wave")) }
            Row(L("Colour"), help: L("The colour of the part that is done")) { segments(L("Colour"), bind(\.progress.fill), ProgressLook.Fill.allCases.map { ($0, $0.title) }) }
            if bar.fill == .own { HStack(spacing: 4) { colours(bind(\.progress.colour)) } }
            if bar.fill == .gradient {
                HStack(spacing: 4) { Text(L("From")).font(.system(size: 12)).foregroundColor(.quiet).frame(width: 36, alignment: .leading); colours(bind(\.progress.colour)) }
                HStack(spacing: 4) { Text(L("To")).font(.system(size: 12)).foregroundColor(.quiet).frame(width: 36, alignment: .leading); colours(bind(\.progress.colour2)) }
            }
            if !bar.shape.canWave || !bar.wavy { MenuRow(L("Movement"), bind(\.progress.motion), (bar.shape.canWave ? [ProgressLook.Motion.none, .pulse] : ProgressLook.Motion.allCases).map { ($0, $0.title) }, help: L("How the bar moves while it is busy")) }
            SwitchRow(L("Show percentage"), bind(\.progress.showsPercent), help: L("Puts the number next to the bar, such as 45%"))
        }
        everywhere
        if !family.isEmpty {
            Panel {
                ForEach(family, id: \.name) { other in
                    Row(L("Same look as %@", other.name)) {
                        Button(L("Take over")) { settings.change { $0.uiTheme = other.theme; $0.uiLook = other.look; $0.uiAppearance = other.appearance } }.explained(L("Gives Nuviko the theme and colours you chose in %@", other.name))
                    }
                }
            }
        }
    }

    /// Nuviko Link: the same theme in every app that can take it.
    @ViewBuilder private var everywhere: some View {
        let apps = links.stylable
        if !apps.isEmpty {
            Panel(spacing: 8) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("This style in all your apps")).font(.system(size: 14, weight: .semibold))
                        Text(apps.map(\.name).joined(separator: ", ")).font(.system(size: 12)).foregroundColor(.quiet)
                    }
                    Spacer()
                    Button(sent ? L("Done") : L("Use everywhere")) {
                        links.applyStyle(settings.values.uiTheme)
                        sent = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { sent = false }
                    }
                    .buttonStyle(.familyMain)
                    .explained(L("Gives your other apps this theme too"))
                }
                Note(L("The theme %@ goes to every app; closed apps get it as soon as they open. Your own colours in each app stay.", settings.values.uiTheme.title))
            }
        }
    }

    private func pill(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 13, weight: .semibold)).padding(.horizontal, 14).frame(height: 30)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.24))).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private var own: some View {
        let look = settings.values.uiLook
        Heading(title: L("Make it your own")) { Button(L("Reset")) { settings.change { $0.uiLook = UILook() } }.controlSize(.small).explained(L("Take away your own changes and keep the theme")) }
        Panel {
            Text(L("Colour of buttons")).explained(L("The one colour that stands out: the main button, links and what is chosen")).frame(maxWidth: .infinity, alignment: .leading).spot(L("Colour of buttons"))
            HStack(spacing: 4) {
                let themed = Color(nsColor: Style(settings.values.uiTheme, dark: style.dark).accent)
                Swatch(colours: [themed, themed], isSelected: look.accent == UILook.theme, title: L("Colour of the theme")) { bind(\.accent).wrappedValue = UILook.theme }
                Spacer(minLength: 0)
                Swatch(colours: [.orange, .pink, .purple, .teal], isSelected: look.accent == UILook.wallpaper, title: L("Colour of the wallpaper"), symbol: "photo.fill") { bind(\.accent).wrappedValue = UILook.wallpaper }
                Spacer(minLength: 0)
                colours(bind(\.accent))
            }
            Row(L("Background"), help: L("What is behind everything: the theme, one colour, or your own wallpaper")) {
                Picker(L("Background"), selection: bind(\.background)) { ForEach(UILook.Background.allCases, id: \.self) { Text($0.title).tag($0) } }.pickerStyle(.segmented).fixedSize()
            }
            if look.background == .colour { HStack(spacing: 4) { colours(bind(\.colour)) } }
        }
        Panel {
            Amount(title: L("Round corners"), help: L("How round the corners of the boxes and pictures are"), value: bind(\.corners), range: UILook.cornerRange,
                   hint: L("0 is square. The standard is 14."))
            Amount(title: L("Solid panels"), help: L("How much of the background you see through the boxes"), value: bind(\.panels), range: 0...1, percent: true,
                   hint: L("Lower lets the background shine through. 50 % is as the theme meant it."))
        }
        Panel {
            MenuRow(L("Font"), bind(\.letters), UILook.Letters.allCases.map { ($0, $0.title) }, help: L("The letters in the whole window"))
            MenuRow(L("Moving effect"), bind(\.effect), UILook.Effect.allCases.map { ($0, $0.title) }, help: L("Something that moves softly behind the window. It stands still when Reduce motion is on."))
            Note(L("Snow, stars, rain or mist that moves over the background."))
        }
        styles
        standard
    }

    /// One way back for everything on this page: theme, light or dark, and all your own changes. It can be undone.
    @ViewBuilder private var standard: some View {
        let v = settings.values
        let isStandard = v.uiTheme == .standard && v.uiAppearance == .system && v.uiLook == UILook()
        HStack(spacing: 8) {
            // Undo only while nothing changed since; after a new change it would throw that away.
            if let old = beforeStandard, isStandard {
                Text(L("Back to the standard look.")).font(.system(size: 12)).foregroundColor(.quiet)
                Button(L("Undo")) {
                    settings.change { $0.uiTheme = old.theme; $0.uiAppearance = old.appearance; $0.uiLook = old.look }
                    beforeStandard = nil
                }
                .controlSize(.small)
            } else {
                Button(L("Back to the standard look")) {
                    beforeStandard = (v.uiTheme, v.uiAppearance, v.uiLook)
                    settings.change { $0.uiTheme = .standard; $0.uiAppearance = .system; $0.uiLook = UILook() }
                }
                .controlSize(.small).disabled(isStandard)
                .help(L("Theme, light or dark, and everything under Make it your own. You can undo it."))
                .spot(L("Back to the standard look"))
            }
            Spacer()
        }
    }

    // MARK: Your styles

    @ViewBuilder private var styles: some View {
        let saved = settings.values.savedStyles
        Heading(title: L("Your styles")) {
            HStack(spacing: 6) {
                Button(L("Open…")) { open() }.controlSize(.small).help(L("Open a style file that someone shared"))
                Button(L("Save this style…")) { name = ""; naming = true }.controlSize(.small)
                    .disabled(saved.count >= SavedStyle.most).explained(L("Keep the look you have now under a name"))
            }
        }
        Panel(spacing: 8) {
            if saved.isEmpty {
                Note(L("Save the look you made, to go back to it later or to share it with someone as a file."))
            }
            ForEach(saved) { item in
                let isCurrent = item.uiTheme == settings.values.uiTheme && item.uiLook == settings.values.uiLook && item.uiAppearance == settings.values.uiAppearance
                HStack(spacing: 10) {
                    ThemeCard(theme: item.uiTheme, dark: style.dark).frame(width: 46, height: 30).clipShape(RoundedRectangle(cornerRadius: 6))
                    Text(item.name).font(.system(size: 13, weight: isCurrent ? .semibold : .regular)).lineLimit(1)
                    Spacer(minLength: 4)
                    if isCurrent {
                        Text(L("In use")).font(.system(size: 11)).foregroundColor(.quiet)
                    } else {
                        Button(L("Use")) { settings.change { $0.uiTheme = item.uiTheme; $0.uiAppearance = item.uiAppearance; $0.uiLook = item.uiLook } }.controlSize(.small).explained(L("Put this style on now"))
                    }
                    Menu {
                        Button(L("Share as a file…")) { share(item) }
                        Button(L("Remove"), role: .destructive) { settings.change { $0.savedStyles.removeAll { $0.id == item.id } } }
                    } label: { Image(systemName: "ellipsis.circle") }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help(L("More")).accessibilityLabel(L("More"))
                }
            }
            if let styleProblem { Text(styleProblem).font(.system(size: 12)).foregroundColor(.red) }
        }
        .alert(L("Name of this style"), isPresented: $naming) {
            TextField(L("My style"), text: $name)
            Button(L("Save")) {
                let new = SavedStyle(name: SavedStyle.clean(name), from: settings.values)
                settings.change { $0.savedStyles.append(new) }
            }
            Button(L("Cancel"), role: .cancel) {}
        }
    }

    private func share(_ item: SavedStyle) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = item.name.replacingOccurrences(of: "/", with: "-") + "." + SavedStyle.fileExtension
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try item.file().write(to: url, options: .atomic)
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } catch {
            styleProblem = L("The style could not be saved.")
        }
    }

    private func open() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.message = L("Choose a style file (.%@).", SavedStyle.fileExtension)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe), let item = SavedStyle.read(data) else {
            styleProblem = L("This is not a style of Nuviko.")
            return
        }
        guard settings.values.savedStyles.count < SavedStyle.most else { styleProblem = L("You have the most styles there can be. Remove one first."); return }
        styleProblem = nil
        settings.change { $0.savedStyles.append(item); $0.uiTheme = item.uiTheme; $0.uiAppearance = item.uiAppearance; $0.uiLook = item.uiLook }
    }

    private func segments<Value: Hashable>(_ title: String, _ value: Binding<Value>, _ options: [(Value, String)]) -> some View {
        Picker(title, selection: value) { ForEach(options, id: \.0) { Text($0.1).tag($0.0) } }.pickerStyle(.segmented).labelsHidden().fixedSize()
    }

    @ViewBuilder private func colours(_ value: Binding<String>) -> some View {
        ForEach(UILook.colours, id: \.self) { hex in
            Swatch(colours: [Color(hex: hex), Color(hex: hex)], isSelected: value.wrappedValue == hex, title: UILook.name(of: hex)) { value.wrappedValue = hex }
            Spacer(minLength: 0)
        }
        ColorPicker(L("Own colour"), selection: Binding(
            get: { value.wrappedValue.hasPrefix("#") ? Color(hex: value.wrappedValue) : style.accentColor },
            set: { value.wrappedValue = NSColor($0).hex }
        ), supportsOpacity: false).labelsHidden().help(L("Own colour"))
    }
}

/// A theme as a small window.
private struct ThemeCard: View {
    let theme: UITheme
    let dark: Bool

    var body: some View {
        let style = Style(theme, dark: dark), ink = dark ? Color.white : Color.black
        style.gradient(style.isTranslucent ? style.swatch : nil).overlay(
            Canvas { context, size in
                if style.effect == .stars || style.effect == .snow {
                    for index in 0..<16 {
                        let x = Double((index * 61) % 100) / 100, y = Double((index * 37 + 11) % 100) / 100, d = (style.effect == .snow ? 2 : 1) + Double(index % 3) * 0.5
                        context.fill(Path(ellipseIn: CGRect(x: x * size.width, y: y * size.height, width: d, height: d)), with: .color(.white.opacity(0.85)))
                    }
                }
                func block(_ x: Double, _ y: Double, _ width: Double, _ height: Double, _ colour: Color) {
                    context.fill(Path(roundedRect: CGRect(x: x, y: y, width: width, height: height), cornerRadius: 3), with: .color(colour))
                }
                let inside = size.width - 18, wide = floor(inside * 0.66), top = size.height - 39
                block(9, 10, wide, top, ink.opacity(0.20))
                block(9 + wide + 5, 10, inside - wide - 5, top, ink.opacity(0.11))
                let small = (inside - 15) / 4
                for index in 0..<4 { block(9 + Double(index) * (small + 5), size.height - 24, small, 15, index == 0 ? style.accentColor : ink.opacity(0.15)) }
            }
        )
    }
}

