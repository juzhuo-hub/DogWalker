//
//  InsightsView.swift
//  DogWalker
//
//  Generated with Claude Code (Anthropic's AI coding assistant).
//
//  The Insights tab, "Luna's patterns", matching the Figma insights screen.
//  Everything is calculated from the saved walks, reactions and hotspots:
//    - When: reactions by time of day, the busiest time highlighted,
//    - Where: the active hotspots (up to 5) with their reaction counts and status,
//    - What: the most common triggers, as percentages,
//    - Progress: reactions and close calls per week (rolling weeks, see WalkStats.swift).
//

import SwiftUI
import SwiftData
import MapKit
import Charts

struct InsightsView: View {
    @Query private var profiles: [DogProfile]
    @Query private var walks: [Walk]
    @Query private var reactions: [Reaction]
    @Query private var hotspots: [Hotspot]

    /// "Find a calmer route →" (goes to Home, where the suggested walk is).
    let onFindRoute: () -> Void

    private var dogName: String { profiles.first?.name ?? "Your dog" }
    private var reacted: [Reaction] { reactions.filter { $0.kind == .reacted } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("\(dogName)'s patterns")
                        .font(DWFont.largeTitle)
                        .foregroundStyle(Color.dwTextPrimary)
                    Button(action: onFindRoute) {
                        Text("Find a calmer route \(Image(systemName: "arrow.right"))")
                            .font(DWFont.headline)
                            .foregroundStyle(Color.dwTeal)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.bottom, 4)

                if reacted.isEmpty && reactions.isEmpty {
                    Text("Patterns show up here after a few walks.")
                        .font(DWFont.body)
                        .foregroundStyle(Color.dwTextSecondary)
                        .dwCard()
                } else {
                    WhenCard(reactions: reacted)
                    WhereCard(hotspots: hotspots, reactions: reactions)
                    WhatCard(reactions: reacted)
                    ProgressCard(dogName: dogName, weeks: InsightsStats.weeks(walks: walks, reactions: reactions))
                }
            }
            .padding(20)
        }
        .dwScrollAnchor()
        .dwStatusBarBackground()
        .background(Color.dwOffWhite)
        .toolbar(.hidden, for: .navigationBar)
    }
}

// MARK: - The math

enum InsightsStats {
    /// A slice of the day. `words` is used in "Most reactions happen between …".
    struct TimeSlot: Identifiable {
        let id: Int
        let label: String
        let words: String
        var count = 0
    }

    /// Reactions by time of day. Early mornings count with 7–9 AM, late nights with 9–11 PM.
    static func timesOfDay(_ reactions: [Reaction], calendar: Calendar = .current) -> [TimeSlot] {
        var slots = [
            TimeSlot(id: 0, label: "7–9", words: "7 and 9 AM"),
            TimeSlot(id: 1, label: "9–12", words: "9 AM and noon"),
            TimeSlot(id: 2, label: "12–3", words: "noon and 3 PM"),
            TimeSlot(id: 3, label: "3–5", words: "3 and 5 PM"),
            TimeSlot(id: 4, label: "5–7", words: "5 and 7 PM"),
            TimeSlot(id: 5, label: "7–9", words: "7 and 9 PM"),
            TimeSlot(id: 6, label: "9–11", words: "9 and 11 PM"),
        ]
        for reaction in reactions {
            let hour = calendar.component(.hour, from: reaction.time)
            let slot: Int
            switch hour {
            case ..<9: slot = 0
            case 9..<12: slot = 1
            case 12..<15: slot = 2
            case 15..<17: slot = 3
            case 17..<19: slot = 4
            case 19..<21: slot = 5
            default: slot = 6
            }
            slots[slot].count += 1
        }
        return slots
    }

    struct TriggerShare: Identifiable {
        var id: Trigger { trigger }
        let trigger: Trigger
        let percent: Int
    }

    /// The share of each trigger among reactions that have one picked, biggest first.
    static func triggerShares(_ reactions: [Reaction]) -> [TriggerShare] {
        let tagged = reactions.filter { $0.trigger != .notSet }
        guard !tagged.isEmpty else { return [] }
        let counts = Dictionary(grouping: tagged, by: \.trigger).mapValues(\.count)
        return counts.sorted { $0.value > $1.value }
            .map { TriggerShare(trigger: $0.key, percent: Int((Double($0.value) / Double(tagged.count) * 100).rounded())) }
    }

    struct Week: Identifiable {
        var id: Date { start }
        let start: Date
        let reactions: Int
        let closeCalls: Int
    }

    /// Reactions and close calls per rolling week, oldest first, back to the first saved walk (up to 8 weeks).
    static func weeks(walks: [Walk], reactions: [Reaction], now: Date = .now) -> [Week] {
        guard let oldest = walks.map(\.startTime).min() else { return [] }
        var result: [Week] = []
        for weeksAgo in 0..<8 {
            let range = WalkStats.week(weeksAgo, now: now)
            guard range.upperBound > oldest else { break }
            result.append(Week(start: range.lowerBound,
                               reactions: WalkStats.count(.reacted, in: reactions, weeksAgo: weeksAgo, now: now),
                               closeCalls: WalkStats.count(.closeCall, in: reactions, weeksAgo: weeksAgo, now: now)))
        }
        return result.reversed()
    }

