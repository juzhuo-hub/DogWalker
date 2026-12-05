//
//  HomeView.swift
//  DogWalker
//
//  Generated with Claude Code (Anthropic's AI coding assistant).
//
//  The Home tab, matching the Figma home screen: greeting, Luna's photo,
//  today's suggested walk on a real Apple Map, this week's stats
//  (calculated from saved data), and the "Start walk" button, which opens
//  the Walk screen (WalkView). Below that, the user's other saved routes,
//  each with its own Start button.
//  The suggested walk comes from RouteSuggester.swift, with a short reason
//  ("Skips the stretch of Baltimore Ave where dogs usually are"). It's worked out again
//  whenever hotspots, counted reactions or her triggers change. The arrow
//  opens 2–3 alternatives to choose from.
//

import SwiftUI
import SwiftData
import MapKit

struct HomeView: View {
    @Environment(WalkController.self) private var walkController
    @Environment(RouteSuggester.self) private var suggester
    @Query(sort: \SavedWalkRoute.savedAt, order: .reverse) private var bookmarks: [SavedWalkRoute]
    @Query private var profiles: [DogProfile]
    @Query private var walks: [Walk]
    @Query private var reactions: [Reaction]
    @Query private var hotspots: [Hotspot]

    /// Hotspots routes should still avoid (faded ones left out; see HotspotRules.swift).
    private var activeHotspots: [Hotspot] { HotspotRules.active(hotspots, reactions: reactions) }

    @State private var showingAlternatives = false

    @State private var showingSavedRoutes = false

    @State private var location = StartingLocation()
    @AppStorage(DemoWalker.enabledKey) private var demo = false
    @Environment(\.scenePhase) private var phase
    @State private var planning = false
    @State private var savedChoice: SampleData.RoutePlan?

