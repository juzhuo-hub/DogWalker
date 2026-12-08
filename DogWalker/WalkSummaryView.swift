//
//  WalkSummaryView.swift
//  DogWalker
//
//  Generated with Claude Code (Anthropic's AI coding assistant).
//
//  The "Walk complete" screen, matching the Figma walk-complete screens.
//  Shown after "End walk", and when a past walk is opened from the Walks tab:
//    - date and time, then distance, minutes, reactions and close calls,
//    - the map of the walk with its reaction (bright orange) and close call
//      (amber) dots,
//    - "What set Luna off?": every reaction with its time, place and trigger
//      (tap a trigger to set or change it); close calls show "Stayed calm",
//    - "How should routes treat this spot?" for each place Luna reacted:
//      Just this once / Temporarily stressful / Consistently difficult,
//    - "Save walk", which saves those choices to the hotspots (HotspotRules.swift).
//      It sits in a bar pinned to the bottom of the screen (above the tab bar when
//      opened from the Walks tab), so it's always visible and tappable.
//

import SwiftUI
import SwiftData
import MapKit

struct WalkSummaryView: View {
    @Environment(\.modelContext) private var context
    @Query private var bookmarks: [SavedWalkRoute]
    @State private var saveError = false
    @Query private var profiles: [DogProfile]
    @Query private var hotspots: [Hotspot]
    @Query private var allReactions: [Reaction]

    let walk: Walk
    /// True right after "End walk" (title "Walk complete"); false when opened from the Walks tab.
    var isNewWalk = false
    /// Called after saving.
    let onDone: () -> Void

    /// The choice picked for each place (by place id).
    @State private var choices: [Int: SpotChoice] = [:]
    /// The places, worked out once when the screen opens (so saving doesn't reshuffle them).
    @State private var places: [HotspotRules.Place] = []

