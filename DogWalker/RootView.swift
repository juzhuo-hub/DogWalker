//
//  RootView.swift
//  DogWalker
//
//  Generated with Claude Code (Anthropic's AI coding assistant).
//
//  The app's main frame: the four tabs (Home, Walks, Insights, Profile)
//  with our custom tab bar pinned to the bottom, and the Walk screen shown on
//  top while a walk is going on, then the Walk complete screen after "End walk".
//  Also holds the simple placeholder screens for things we haven't built yet.
//

import SwiftUI
import SwiftData

struct RootView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Environment(WalkController.self) private var walkController
    @State private var selectedTab: DWTab = .home

    var body: some View {
        Group {
            switch selectedTab {
            case .home:
                NavigationStack { HomeView() }
            case .walks:
                WalksListView()
            case .insights:
                NavigationStack {
                    InsightsView(onFindRoute: { selectedTab = .home })
                }
            case .profile:
                NavigationStack { ProfileView() }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            DWTabBar(selection: $selectedTab)
        }
        // The Walk screen covers everything while a walk is going on.
        // "End walk" swaps it for the Walk complete screen; "Save walk" returns to Home.
        .fullScreenCover(isPresented: Binding(get: { walkController.isActive || walkController.finishedWalk != nil },
                                              set: { _ in })) {
            if let finished = walkController.finishedWalk, !walkController.isActive {
                NavigationStack {
                    WalkSummaryView(walk: finished, isNewWalk: true) {
                        walkController.closeSummary()
                        selectedTab = .home
                    }
                }
            } else {
                WalkView()
            }
        }
        #if DEBUG
        .onAppear {
            // Terminal shortcuts for screenshots (see DebugCommands.swift).
            DebugCommands.register("tab.walks") { selectedTab = .walks }
            DebugCommands.register("tab.insights") { selectedTab = .insights }
            DebugCommands.register("tab.home") { selectedTab = .home }
        }
        #endif
        // If the app was left open overnight, keep the sample data ending yesterday.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                SampleData.moveDatesToEndYesterday(in: context)
            }
        }
    }
}

// MARK: - Profile

/// Placeholder Profile tab: the Demo mode switch, and links to the design system and data test screens.
struct ProfileView: View {
    @Query private var profiles: [DogProfile]
    @AppStorage(DemoWalker.enabledKey) private var demoMode = false
    @AppStorage(DemoWalker.speedKey) private var demoSpeed = 1

    var body: some View {
        List {
            Section {
                HStack(spacing: 16) {
                    DogPhoto(size: 56)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(profiles.first?.name ?? "Your dog")
                            .font(DWFont.title)
                        Text("Profile coming soon")
                            .font(DWFont.caption)
                            .foregroundStyle(Color.dwTextSecondary)
                    }
                }
                .padding(.vertical, 4)
            }

            Section {
                Toggle(isOn: $demoMode) {
                    Label("Demo mode", systemImage: "figure.walk.motion")
                }
                if demoMode {
                    Picker("Demo speed", selection: $demoSpeed) {
                        Text("1x").tag(1)
                        Text("2x").tag(2)
                        Text("4x").tag(4)
                    }
                    .pickerStyle(.segmented)
                }
            } header: {
                Text("Demo")
            } footer: {
                Text(demoMode ? "Start walk moves you along the route by itself (no GPS needed). After Reacted, it follows the calmer way home."
                              : "Walks use your real location.")
            }

            Section("For the team") {
                NavigationLink {
                    HelloStylesView()
                } label: {
                    Label("Hello Styles (design system)", systemImage: "paintpalette")
                }
                NavigationLink {
                    DataTestView()
                } label: {
                    Label("Data test (temporary)", systemImage: "tablecells")
                }
            }
        }
        .tint(Color.dwTeal)
        .navigationTitle("Profile")
    }
}

// MARK: - Placeholders

/// Simple "coming soon" screen for tabs we haven't built yet.
struct PlaceholderView: View {
    let icon: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 36))
                .foregroundStyle(Color.dwTeal)
                .frame(width: 80, height: 80)
                .background(Color.dwTealLight, in: Circle())
            Text(title)
                .font(DWFont.title)
                .foregroundStyle(Color.dwTextPrimary)
            Text(message)
                .font(DWFont.body)
                .foregroundStyle(Color.dwTextSecondary)
            Text("Coming soon")
                .font(DWFont.eyebrow)
                .foregroundStyle(Color.dwTextSecondary)
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.dwOffWhite)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    let container = SampleData.previewContainer
    RootView()
        .environment(WalkController(context: container.mainContext, connectivity: PhoneConnectivity()))
        .modelContainer(container)
}