    var body: some View {
        GeometryReader { geometry in
            VStack(alignment: .leading, spacing: geometry.size.height < 600 ? 6 : 12) {
                header
                if let suggestion = suggester.chosen {
                    SuggestedWalkCard(suggestion: suggestion, hotspots: activeHotspots,
                                      title: location.coordinate == nil ? "Saved route preview" :
                                        (suggester.isBestChosen ? "Today's suggested walk" : "Your pick for today"),
                                      onShowAlternatives: { showingAlternatives = true })
                } else {
                    if let center = location.coordinate {
                        Map(initialPosition: .region(MKCoordinateRegion(center: center.clCoordinate,
                            latitudinalMeters: 1200, longitudinalMeters: 1200))) {
                            Marker("Current location", coordinate: center.clCoordinate)
                        }
                        .id(center)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    if suggester.isFinding { ProgressView("Finding nearby walks…") }
                }
                statsRow
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 6)
            .frame(maxHeight: .infinity)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 2) {
                Button("Start walk") { savedChoice = nil; planning = true }.buttonStyle(.dwPrimary)
                Button { savedChoice = nil; showingSavedRoutes = true } label: {
                    Label("Saved routes", systemImage: "bookmark")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }.buttonStyle(.plain).foregroundStyle(Color.dwTeal)
            }
            .padding(.horizontal, 20)
            .background(Color.dwOffWhite)
        }
        .navigationDestination(isPresented: $planning) {
            WalkPlanner(location: location, hotspots: activeHotspots, initialLoop: savedChoice ?? suggester.chosen?.plan)
        }
        .task(id: demo) { location.refresh(demo: demo) }
        .onChange(of: phase) { _, newPhase in
            if newPhase == .active && !planning { location.refresh(demo: demo) }
        }
        .onChange(of: location.coordinate) { _, origin in suggester.refresh(origin: origin) }
        .dwStatusBarBackground()
        .background(Color.dwOffWhite)
        .toolbar(.hidden, for: .navigationBar)
        // Recalculate whenever hotspots, counted reactions or her triggers change.
        .task(id: RouteSuggester.fingerprint(hotspots: hotspots, reactions: reactions, profiles: profiles)) {
            suggester.refresh(origin: location.coordinate)
        }
        #if DEBUG
        .onAppear {
            // Terminal shortcut for screenshots (see DebugCommands.swift).
            DebugCommands.register("home.alternatives") { showingAlternatives = true }
        }
        #endif
        .sheet(isPresented: $showingSavedRoutes, onDismiss: {
            if savedChoice != nil { planning = true }
        }) {
            NavigationStack {
                ScrollView { savedRoutes.padding(20) }
                    .navigationTitle("Saved routes")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showingSavedRoutes = false }
                        }
                    }
            }
        }
        .sheet(isPresented: $showingAlternatives) {
            AlternativesSheet(hotspots: activeHotspots)
                .presentationDetents([.medium, .large])
        }
    }

    // MARK: Header

    private var dogName: String { profiles.first?.name ?? "Your dog" }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 6) {
                Text(Self.greeting(for: .now))
                    .font(DWFont.body)
                    .foregroundStyle(Color.dwTextSecondary)
                Text("A calmer walk starts here.")
                    .font(DWFont.largeTitle)
                    .foregroundStyle(Color.dwTextPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(location.label.uppercased())
                    .font(DWFont.eyebrow)
                    .foregroundStyle(Color.dwTextSecondary)
            }
            Spacer(minLength: 12)
            VStack(spacing: 6) {
                DogPhoto(size: 78)
                Text(dogName)
                    .font(.title3.bold())
                    .foregroundStyle(Color.dwTextPrimary)
            }
        }
    }

    /// "Good morning" before noon, "Good afternoon" until 5 PM, "Good evening" after.
    static func greeting(for date: Date) -> String {
        switch Calendar.current.component(.hour, from: date) {
        case 4..<12: return "Good morning"
        case 12..<17: return "Good afternoon"
        default: return "Good evening"
        }
    }

    // MARK: Saved routes

    private var savedRoutes: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(bookmarks) { bookmark in
                savedRouteRow(bookmark.plan)
            }
            ForEach(SampleData.savedRoutes, id: \.name) { route in
                savedRouteRow(route)
            }
        }
    }

    private func savedRouteRow(_ route: SampleData.RoutePlan) -> some View {
        SavedRouteRow(route: route, hotspots: activeHotspots) {
            savedChoice = route
            showingSavedRoutes = false
        }
    }

    // MARK: Stats row

    private var statsRow: some View {
        HStack(spacing: 0) {
            stat(WalkStats.count(.reacted, in: reactions, weeksAgo: 0), "Reactions this week", color: .dwTextPrimary)
            Divider().frame(height: 44)
            stat(WalkStats.count(.reacted, in: reactions, weeksAgo: 1), "Last week", color: .dwTeal)
            Divider().frame(height: 44)
            stat(WalkStats.calmWalks(in: walks, weeksAgo: 0), "Calm walks", color: .dwTeal)
        }
    }

    private func stat(_ value: Int, _ label: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(value)")
                .font(DWFont.stat)
                .foregroundStyle(color)
            Text(label)
                .font(DWFont.caption)
                .foregroundStyle(Color.dwTextSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
    }
}

// MARK: - Suggested walk card

struct SuggestedWalkCard: View {
    let suggestion: RouteSuggester.Suggestion
    let hotspots: [Hotspot]
    var title = "Today's suggested walk"
    let onShowAlternatives: () -> Void

    private var route: SampleData.RoutePlan { suggestion.plan }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Button(action: onShowAlternatives) {
                HStack {
                    Text(title)
                        .font(DWFont.headline)
                    Spacer()
                    Image(systemName: "arrow.right")
                        .foregroundStyle(Color.dwTeal)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Shows other routes to choose from")

            RouteMap(route: route.path, hotspots: hotspots)
                .id(route.name)   // re-fit the map when the suggestion changes
                .frame(minHeight: 0, maxHeight: 200)
                .clipShape(RoundedRectangle(cornerRadius: 12))

            VStack(alignment: .leading, spacing: 6) {
                Text(route.name)
                    .font(DWFont.title)
                RouteReason(suggestion: suggestion)
            }

            HStack {
                Text("\(route.miles, specifier: "%.1f") mi · about \(route.minutes) min")
                    .font(DWFont.caption)
                    .foregroundStyle(Color.dwTextSecondary)
                Spacer()
                HotspotChip(suggestion: suggestion)
            }
        }
        .foregroundStyle(Color.dwTextPrimary)
        .dwCard()
    }
}

/// The one-line reason for a suggestion, with a small icon.
struct RouteReason: View {
    let suggestion: RouteSuggester.Suggestion