    /// "Reactions are down 55%. Close calls are up, Luna is learning."
    static func progressSentence(_ weeks: [Week], dogName: String) -> String {
        guard let first = weeks.first, let last = weeks.last, weeks.count > 1 else {
            return "Keep walking to see how \(dogName) is doing week to week."
        }
        var sentence: String
        if first.reactions == 0 {
            sentence = last.reactions == 0 ? "No reactions lately." : "Reactions are up this week."
        } else {
            let change = Int((Double(last.reactions - first.reactions) / Double(first.reactions) * 100).rounded())
            if change < 0 { sentence = "Reactions are down \(-change)%." }
            else if change > 0 { sentence = "Reactions are up \(change)%." }
            else { sentence = "Reactions are steady." }
        }
        if last.closeCalls > first.closeCalls {
            sentence += " Close calls are up, \(dogName) is learning."
        }
        return sentence
    }
}

// MARK: - When

private struct WhenCard: View {
    let reactions: [Reaction]

    var body: some View {
        let slots = InsightsStats.timesOfDay(reactions)
        let most = slots.map(\.count).max() ?? 0
        let peak = slots.first { $0.count == most && most > 0 }
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("When").font(DWFont.title)
                Spacer()
                Text("REACTIONS").font(DWFont.eyebrow).foregroundStyle(Color.dwTextSecondary)
            }
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(slots) { slot in
                    VStack(spacing: 8) {
                        RoundedRectangle(cornerRadius: 6)
                            .fill(slot.id == peak?.id ? Color.dwReacted : Color.dwTeal.opacity(0.2))
                            .frame(height: most == 0 ? 8 : max(8, 72 * CGFloat(slot.count) / CGFloat(most)))
                        Text(slot.label)
                            .font(DWFont.caption)
                            .foregroundStyle(Color.dwTextSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(slot.words): \(slot.count) reactions")
                }
            }
            .frame(height: 100, alignment: .bottom)
            if let peak {
                Text("Most reactions happen between \(peak.words).")
                    .font(DWFont.body)
                    .foregroundStyle(Color.dwTextSecondary)
            }
        }
        .foregroundStyle(Color.dwTextPrimary)
        .dwCard()
    }
}

// MARK: - Where

private struct WhereCard: View {
    let hotspots: [Hotspot]
    let reactions: [Reaction]

    private struct Row: Identifiable {
        var id: PersistentIdentifier { spot.persistentModelID }
        let spot: Hotspot
        let count: Int
        let status: String
        let active: Bool
    }

    private var rows: [Row] {
        hotspots.map { spot in
            let active = HotspotRules.isActive(spot, reactions: reactions)
            let status: String
            if !active {
                status = "Faded"
            } else if let fades = HotspotRules.fadeDate(of: spot, in: reactions) {
                status = "Temporarily stressful · fades \(fades.formatted(.dateTime.month(.abbreviated).day()))"
            } else {
                status = spot.status.rawValue
            }
            return Row(spot: spot, count: HotspotRules.reactionCount(for: spot, in: reactions), status: status, active: active)
        }
        // Active hotspots first ("Consistently difficult" before "Temporarily stressful"),
        // then by reactions, so a spot just marked on Walk complete always shows up.
        .sorted { a, b in
            if a.active != b.active { return a.active }
            let aHard = a.spot.status == .consistentlyDifficult, bHard = b.spot.status == .consistentlyDifficult
            if aHard != bHard { return aHard }
            return a.count > b.count
        }
        .prefix(5)
        .map { $0 }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Where").font(DWFont.title)
            if rows.isEmpty {
                Text("No hotspots yet.")
                    .font(DWFont.body)
                    .foregroundStyle(Color.dwTextSecondary)
            } else {
                hotspotMap
                    .id(rows.map(\.spot.name))   // re-fit the map when the hotspots change
                    .frame(height: 130)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                VStack(spacing: 12) {
                    ForEach(rows) { row in
                        HStack(alignment: .firstTextBaseline) {
                            Circle().fill(row.active ? Color.dwOrange : Color.dwTextSecondary.opacity(0.4))
                                .frame(width: 9, height: 9)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(row.spot.name).font(DWFont.body)
                                Text(row.status)
                                    .font(DWFont.caption)
                                    .foregroundStyle(Color.dwTextSecondary)
                            }
                            Spacer(minLength: 8)
                            Text("\(row.count) reaction\(row.count == 1 ? "" : "s")")
                                .font(DWFont.body)
                                .foregroundStyle(Color.dwTextSecondary)
                        }
                    }
                }
            }
        }
        .foregroundStyle(Color.dwTextPrimary)
        .dwCard()
    }

    /// The hotspots on a small map of the neighborhood (home included, for context).
    private var hotspotMap: some View {
        var region = RouteMap.region(fitting: rows.map(\.spot.location) + [SampleData.baltimoreAnd45th.coordinate])
        region.span.latitudeDelta = max(region.span.latitudeDelta * 1.6, 0.004)
        region.span.longitudeDelta = max(region.span.longitudeDelta * 1.3, 0.006)
        return Map(initialPosition: .region(region), interactionModes: []) {
            ForEach(rows) { row in
                Annotation(row.spot.name, coordinate: row.spot.location.clCoordinate) {
                    ZStack {
                        Circle().fill(Color.dwOrange.opacity(row.active ? 0.25 : 0.12)).frame(width: 40, height: 40)
                        Circle().fill(row.active ? Color.dwOrange : Color.gray).frame(width: 11, height: 11)
                    }
                }
                .annotationTitles(.hidden)
            }
        }
        .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll, showsTraffic: false))
        .mapControls { }
        .allowsHitTesting(false)
    }
}

