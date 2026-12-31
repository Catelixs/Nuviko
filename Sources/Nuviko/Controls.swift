import SwiftUI

/// The soft area of a card about one app: the box of the theme with a little of the colour of that app.
struct CardFill: View {
    var app: CatalogApp?
    /// For Nuviko itself, which is not in the list of apps.
    var id = ""
    let isHovered: Bool
    @Environment(\.style) private var style

    var body: some View {
        let colour = FamilyColour.app(app?.id ?? id) ?? app?.colours.first.map { Color(hex: $0) } ?? .clear
        style.shape().fill(Color(nsColor: style.box))
            .overlay(style.shape().fill(colour.opacity(!style.tintsCards ? 0 : style.dark ? 0.17 : 0.13)))
            .brightness(isHovered ? (style.dark ? 0.04 : -0.02) : 0)
    }
}

/// A rounded box in the style of the theme.
struct Panel<Content: View>: View {
    var spacing = 12.0
    @ViewBuilder let content: Content
    @Environment(\.style) private var style

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) { content }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(style.shape().fill(Color(nsColor: style.box)))
            .overlay(style.shape().strokeBorder(Color(nsColor: style.border), lineWidth: 1))
    }
}

struct Heading<Trailing: View>: View {
    let title: String
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack { Text(title).familyHeading(15); Spacer(); trailing }.frame(minHeight: 24).spot(title)
    }
}

extension Heading where Trailing == EmptyView {
    init(_ title: String) { self.init(title: title) { EmptyView() } }
}

/// A heading with a panel below it.
struct SettingsGroup<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Heading(title)
            Panel { content }
        }
    }
}

/// The name of a setting. When it was changed, a small arrow puts it back to the standard.
struct SettingTitle: View {
    let title: String
    let reset: (() -> Void)?
    @Environment(\.style) private var style

    var body: some View {
        HStack(spacing: 2) {
            Text(title)
            // Always there: a slider that is being dragged must not get other views around it.
            Button { reset?() } label: {
                Image(systemName: "arrow.counterclockwise").font(.system(size: 10, weight: .semibold)).foregroundColor(style.accentColor).frame(width: 18, height: 16).contentShape(Rectangle())
            }
            .buttonStyle(.plain).opacity(reset == nil ? 0 : 1).disabled(reset == nil).accessibilityHidden(reset == nil)
            .help(L("Back to the standard")).accessibilityLabel(L("%@: back to the standard", title))
        }
    }
}

/// Text on the left, a control on the right.
struct Row<Control: View>: View {
    let title: String
    let reset: (() -> Void)?
    @ViewBuilder let control: Control

    init(_ title: String, reset: (() -> Void)? = nil, @ViewBuilder control: () -> Control) {
        (self.title, self.reset) = (title, reset)
        self.control = control()
    }

    var body: some View {
        HStack(spacing: 6) { SettingTitle(title: title, reset: reset); Spacer(minLength: 8); control.labelsHidden() }.frame(minHeight: 22).spot(title)
    }
}

struct SwitchRow: View {
    let title: String
    let reset: (() -> Void)?
    @Binding var isOn: Bool

    init(_ title: String, _ isOn: Binding<Bool>, reset: (() -> Void)? = nil) {
        (self.title, self.reset) = (title, reset)
        _isOn = isOn
    }

    var body: some View {
        Row(title, reset: reset) { Toggle(title, isOn: $isOn).toggleStyle(.switch).controlSize(.small) }
    }
}

struct MenuRow<Value: Hashable>: View {
    let title: String
    @Binding var selection: Value
    let options: [(Value, String)]

    init(_ title: String, _ selection: Binding<Value>, _ options: [(Value, String)]) {
        (self.title, self.options) = (title, options)
        _selection = selection
    }

    var body: some View {
        Row(title) { Picker(title, selection: $selection) { ForEach(options, id: \.0) { Text($0.1).tag($0.0) } }.fixedSize() }
    }
}