    var body: some View {
        Label {
            Text(suggestion.reason)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: suggestion.passedHotspots > 0 ? "exclamationmark.triangle.fill" : "sparkles")
                .foregroundStyle(suggestion.passedHotspots > 0 ? Color.dwOrange : Color.dwTeal)
        }
        .font(DWFont.body)
        .foregroundStyle(Color.dwTextSecondary)
    }
}

/// "Avoids 2 hotspots" (or "Passes 1 hotspot").
struct HotspotChip: View {
    let suggestion: RouteSuggester.Suggestion

    var body: some View {
        if suggestion.passedHotspots > 0 {
            DWChip(text: "Passes \(suggestion.passedHotspots) hotspot\(suggestion.passedHotspots == 1 ? "" : "s")",
                   color: .dwReacted)
        } else if suggestion.avoidedHotspots > 0 {
            DWChip(text: "Avoids \(suggestion.avoidedHotspots) hotspot\(suggestion.avoidedHotspots == 1 ? "" : "s")")
        }
    }
}

// MARK: - Alternatives

/// Opened from the suggested walk's arrow: the suggestion plus 2–3 other loops to choose from.
struct AlternativesSheet: View {
    @Environment(RouteSuggester.self) private var suggester
    @Environment(\.dismiss) private var dismiss
    let hotspots: [Hotspot]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(suggester.suggestions.first?.isSaved == true
                         ? "Couldn't reach Apple Maps, so these are your saved loops."
                         : "Loops around home, calmest first.")
                        .font(DWFont.body)
                        .foregroundStyle(Color.dwTextSecondary)
                    ForEach(Array(suggester.suggestions.enumerated()), id: \.element.id) { index, suggestion in
                        AlternativeRow(suggestion: suggestion, hotspots: hotspots, isBest: index == 0,
                                       isChosen: suggestion.id == suggester.chosen?.id) {
                            suggester.choose(suggestion)
                            dismiss()
                        }
                    }
                }
                .padding(20)
            }
            .background(Color.dwOffWhite)
            .navigationTitle("Choose today's walk")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .tint(Color.dwTeal)
    }
}

private struct AlternativeRow: View {
    let suggestion: RouteSuggester.Suggestion
    let hotspots: [Hotspot]
    let isBest: Bool
    let isChosen: Bool
    let onChoose: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            RouteMap(route: suggestion.plan.path, hotspots: hotspots)
                .frame(width: 80, height: 80)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            Button(action: onChoose) {
                HStack(alignment: .top, spacing: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Text(suggestion.plan.name)
                                .font(DWFont.headline)
                                .foregroundStyle(Color.dwTextPrimary)
                                .lineLimit(2)
                            if isBest {
                                Text("BEST")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(Color(hex: 0x1E6F65))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.dwTealLight, in: Capsule())
                            }
                        }
                        Text("\(suggestion.plan.miles, specifier: "%.1f") mi · about \(suggestion.plan.minutes) min")
                            .font(DWFont.caption)
                            .foregroundStyle(Color.dwTextSecondary)
                        RouteReason(suggestion: suggestion)
                            .font(DWFont.caption)
                        HotspotChip(suggestion: suggestion)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: isChosen ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 20))
                        .foregroundStyle(isChosen ? Color.dwTeal : Color.dwTextSecondary.opacity(0.4))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isChosen ? .isSelected : [])
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.dwCard)
                .shadow(color: .black.opacity(0.05), radius: 8, y: 2)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(isChosen ? Color.dwTeal : .clear, lineWidth: 1.5)
        )
    }
}

// MARK: - Saved route row

/// One saved route: name, length, how many hotspots it passes, and a Start button.
struct SavedRouteRow: View {
    let route: SampleData.RoutePlan
    let hotspots: [Hotspot]
    let onStart: () -> Void

    /// A route "passes" a hotspot if it comes within this many meters of it.
    private let passDistance = 100.0

    private var passedCount: Int {
        hotspots.filter { route.path.closestDistance(to: $0.location) <= passDistance }.count
    }

