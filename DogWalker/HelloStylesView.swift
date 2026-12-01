//
//  HelloStylesView.swift
//  DogWalker
//
//  Generated with Claude Code (Anthropic's AI coding assistant).
//
//  "Hello Styles" screen: a one-page showcase of everything in
//  DesignSystem.swift (colors, text styles, button, card, icons, tab bar).
//  Also has a temporary link to the Data Test screen.
//

import SwiftUI
import SwiftData

struct HelloStylesView: View {
    @State private var selectedTab: DWTab = .home

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    header
                    colorsSection
                    textStylesSection
                    buttonSection
                    cardSection
                    iconsSection
                    dataTestLink
                }
                .padding(20)
            }
            .background(Color.dwOffWhite)
            .toolbar(.hidden, for: .navigationBar)
            // Tab bar stays pinned to the bottom of the screen.
            .safeAreaInset(edge: .bottom, spacing: 0) {
                DWTabBar(selection: $selectedTab)
            }
        }
    }

    // MARK: Temporary link to the data test screen

    private var dataTestLink: some View {
        NavigationLink {
            DataTestView()
        } label: {
            HStack {
                Image(systemName: "tablecells")
                    .foregroundStyle(Color.dwTeal)
                Text("Open data test (temporary)")
                    .font(DWFont.headline)
                    .foregroundStyle(Color.dwTextPrimary)
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundStyle(Color.dwTextSecondary)
            }
            .dwCard()
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("DESIGN SYSTEM")
                .font(DWFont.eyebrow)
                .foregroundStyle(Color.dwTextSecondary)
            Text("Hello Styles")
                .font(DWFont.largeTitle)
                .foregroundStyle(Color.dwTextPrimary)
        }
    }

    // MARK: Colors

    private var colorsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("Colors")
            HStack(spacing: 12) {
                colorSwatch(.dwTeal, name: "Teal", hex: "#2A9D8F")
                colorSwatch(.dwOrange, name: "Orange", hex: "#F4A261")
                colorSwatch(.dwOffWhite, name: "Off White", hex: "#F7F8FA")
            }
        }
    }

    private func colorSwatch(_ color: Color, name: String, hex: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            RoundedRectangle(cornerRadius: 12)
                .fill(color)
                .frame(height: 64)
                .overlay(
                    // Thin border so the off-white swatch is visible on the background.
                    RoundedRectangle(cornerRadius: 12).stroke(Color.black.opacity(0.08))
                )
            Text(name)
                .font(DWFont.headline)
                .foregroundStyle(Color.dwTextPrimary)
            Text(hex)
                .font(DWFont.caption)
                .foregroundStyle(Color.dwTextSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Text styles

    private var textStylesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("Text Styles (SF Pro)")
            VStack(alignment: .leading, spacing: 10) {
                Text("Large Title").font(DWFont.largeTitle)
                Text("Title").font(DWFont.title)
                Text("Headline").font(DWFont.headline)
                Text("Body: A calmer walk starts here.").font(DWFont.body)
                Text("Caption: 1.4 mi · about 30 min")
                    .font(DWFont.caption)
                    .foregroundStyle(Color.dwTextSecondary)
                Text("EYEBROW: WEST PHILADELPHIA")
                    .font(DWFont.eyebrow)
                    .foregroundStyle(Color.dwTextSecondary)
            }
            .foregroundStyle(Color.dwTextPrimary)
            .dwCard()
        }
    }

    // MARK: Button

    private var buttonSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("Primary Button")
            Button("Start walk") {}
                .buttonStyle(.dwPrimary)
        }
    }

    // MARK: Card

    private var cardSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("Card")
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Today's suggested walk")
                        .font(DWFont.headline)
                    Spacer()
                    Image(systemName: "arrow.right")
                        .foregroundStyle(Color.dwTeal)
                }
                Text("Clark Park Loop")
                    .font(DWFont.title)
                HStack {
                    Text("1.4 mi · about 30 min")
                        .font(DWFont.caption)
                        .foregroundStyle(Color.dwTextSecondary)
                    Spacer()
                    DWChip(text: "Avoids 2 hotspots")
                }
            }
            .foregroundStyle(Color.dwTextPrimary)
            .dwCard()
        }
    }

    // MARK: Icons

    private var iconsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("Icons")
            HStack(spacing: 12) {
                iconTile("applewatch", label: "Watch")
                iconTile("pawprint.fill", label: "Dog")
                iconTile("map", label: "Route")
                iconTile("exclamationmark.triangle", label: "Trigger", color: .dwOrange)
            }
        }
    }

    private func iconTile(_ systemName: String, label: String, color: Color = .dwTeal) -> some View {
        VStack(spacing: 6) {
            Image(systemName: systemName)
                .font(.system(size: 22))
                .foregroundStyle(color)
                .frame(width: 52, height: 52)
                .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
            Text(label)
                .font(DWFont.caption)
                .foregroundStyle(Color.dwTextSecondary)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Helpers

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(DWFont.title)
            .foregroundStyle(Color.dwTextPrimary)
    }
}

#Preview {
    HelloStylesView()
        .modelContainer(SampleData.previewContainer)
}
