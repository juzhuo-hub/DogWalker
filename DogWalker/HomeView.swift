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
//

import SwiftUI
import SwiftData
import MapKit

struct HomeView: View {
    @Environment(WalkController.self) private var walkController
    @Query private var profiles: [DogProfile]
    @Query private var walks: [Walk]
    @Query private var reactions: [Reaction]
    @Query private var hotspots: [Hotspot]

    /// Hotspots routes should still avoid (faded ones left out; see HotspotRules.swift).
    private var activeHotspots: [Hotspot] { HotspotRules.active(hotspots, reactions: reactions) }

    /// For now the suggestion is always the calm Clark Park Loop.
    private let suggestedRoute = SampleData.clarkParkLoop

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                Text("WEST PHILADELPHIA")
                    .font(DWFont.eyebrow)
                    .foregroundStyle(Color.dwTextSecondary)
                SuggestedWalkCard(route: suggestedRoute, hotspots: activeHotspots)
                statsRow
                Button("Start walk") {
                    walkController.start(route: suggestedRoute)   // RootView then shows the Walk screen
                }
                .buttonStyle(.dwPrimary)
                savedRoutes
            }
            .padding(20)
        }
        .background(Color.dwOffWhite)
        .toolbar(.hidden, for: .navigationBar)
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
            }
            Spacer(minLength: 12)
            VStack(spacing: 6) {
                DogPhoto(size: 64)
                Text(dogName)
                    .font(DWFont.headline)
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
            Text("Saved routes")
                .font(DWFont.headline)
                .foregroundStyle(Color.dwTextPrimary)
                .padding(.top, 8)
            ForEach(SampleData.savedRoutes, id: \.name) { route in
                SavedRouteRow(route: route, hotspots: activeHotspots) {
                    walkController.start(route: route)
                }
            }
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
    let route: SampleData.RoutePlan
    let hotspots: [Hotspot]

    /// A hotspot counts as avoided if the route never comes within this many meters of it.
    private let avoidDistance = 100.0

    private var avoidedCount: Int {
        hotspots.filter { route.path.closestDistance(to: $0.location) > avoidDistance }.count
    }

    /// Typical dog-walk pace (about 2.8 mph), rounded to the nearest 5 minutes.
    private var minutesText: String {
        let minutes = route.miles / 2.8 * 60
        return "about \(Int((minutes / 5).rounded()) * 5) min"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Today's suggested walk")
                    .font(DWFont.headline)
                Spacer()
                Image(systemName: "arrow.right")
                    .foregroundStyle(Color.dwTeal)
            }

            RouteMap(route: route.path, hotspots: hotspots)
                .frame(height: 200)
                .clipShape(RoundedRectangle(cornerRadius: 12))

            Text(route.name)
                .font(DWFont.title)

            HStack {
                Text("\(route.miles, specifier: "%.1f") mi · \(minutesText)")
                    .font(DWFont.caption)
                    .foregroundStyle(Color.dwTextSecondary)
                Spacer()
                if avoidedCount > 0 {
                    DWChip(text: "Avoids \(avoidedCount) hotspot\(avoidedCount == 1 ? "" : "s")")
                }
            }
        }
        .foregroundStyle(Color.dwTextPrimary)
        .dwCard()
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
        HStack(spacing: 14) {
            RouteMap(route: route.path, hotspots: hotspots)
                .frame(width: 72, height: 72)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .allowsHitTesting(false)
            VStack(alignment: .leading, spacing: 6) {
                Text(route.name)
                    .font(DWFont.headline)
                    .foregroundStyle(Color.dwTextPrimary)
                Text("\(route.miles, specifier: "%.1f") mi · about \(route.minutes) min")
                    .font(DWFont.caption)
                    .foregroundStyle(Color.dwTextSecondary)
                if passedCount > 0 {
                    DWChip(text: "Passes \(passedCount) hotspot\(passedCount == 1 ? "" : "s")")
                }
            }
            Spacer(minLength: 8)
            Button("Start", action: onStart)
                .font(DWFont.headline)
                .foregroundStyle(Color.dwTeal)
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
                .background(Color.dwTealLight, in: Capsule())
                .buttonStyle(.plain)
                .accessibilityLabel("Start \(route.name)")
        }
        .dwCard()
    }
}

// MARK: - Map

/// A calm, muted, non-interactive map: teal route line, orange hotspot circles.
struct RouteMap: View {
    let route: [Coordinate]
    let hotspots: [Hotspot]

    var body: some View {
        Map(initialPosition: .region(Self.region(fitting: route + hotspots.map(\.location))), interactionModes: []) {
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

            ForEach(hotspots) { spot in
                Annotation(spot.name, coordinate: spot.location.clCoordinate) {
                    ZStack {
                        Circle().fill(Color.dwOrange.opacity(0.25)).frame(width: 34, height: 34)
                        Circle().fill(Color.dwOrange).frame(width: 10, height: 10)
                    }
                }
                .annotationTitles(.hidden)
            }
        }
        .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll, showsTraffic: false))
        .mapControls { }   // no compass or other buttons
        .allowsHitTesting(false)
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

/// Shows the photo named "LunaPhoto" from Assets if there is one,
/// otherwise a placeholder dog icon.
struct DogPhoto: View {
    var size: CGFloat = 64

    var body: some View {
        Group {
            if let photo = UIImage(named: "LunaPhoto") {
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
    .modelContainer(container)
}