// MARK: - What

private struct WhatCard: View {
    let reactions: [Reaction]

    private func name(_ trigger: Trigger) -> String {
        switch trigger {
        case .dog: return "Dogs"
        case .bikeCar: return "Bikes & cars"
        case .kid: return "Kids"
        case .other, .notSet: return "Other"
        }
    }

    var body: some View {
        let shares = InsightsStats.triggerShares(reactions)
        VStack(alignment: .leading, spacing: 14) {
            Text("What").font(DWFont.title)
            if shares.isEmpty {
                Text("Pick triggers after walks to see what sets her off.")
                    .font(DWFont.body)
                    .foregroundStyle(Color.dwTextSecondary)
            }
            ForEach(Array(shares.enumerated()), id: \.element.id) { index, share in
                HStack(spacing: 12) {
                    Text(name(share.trigger))
                        .font(DWFont.body.weight(.medium))
                        .frame(width: 104, alignment: .leading)
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color(hex: 0xEFF1F4))
                            Capsule()
                                .fill(index == 0 ? Color.dwReacted : Color.dwTeal.opacity(0.45))
                                .frame(width: geo.size.width * CGFloat(share.percent) / 100)
                        }
                    }
                    .frame(height: 10)
                    Text("\(share.percent)%")
                        .font(DWFont.body)
                        .foregroundStyle(Color.dwTextSecondary)
                        .monospacedDigit()
                        .frame(width: 44, alignment: .trailing)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .foregroundStyle(Color.dwTextPrimary)
        .dwCard()
    }
}

// MARK: - Progress

private struct ProgressCard: View {
    let dogName: String
    let weeks: [InsightsStats.Week]

    private struct Point: Identifiable {
        let id: String
        let start: Date
        let series: String
        let value: Int
    }

    private var points: [Point] {
        weeks.flatMap { week in [
            Point(id: "r\(week.start)", start: week.start, series: "Reactions", value: week.reactions),
            Point(id: "c\(week.start)", start: week.start, series: "Close calls", value: week.closeCalls),
        ] }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Progress").font(DWFont.title)
                Spacer()
                HStack(spacing: 12) {
                    key(Color.dwTeal, "Reactions")
                    key(Color.dwCloseCall, "Close calls")
                }
            }
            Chart(points) { point in
                LineMark(x: .value("Week", point.start), y: .value("Count", point.value))
                    .foregroundStyle(by: .value("Series", point.series))
                    .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
                    .interpolationMethod(.monotone)
                // Numbers at both ends, like the design's "9 … 4".
                if point.start == weeks.first?.start || point.start == weeks.last?.start {
                    PointMark(x: .value("Week", point.start), y: .value("Count", point.value))
                        .foregroundStyle(by: .value("Series", point.series))
                        .symbolSize(30)
                        .annotation(position: .top, spacing: 4) {
                            Text("\(point.value)")
                                .font(DWFont.caption.weight(.semibold))
                                .foregroundStyle(point.series == "Reactions" ? Color.dwTeal : Color(hex: 0xB38600))
                        }
                }
            }
            .chartForegroundStyleScale(["Reactions": Color.dwTeal, "Close calls": Color.dwCloseCall])
            .chartLegend(.hidden)
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartYScale(domain: 0...(Double(points.map(\.value).max() ?? 1) * 1.25))
            .frame(height: 110)
            if let first = weeks.first, let last = weeks.last {
                HStack {
                    Text(first.start.formatted(.dateTime.month(.abbreviated).day()))
                    Spacer()
                    Text(last.start.formatted(.dateTime.month(.abbreviated).day()))
                }
                .font(DWFont.caption)
                .foregroundStyle(Color.dwTextSecondary)
            }
            Text(InsightsStats.progressSentence(weeks, dogName: dogName))
                .font(DWFont.body)
                .foregroundStyle(Color.dwTeal)
        }
        .foregroundStyle(Color.dwTextPrimary)
        .dwCard()
    }

    private func key(_ color: Color, _ label: String) -> some View {
        HStack(spacing: 5) {
            Capsule().fill(color).frame(width: 14, height: 4)
            Text(label).font(DWFont.caption).foregroundStyle(Color.dwTextSecondary)
        }
    }
}