    var body: some View {
        HStack(spacing: 12) {
            RouteMap(route: route.path, hotspots: hotspots)
                .frame(width: 64, height: 64)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 6) {
                Text(route.name)
                    .font(DWFont.headline)
                    .foregroundStyle(Color.dwTextPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text("\(route.miles, specifier: "%.1f") mi · \(route.minutes) min")
                    .font(DWFont.caption)
                    .foregroundStyle(Color.dwTextSecondary)
                    .lineLimit(1)
                if passedCount > 0 {
                    DWChip(text: "Passes \(passedCount) hotspot\(passedCount == 1 ? "" : "s")")
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
            }
            .layoutPriority(1)
            Spacer(minLength: 4)
            Button("Start", action: onStart)
                .font(DWFont.headline)
                .foregroundStyle(Color.dwTeal)
                .fixedSize()
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Color.dwTealLight, in: Capsule())
                .buttonStyle(.plain)
                .accessibilityLabel("Start \(route.name)")
        }
        .dwCard()
    }
}

// MARK: - Map

/// A calm, muted, zoomable map: teal route line, orange hotspot circles.
struct RouteMap: View {
    let route: [Coordinate]
    let hotspots: [Hotspot]

    var stops: [Coordinate] = []
    var showsEndpoint = false

    var body: some View {
        Map(initialPosition: .region(Self.region(fitting: route.isEmpty ? hotspots.map(\.location) : route)), interactionModes: [.pan, .zoom]) {
            MapPolyline(coordinates: route.map(\.clCoordinate))
                .stroke(Color.dwTeal, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))

            if let start = route.first {
                Annotation("Start", coordinate: start.clCoordinate) {
                    Circle()
                        .fill(.white)
                        .stroke(Color.dwTeal, lineWidth: 3)
                        .frame(width: 12, height: 12)
                }
                .annotationTitles(.hidden)
            }

            ForEach(Array(stops.enumerated()), id: \.offset) { index, stop in
                Marker("Stop \(index + 1)", systemImage: "mappin", coordinate: stop.clCoordinate)
                    .tint(Color.dwTeal)
            }
            if showsEndpoint, let end = route.last {
                Marker("End", systemImage: "flag.fill", coordinate: end.clCoordinate)
                    .tint(Color.dwTeal)
            }
            ForEach(hotspots) { spot in
                Annotation(spot.name, coordinate: spot.location.clCoordinate) {
                    HotspotPin(spot: spot)
                }
                .annotationTitles(.hidden)
            }
        }
        .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll, showsTraffic: false))
        .mapControls { }   // no compass or other buttons
    }

    /// Fit the given points (route and hotspots), with a little breathing room.
    static func region(fitting points: [Coordinate]) -> MKCoordinateRegion {
        guard !points.isEmpty else {
            return MKCoordinateRegion(center: SampleData.baltimoreAnd45th.coordinate.clCoordinate,
                                      latitudinalMeters: 1000, longitudinalMeters: 1000)
        }
        let lats = points.map(\.latitude), lons = points.map(\.longitude)
        let center = CLLocationCoordinate2D(latitude: (lats.min()! + lats.max()!) / 2,
                                            longitude: (lons.min()! + lons.max()!) / 2)
        let span = MKCoordinateSpan(latitudeDelta: (lats.max()! - lats.min()!) * 1.35,
                                    longitudeDelta: (lons.max()! - lons.min()!) * 1.25)
        return MKCoordinateRegion(center: center, span: span)
    }
}

// MARK: - Dog photo

/// Shows the photo picked in setup, else the photo named "LunaPhoto" from Assets
/// if there is one, otherwise a placeholder dog icon.
struct DogPhoto: View {
    var size: CGFloat = 64
    @Query private var profiles: [DogProfile]

    var body: some View {
        Group {
            if let data = profiles.first?.photoData, let photo = UIImage(data: data) {
                Image(uiImage: photo)
                    .resizable()
                    .scaledToFill()
            } else if let photo = UIImage(named: "LunaPhoto") {
                Image(uiImage: photo)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "dog.fill")
                    .font(.system(size: size * 0.45))
                    .foregroundStyle(Color.dwTeal)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.dwTealLight)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().stroke(.white, lineWidth: 2))
        .shadow(color: .black.opacity(0.1), radius: 4, y: 2)
    }
}

#Preview {
    let container = SampleData.previewContainer
    NavigationStack {
        HomeView()
    }
    .environment(WalkController(context: container.mainContext, connectivity: PhoneConnectivity()))
    .environment(RouteSuggester(context: container.mainContext))
    .modelContainer(container)
}
