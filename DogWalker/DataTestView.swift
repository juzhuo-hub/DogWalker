//
//  DataTestView.swift
//  DogWalker
//
//  Generated with Claude Code (Anthropic's AI coding assistant).
//
//  TEMPORARY test screen (opened from Hello Styles). Lists everything saved
//  on the phone (dog profile, hotspots, walks, reactions) plus a few totals,
//  so we can check the sample data loaded and matches the Figma numbers.
//  Delete this file once the real screens are built.
//

import SwiftUI
import SwiftData

struct DataTestView: View {
    @Environment(\.modelContext) private var context
    @Query private var profiles: [DogProfile]
    @Query(sort: \Hotspot.reactionCount, order: .reverse) private var hotspots: [Hotspot]
    @Query(sort: \Walk.startTime, order: .reverse) private var walks: [Walk]
    @Query(sort: \Reaction.time, order: .reverse) private var reactions: [Reaction]

    @State private var askToReload = false

    var body: some View {
        List {
            profileSection
            summarySection
            hotspotsSection
            walksSection
            reactionsSection
            reloadSection
        }
        .navigationTitle("Data Test")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: Sections

    private var profileSection: some View {
        Section("Dog profile") {
            ForEach(profiles) { dog in
                row("Name", dog.name)
                row("Known triggers", dog.knownTriggers.map(\.rawValue).joined(separator: ", "))
                row("Disliked places", dog.dislikedPlaces.joined(separator: "\n"))
            }
        }
    }

    private var summarySection: some View {
        Section {
            row("Walks", "\(walks.count)")
            row("Calm walks", "\(walks.filter(\.isCalm).count)")
            row("Reactions", "\(reacted.count)")
            row("Close calls", "\(reactions.count - reacted.count)")
            row("Reactions per week", weeklyCounts(of: .reacted))
            row("Close calls per week", weeklyCounts(of: .closeCall))
            row("Reactions 5–7 PM", "\(eveningCount) of \(reacted.count)")
            row("Triggers", triggerBreakdown)
        } header: {
            Text("Summary")
        } footer: {
            Text("Times are Philadelphia time. Weeks are 7-day blocks ending on the most recent walk, oldest first.")
        }
    }

    private var hotspotsSection: some View {
        Section("Hotspots (\(hotspots.count))") {
            ForEach(hotspots) { spot in
                VStack(alignment: .leading, spacing: 2) {
                    Text(spot.name).font(DWFont.headline)
                    Text("\(spot.reactionCount) reactions · \(spot.status.rawValue)")
                        .font(DWFont.caption)
                    coordinateText(spot.location)
                }
            }
        }
    }

    private var walksSection: some View {
        Section("Walks (\(walks.count))") {
            ForEach(walks) { walk in
                VStack(alignment: .leading, spacing: 2) {
                    Text(Self.dateTime.string(from: walk.startTime)).font(DWFont.headline)
                    Text("\(walk.routeName) · \(walk.distanceMiles, specifier: "%.2f") mi · \(walk.durationMinutes) min")
                        .font(DWFont.caption)
                    Text(walkResult(walk))
                        .font(DWFont.caption)
                        .foregroundStyle(walk.isCalm ? Color.dwTeal : Color.dwOrange)
                }
            }
        }
    }

    private var reactionsSection: some View {
        Section("Reactions & close calls (\(reactions.count))") {
            ForEach(reactions) { reaction in
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Circle()
                            .fill(reaction.kind == .reacted ? Color.dwOrange : Color.dwTeal)
                            .frame(width: 8, height: 8)
                        Text("\(reaction.kind.rawValue) · \(reaction.trigger.rawValue)")
                            .font(DWFont.headline)
                    }
                    Text(Self.dateTime.string(from: reaction.time)).font(DWFont.caption)
                    Text(reaction.placeName).font(DWFont.caption)
                    coordinateText(reaction.location)
                }
            }
        }
    }

    private var reloadSection: some View {
        Section {
            if askToReload {
                Text("This deletes all saved data and loads the sample data again.")
                    .font(DWFont.caption)
                Button("Yes, reload sample data", role: .destructive) {
                    SampleData.reload(into: context)
                    askToReload = false
                }
                Button("Cancel") { askToReload = false }
            } else {
                Button("Reload sample data…") { askToReload = true }
            }
        }
    }

    // MARK: Totals

    private var reacted: [Reaction] {
        reactions.filter { $0.kind == .reacted }
    }

    /// 7-day blocks counted back from the latest walk. Anything older goes in the first block.
    private func weeklyCounts(of kind: ReactionKind) -> String {
        guard let lastWalk = walks.first else { return "–" }
        let cal = SampleData.calendar
        let lastDay = cal.startOfDay(for: lastWalk.startTime)
        var counts = [0, 0, 0, 0, 0]
        for reaction in reactions where reaction.kind == kind {
            let days = cal.dateComponents([.day], from: cal.startOfDay(for: reaction.time), to: lastDay).day ?? 0
            let weeksAgo = min(days / 7, counts.count - 1)
            counts[counts.count - 1 - weeksAgo] += 1
        }
        return counts.map(String.init).joined(separator: ", ")
    }

    private var eveningCount: Int {
        reacted.filter { (17..<19).contains(SampleData.calendar.component(.hour, from: $0.time)) }.count
    }

    private var triggerBreakdown: String {
        let withTrigger = reacted.filter { $0.trigger != .notSet }
        guard !withTrigger.isEmpty else { return "–" }
        let parts = Trigger.allCases.filter { $0 != .notSet }.compactMap { trigger -> String? in
            let n = withTrigger.filter { $0.trigger == trigger }.count
            guard n > 0 else { return nil }
            return "\(trigger.rawValue) \(Int((Double(n) / Double(withTrigger.count) * 100).rounded()))%"
        }
        let notSet = reacted.count - withTrigger.count
        return parts.joined(separator: "\n") + (notSet > 0 ? "\n(\(notSet) not set yet)" : "")
    }

    private func walkResult(_ walk: Walk) -> String {
        let r = walk.reactions.filter { $0.kind == .reacted }.count
        let c = walk.reactions.count - r
        if r == 0 && c == 0 { return "Calm walk" }
        var parts: [String] = []
        if r > 0 { parts.append("\(r) reaction\(r == 1 ? "" : "s")") }
        if c > 0 { parts.append("\(c) close call\(c == 1 ? "" : "s")") }
        return parts.joined(separator: ", ")
    }

    // MARK: Helpers

    private func row(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(label).foregroundStyle(Color.dwTextSecondary)
            Spacer()
            Text(value).multilineTextAlignment(.trailing)
        }
        .font(DWFont.body)
    }

    private func coordinateText(_ c: Coordinate) -> some View {
        Text(String(format: "%.4f, %.4f", c.latitude, c.longitude))
            .font(.caption2.monospaced())
            .foregroundStyle(Color.dwTextSecondary)
    }

    private static let dateTime: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "EEE, MMM d, h:mm a"
        f.timeZone = SampleData.calendar.timeZone
        return f
    }()
}

#Preview {
    NavigationStack {
        DataTestView()
    }
    .modelContainer(SampleData.previewContainer)
}