/// A slider with a number that can also be typed.
struct Amount: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var percent = false
    var reset: (() -> Void)?
    /// A short line under the slider, for when the name alone does not say what it does.
    var hint: String?

    var body: some View {
        let factor = percent ? 100.0 : 1.0
        // Whole numbers are too rough for a small range.
        let small = range.upperBound - range.lowerBound <= 12
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 2) {
                SettingTitle(title: title, reset: reset)
                Spacer()
                TextField("", value: Binding(
                    get: { (value * factor * 10).rounded() / 10 },
                    set: { value = min(max($0 / factor, range.lowerBound), range.upperBound) }
                ), format: .number)
                .textFieldStyle(.plain).multilineTextAlignment(.trailing).frame(width: 60)
                .foregroundColor(.quiet).monospacedDigit().accessibilityLabel(title)
                if percent { Text("%").foregroundColor(.quiet) }
            }
            Slider(value: Binding(get: { min(max(value, range.lowerBound), range.upperBound) },
                                  set: { value = percent ? ($0 * 100).rounded() / 100 : min(small ? ($0 * 10).rounded() / 10 : $0.rounded(), range.upperBound) }), in: range)
                .labelsHidden().controlSize(.small).accessibilityLabel(title).accessibilityHint(hint ?? "")
            if let hint { Note(hint).font(.system(size: 11)) }
        }
        .spot(title)
    }
}

/// A round colour to choose.
struct Swatch: View {
    let colours: [Color]
    let isSelected: Bool
    let title: String
    var symbol: String?
    let choose: () -> Void

    var body: some View {
        Button(action: choose) {
            Circle().fill(LinearGradient(colors: colours, startPoint: .bottomLeading, endPoint: .topTrailing))
                .overlay(Circle().stroke(Color.primary.opacity(0.18), lineWidth: 1))
                .overlay { if let symbol { Image(systemName: symbol).font(.system(size: 9, weight: .bold)).foregroundColor(.white) } }
                .padding(isSelected ? 4 : 2)
                .overlay { if isSelected { Circle().stroke(Color.primary, lineWidth: 2) } }
                .frame(width: 25, height: 25)
                .contentShape(Circle())
        }
        .buttonStyle(.plain).help(title).accessibilityLabel(title).accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// A small explanation.
struct Note: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(.system(size: 12)).foregroundColor(.quiet).fixedSize(horizontal: false, vertical: true) }
}

/// A choice in a row above a list.
struct Chip: View {
    let title: String
    let icon: String
    let isOn: Bool
    let choose: () -> Void
    @Environment(\.style) private var style

    var body: some View {
        Button(action: choose) {
            HStack(spacing: 5) { Image(systemName: icon).font(.system(size: 11)); Text(title).font(.system(size: 12, weight: isOn ? .semibold : .regular)) }
                .padding(.horizontal, 11).frame(height: 30).fixedSize()
                .foregroundColor(isOn ? style.onAccent : .primary)
                .background(Capsule().fill(isOn ? style.accentColor : Color(nsColor: style.box)))
                .overlay(Capsule().strokeBorder(Color(nsColor: style.border), lineWidth: isOn ? 0 : 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain).accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// A colour with ready-made choices and one of your own.
struct ColourRow: View {
    let title: String
    @Binding var hex: String
    var choices: [String] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Row(title) {
                ColorPicker(title, selection: Binding(get: { Color(hex: hex) }, set: { hex = NSColor($0).hex }), supportsOpacity: false).labelsHidden().help(L("Own colour"))
            }
            if !choices.isEmpty {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 9), spacing: 4) {
                    ForEach(choices, id: \.self) { choice in Swatch(colours: [Color(hex: choice), Color(hex: choice)], isSelected: hex == choice, title: choice) { hex = choice } }
                }
            }
        }
    }
}

/// A picture with a name below it, as in Velieko.
struct Card<Picture: View>: View {
    let title: String
    let isSelected: Bool
    var onRemove: (() -> Void)?
    let choose: () -> Void
    @ViewBuilder let picture: Picture
    @Environment(\.style) private var style
    @Local private var isHovered = false

    var body: some View {
        VStack(spacing: 6) {
            Button(action: choose) {
                Color.clear.aspectRatio(1.6, contentMode: .fit).overlay(picture)
                    .clipShape(style.shape(0.75))
                    .overlay(style.shape(0.75).strokeBorder(isSelected ? style.accentColor : Color.primary.opacity(isHovered ? 0.35 : 0.12), lineWidth: isSelected ? 3 : 1))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityLabel(title).accessibilityAddTraits(isSelected ? .isSelected : [])
            .overlay(alignment: .topTrailing) {
                if let onRemove, isHovered {
                    Button(action: onRemove) {
                        Image(systemName: "trash.fill").font(.system(size: 11, weight: .semibold)).foregroundColor(.white)
                            .frame(width: 24, height: 24).background(Circle().fill(Color.black.opacity(0.62)))
                    }
                    .buttonStyle(.plain).padding(6).help(L("Remove")).accessibilityLabel(L("Remove"))
                }
            }
            if style.showsNames { Text(title).font(.system(size: 12, weight: isSelected ? .semibold : .regular)).lineLimit(1) }
        }
        .onHover { isHovered = $0 }
        .help(title)
    }
}
