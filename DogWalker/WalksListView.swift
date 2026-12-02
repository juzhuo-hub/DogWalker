//
//  WalksListView.swift
//  DogWalker
//
//  Generated with Claude Code (Anthropic's AI coding assistant).
//
//  The Walks tab: every saved walk, newest first. Tapping one opens the same
//  summary as the "Walk complete" screen (WalkSummaryView), where triggers and
//  the "How should routes treat this spot?" choices can still be changed.
//

import SwiftUI
import SwiftData

struct WalksListView: View {
    @Query(sort: \Walk.startTime, order: .reverse) private var walks: [Walk]
    @State private var path: [Walk] = []

    var body: some View {
        NavigationStack(path: $path) {
            List {
                ForEach(walks.filter { !$0.inProgress }) { walk in
                    NavigationLink(value: walk) {
                        WalkRow(walk: walk)
                    }
                    .listRowBackground(Color.dwCard)
                }
            }
            .scrollContentBackground(.hidden)
            .dwScrollAnchor()
            .background(Color.dwOffWhite)
            .navigationTitle("Walks")
            .navigationDestination(for: Walk.self) { walk in
                WalkSummaryView(walk: walk) { path.removeLast() }
            }
            .overlay {
                if walks.isEmpty {
                    ContentUnavailableView("No walks yet", systemImage: DWTab.walks.icon,
                                           description: Text("Walks you finish show up here."))
                }
            }
        }
        #if DEBUG
        .onAppear {
            // Terminal shortcut for screenshots: open the newest walk.
            DebugCommands.register("openLatestWalk") {
                if let latest = walks.first(where: { !$0.inProgress }) { path = [latest] }
            }
        }
        #endif
    }
}

/// One walk in the list: date and time, route, distance and minutes, and how it went.
private struct WalkRow: View {
    let walk: Walk

    private var reactions: Int { walk.reactions.filter { $0.kind == .reacted }.count }
    private var closeCalls: Int { walk.reactions.filter { $0.kind == .closeCall }.count }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(walk.startTime.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute()))
                .font(DWFont.caption)
                .foregroundStyle(Color.dwTextSecondary)
            Text(walk.routeName)
                .font(DWFont.headline)
                .foregroundStyle(Color.dwTextPrimary)
            Text("\(walk.distanceMiles, specifier: "%.1f") mi · \(walk.durationMinutes) min")
                .font(DWFont.caption)
                .foregroundStyle(Color.dwTextSecondary)
            // On their own line so the chips never wrap.
            HStack(spacing: 8) {
                if reactions == 0 && closeCalls == 0 {
                    DWChip(text: "Calm walk", color: .dwTeal)
                } else {
                    if reactions > 0 {
                        DWChip(text: "\(reactions) reaction\(reactions == 1 ? "" : "s")", color: .dwReacted)
                    }
                    if closeCalls > 0 {
                        DWChip(text: "\(closeCalls) close call\(closeCalls == 1 ? "" : "s")", color: .dwCloseCall)
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }
}
