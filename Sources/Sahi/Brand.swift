import AppKit
import SwiftUI

/// Lime palette. Lime is a fill colour: anything drawn on it is dark ink, never white.
enum Brand {
    static let lime = Color(red: 0xB5 / 255, green: 0xE6 / 255, blue: 0x1D / 255)
    static let ink = Color(red: 0x1C / 255, green: 0x1C / 255, blue: 0x1E / 255)

    /// Lime for text and icons on the normal menu background: bright in dark mode,
    /// a darker green-lime in light mode so it stays readable.
    static let accentText = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(red: 0xB5 / 255, green: 0xE6 / 255, blue: 0x1D / 255, alpha: 1)
            : NSColor(red: 0x4F / 255, green: 0x6B / 255, blue: 0x00 / 255, alpha: 1)
    })
}

/// A switch that turns lime with a dark knob when on.
struct SahiSwitch: ToggleStyle {
    enum Size { case large, small }
    var size: Size = .small

    private var width: CGFloat { size == .large ? 46 : 34 }
    private var height: CGFloat { size == .large ? 26 : 20 }

    func makeBody(configuration: Configuration) -> some View {
        let on = configuration.isOn
        return Button {
            configuration.isOn.toggle()
        } label: {
            Capsule()
                .fill(on ? Brand.lime : Color.secondary.opacity(0.35))
                .frame(width: width, height: height)
                .overlay(alignment: on ? .trailing : .leading) {
                    Circle()
                        .fill(on ? Brand.ink : Color.white)
                        .padding(2)
                        .shadow(color: .black.opacity(0.2), radius: 1, y: 0.5)
                }
                .animation(Motion.spring, value: on)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(on ? "1" : "0")
    }
}

/// One place for motion. Everything is short, and off when the user asked for reduced motion.
enum Motion {
    static var reduce: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    /// Knobs and sliding highlights.
    static var spring: Animation? { reduce ? nil : .spring(response: 0.28, dampingFraction: 0.82) }
    /// Colour and text changes.
    static var smooth: Animation? { reduce ? nil : .easeInOut(duration: 0.22) }
}

/// Tabs with a lime highlight that slides between them.
struct SahiSegments: View {
    struct Item: Identifiable {
        let id: String
        let title: String
        let action: () -> Void
    }

    let items: [Item]
    let selected: String
    @Namespace private var highlight

    var body: some View {
        HStack(spacing: 2) {
            ForEach(items) { item in
                let isOn = item.id == selected
                Button {
                    withAnimation(Motion.spring) { item.action() }
                } label: {
                    Text(item.title)
                        .font(.system(size: 12.5, weight: isOn ? .semibold : .regular))
                        .foregroundStyle(isOn ? Brand.ink : Color.primary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                        .background {
                            if isOn {
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(Brand.lime)
                                    .matchedGeometryEffect(id: "highlight", in: highlight)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .padding(3)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
    }
}