    private var dogName: String { profiles.first?.name ?? "your dog" }
    private var events: [Reaction] { walk.reactions.sorted { $0.time < $1.time } }
    private var reactionCount: Int { walk.reactions.filter { $0.kind == .reacted }.count }
    private var closeCallCount: Int { walk.reactions.filter { $0.kind == .closeCall }.count }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                statsCard
                mapSection
                triggersSection
                ForEach(places) { place in
                    SpotChoiceCard(place: place, showsPlaceName: true,
                                   choice: Binding(get: { choices[place.id] ?? .justOnce },
                                                   set: { choice in
                                                       choices[place.id] = choice
                                                       if !isNewWalk {
                                                           HotspotRules.apply(choice, to: place, context: context)
                                                           do {
                                                               try context.save()
                                                               let updated = try context.fetch(FetchDescriptor<Hotspot>())
                                                               places = HotspotRules.places(on: walk, hotspots: updated)
                                                           } catch { saveError = true }
                                                       }
                                                   }))
                }
            }
            .padding(20)
        }
        .dwScrollAnchor()
        .dwStatusBarBackground()
        .background(Color.dwOffWhite)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            let saved = !isNewWalk && (bookmarks.contains { $0.path == walk.route }
                || SampleData.savedRoutes.contains { $0.path == walk.route })
            Button(isNewWalk ? "Save walk" : (saved ? "Route saved" : "Save route"), action: save)
                .disabled(!isNewWalk && (saved || walk.route.count < 2))
                .buttonStyle(.dwPrimary)
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 12)
                .frame(maxWidth: .infinity)
                .background(Color.dwOffWhite.shadow(.drop(color: .black.opacity(0.06), radius: 6, y: -2)))
        }
        .alert("Couldn’t save. Please try again.", isPresented: $saveError) { Button("OK") {} }
        .toolbar(isNewWalk ? .hidden : .visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        #if DEBUG
        .onAppear {
            // Terminal shortcuts for testing (same as tapping; see DebugCommands.swift).
            DebugCommands.register("summary.markFirstDifficult") {
                if let first = places.first { choices[first.id] = .consistentlyDifficult }
            }
            DebugCommands.register("summary.save") { save() }
        }
        #endif
        .onAppear {
            guard places.isEmpty else { return }
            places = HotspotRules.places(on: walk, hotspots: hotspots)
            for place in places { choices[place.id] = HotspotRules.currentChoice(for: place) }
        }
    }

    private func save() {
        if !isNewWalk {
            guard walk.route.count >= 2, !bookmarks.contains(where: { $0.path == walk.route }),
                  !SampleData.savedRoutes.contains(where: { $0.path == walk.route }) else { return }
            let bookmark = SavedWalkRoute(plan: .init(name: walk.routeName, minutes: walk.durationMinutes,
                                                      corners: [], streetPath: walk.route))
            context.insert(bookmark)
            do { try context.save() }
            catch { context.delete(bookmark); saveError = true }
            return
        }
        for place in places {
            HotspotRules.apply(choices[place.id] ?? .justOnce, to: place, context: context)
        }
        try? context.save()
        onDone()
    }

    // MARK: Header and numbers

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(isNewWalk ? "Walk complete" : walk.routeName)
                .font(DWFont.largeTitle)
                .foregroundStyle(Color.dwTextPrimary)
            // "Tue, Nov 10, 6:12 PM"
            Text(walk.startTime.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute()))
                .font(DWFont.body)
                .foregroundStyle(Color.dwTextSecondary)
        }
    }

    private var statsCard: some View {
        HStack(alignment: .top, spacing: 0) {
            stat(String(format: "%.1f", walk.distanceMiles), "mi")
            stat("\(walk.durationMinutes)", "min")
            stat("\(reactionCount)", reactionCount == 1 ? "reaction" : "reactions",
                 color: reactionCount > 0 ? Color(hex: 0xC2671E) : .dwTextPrimary)
            stat("\(closeCallCount)", closeCallCount == 1 ? "close call" : "close calls")
        }
        .dwCard()
    }

    private func stat(_ value: String, _ label: String, color: Color = .dwTextPrimary) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(DWFont.stat)
                .foregroundStyle(color)
                .monospacedDigit()
            Text(label)
                .font(DWFont.caption)
                .foregroundStyle(Color.dwTextSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Map

    private var mapSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            WalkSummaryMap(route: walk.route, reactions: events,
                           hotspots: HotspotRules.active(hotspots, reactions: allReactions))
                .frame(height: 220)
                .clipShape(RoundedRectangle(cornerRadius: 16))
            HStack(spacing: 24) {
                legendItem(.reacted, "Reaction")
                legendItem(.closeCall, "Close call")
            }
            .padding(.leading, 4)
        }
    }

    private func legendItem(_ kind: ReactionKind, _ label: String) -> some View {
        HStack(spacing: 6) {
            ReactionDot(kind: kind, size: 11)
            Text(label)
                .font(DWFont.caption)
                .foregroundStyle(Color.dwTextSecondary)
        }
    }

    // MARK: What set Luna off?

    private var triggersSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("What set \(dogName) off?")
                .font(DWFont.title)
                .foregroundStyle(Color.dwTextPrimary)
            Text(events.isEmpty ? "No reactions on this walk. Nice and calm."
                                : "Add a trigger to help find calmer routes.")
                .font(DWFont.body)
                .foregroundStyle(Color.dwTextSecondary)
            if !events.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(events.enumerated()), id: \.element.persistentModelID) { index, event in
                        EventRow(event: event, isLast: index == events.count - 1)
                    }
                }
                .dwCard()
                .padding(.top, 8)
            }
        }
    }
}

// MARK: - One reaction or close call

private struct EventRow: View {
    @Environment(\.modelContext) private var context
    let event: Reaction
    let isLast: Bool

    /// The four triggers, as chips.
    private let choices: [Trigger] = [.dog, .bikeCar, .kid, .other]

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            // Dot with a thin line down to the next event (a timeline).
            VStack(spacing: 0) {
                Circle().fill(event.kind.color).frame(width: 12, height: 12).padding(.top, 4)
                if !isLast {
                    Rectangle().fill(Color.dwTextSecondary.opacity(0.2)).frame(width: 1.5)
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 14) {
                    Text(event.time.formatted(date: .omitted, time: .shortened))
                        .font(DWFont.body.weight(.semibold))
                        .foregroundStyle(Color.dwTextSecondary)
                        .monospacedDigit()
                    Text(event.placeName)
                        .font(DWFont.body.weight(.medium))
                        .foregroundStyle(Color.dwTextPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if event.kind == .reacted {
                    HStack(spacing: 6) {
                        ForEach(choices, id: \.self) { trigger in
                            chip(trigger)
                        }
                    }
                } else {
                    Label("Stayed calm", systemImage: "checkmark")
                        .font(DWFont.caption.weight(.medium))
                        .foregroundStyle(Color.dwTeal)
                }
            }
            .padding(.bottom, isLast ? 0 : 18)
        }
    }

