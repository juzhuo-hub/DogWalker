//
//  DesignSystem.swift
//  DogWalker
//
//  Generated with Claude Code (Anthropic's AI coding assistant).
//
//  Small design system for the DogWalker iPhone app: colors, text styles,
//  and reusable button / card / chip styles that match our Figma prototype.
//

import SwiftUI

// MARK: - Colors

extension Color {
    /// Builds a color from a hex number like 0x2A9D8F.
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }

    // Brand colors
    static let dwTeal = Color(hex: 0x2A9D8F)      // primary: buttons, routes, selected tab
    static let dwOrange = Color(hex: 0xF4A261)    // reactions / hotspots
    static let dwOffWhite = Color(hex: 0xF7F8FA)  // screen background

    // Supporting colors seen in the screenshots
    static let dwCard = Color.white                     // card background
    static let dwTextPrimary = Color(hex: 0x1F2A33)     // dark headings
    static let dwTextSecondary = Color(hex: 0x6B7280)   // gray subtitles
    static let dwTealLight = Color(hex: 0x2A9D8F).opacity(0.12)   // tab pill, icon tiles
    static let dwOrangeLight = Color(hex: 0xF4A261).opacity(0.18) // "Avoids 2 hotspots" chip

    // Reaction colors: used everywhere a reaction or close call appears
    // (map dots, lists, legends, and the same values on the watch).
    // Close calls are amber, not teal, so they stand out against the teal route.
    static let dwReacted = Color(hex: 0xF77F00)    // bright orange
    static let dwCloseCall = Color(hex: 0xFFC300)  // bright amber
}

extension ReactionKind {
    /// The dot / button color for this kind of reaction.
    var color: Color { self == .reacted ? .dwReacted : .dwCloseCall }
}

// MARK: - Text styles (SF Pro = Apple's system font)

enum DWFont {
    static let largeTitle = Font.system(.largeTitle, weight: .bold)  // "A calmer walk starts here."
    static let title = Font.system(.title2, weight: .bold)           // "Luna's patterns" section titles
    static let headline = Font.system(.headline, weight: .semibold)  // card titles
    static let body = Font.system(.body)                             // regular text
    static let caption = Font.system(.footnote)                      // "1.4 mi · about 30 min"
    static let eyebrow = Font.system(.caption, weight: .semibold)    // "WEST PHILADELPHIA"
    static let stat = Font.system(.title, weight: .semibold)         // big numbers like "4"
}

// MARK: - Primary button ("Start walk", "Save walk")

struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(DWFont.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(Color.dwTeal, in: Capsule())
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    /// Use with `.buttonStyle(.dwPrimary)`.
    static var dwPrimary: PrimaryButtonStyle { PrimaryButtonStyle() }
}

// MARK: - Card (white rounded box with a soft shadow)

struct CardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            // Shadow goes on the white box only, so the text inside stays crisp.
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color.dwCard)
                    .shadow(color: .black.opacity(0.05), radius: 8, y: 2)
            )
    }
}

extension View {
    /// Wraps any view in our standard card look.
    func dwCard() -> some View {
        modifier(CardModifier())
    }
}

// MARK: - Chip (small pill label, e.g. "Avoids 2 hotspots")

struct DWChip: View {
    let text: String
    var color: Color = .dwOrange

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(text)
                .font(DWFont.caption.weight(.medium))
                .foregroundStyle(Color.dwTextPrimary.opacity(0.8))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(color.opacity(0.18), in: Capsule())
    }
}

// MARK: - Bottom tab bar (Home, Walks, Insights, Profile)

enum DWTab: String, CaseIterable {
    case home = "Home"
    case walks = "Walks"
    case insights = "Insights"
    case profile = "Profile"

    var icon: String {
        switch self {
        case .home: return "house"
        case .walks: return "point.topleft.down.to.point.bottomright.curvepath"
        case .insights: return "chart.bar"
        case .profile: return "person"
        }
    }
}

struct DWTabBar: View {
    @Binding var selection: DWTab

    var body: some View {
        HStack {
            ForEach(DWTab.allCases, id: \.self) { tab in
                Button {
                    selection = tab
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 20))
                            .frame(width: 52, height: 32)
                            // Selected tab gets a light teal pill behind the icon.
                            .background(selection == tab ? Color.dwTealLight : .clear, in: Capsule())
                        Text(tab.rawValue)
                            .font(.system(.caption2, weight: .medium))
                    }
                    .foregroundStyle(selection == tab ? Color.dwTeal : Color.dwTextSecondary)
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 10)
        .padding(.bottom, 4)
        // White continues under the iPhone's home indicator.
        .background(Color.dwCard.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) {
            Divider()
        }
    }
}

// MARK: - Status bar background

extension View {
    /// For scroll views on screens without a navigation bar: keeps scrolled text from
    /// running under the clock and battery (the scroll view is clipped at the top of the
    /// safe area; the background color behind it still fills the whole screen).
    func dwStatusBarBackground() -> some View {
        clipped()
    }
}

// MARK: - Screenshot helper (Debug builds only)

extension View {
    /// Debug builds: launching with `-debugScrollBottom YES` opens scroll views scrolled to
    /// the bottom, so screenshots can check nothing is hidden behind the tab bar.
    /// Release builds: does nothing.
    func dwScrollAnchor() -> some View {
        #if DEBUG
        defaultScrollAnchor(UserDefaults.standard.bool(forKey: "debugScrollBottom") ? .bottom : nil)
        #else
        self
        #endif
    }
}