    private func chip(_ trigger: Trigger) -> some View {
        let selected = event.trigger == trigger
        return Button {
            event.trigger = trigger
            event.customTrigger = nil
            try? context.save()
        } label: {
            // "Other" shows the name of a trigger added in setup, if one was picked on the watch.
            Text(trigger == .other ? (event.customTrigger ?? trigger.rawValue) : trigger.rawValue)
                .font(DWFont.caption.weight(.semibold))
                .foregroundStyle(selected ? .white : Color.dwTextPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(selected ? Color.dwReacted : Color(hex: 0xEFF1F4), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - How should routes treat this spot?

struct SpotChoiceCard: View {
    let place: HotspotRules.Place
    var showsPlaceName = true
    @Binding var choice: SpotChoice

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("How should routes treat this spot?")
                    .font(DWFont.headline)
                    .foregroundStyle(Color.dwTextPrimary)
                if showsPlaceName {
                    Text(place.name)
                        .font(DWFont.body.weight(.medium))
                        .foregroundStyle(Color(hex: 0xC2671E))
                }
                Text("One reaction won't permanently mark a place as unsafe.")
                    .font(DWFont.caption)
                    .foregroundStyle(Color.dwTextSecondary)
            }
            ForEach(SpotChoice.allCases) { option in
                Button {
                    choice = option
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(option.rawValue)
                                .font(DWFont.body.weight(.semibold))
                                .foregroundStyle(Color.dwTextPrimary)
                            Text(option.detail)
                                .font(DWFont.caption)
                                .foregroundStyle(Color.dwTextSecondary)
                        }
                        Spacer(minLength: 8)
                        Image(systemName: choice == option ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 20))
                            .foregroundStyle(choice == option ? Color.dwTeal : Color.dwTextSecondary.opacity(0.4))
                    }
                    .padding(14)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(choice == option ? Color.dwTealLight : Color(hex: 0xF7F8FA))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(choice == option ? Color.dwTeal : Color.black.opacity(0.08),
                                    lineWidth: choice == option ? 1.5 : 1)
                    )
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(choice == option ? .isSelected : [])
            }
        }
        .dwCard()
    }
}

// MARK: - Map of one walk

/// The walk's path (teal), where it started (white dot), active hotspots, and its
/// reaction (bright orange) and close call (amber) dots.
struct WalkSummaryMap: View {
    let route: [Coordinate]
    let reactions: [Reaction]
    let hotspots: [Hotspot]

    var body: some View {
        let points = route + reactions.map(\.location)
        Map(initialPosition: .region(RouteMap.region(fitting: points.isEmpty ? hotspots.map(\.location) : points)),
            interactionModes: [.pan, .zoom]) {
            MapPolyline(coordinates: route.map(\.clCoordinate))
                .stroke(Color.dwTeal, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))

            ForEach(hotspots) { spot in
                Annotation(spot.name, coordinate: spot.location.clCoordinate) {
                    HotspotPin(spot: spot)
                }
                .annotationTitles(.hidden)
            }

            if let start = route.first {
                Annotation("Start", coordinate: start.clCoordinate) {
                    Circle().fill(.white).stroke(Color.dwTeal, lineWidth: 3).frame(width: 12, height: 12)
                }
                .annotationTitles(.hidden)
            }

            // Same grouping as the live walk map, so nearby dots sit side by side.
            ForEach(WalkMap.groups(of: reactions)) { group in
                Annotation("", coordinate: group.coordinate.clCoordinate) {
                    HStack(spacing: 2) {
                        ForEach(group.kinds.indices, id: \.self) { i in
                            ReactionDot(kind: group.kinds[i], size: 16)
                        }
                    }
                }
                .annotationTitles(.hidden)
            }
        }
        .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll, showsTraffic: false))
        .mapControls { }
    }
}
