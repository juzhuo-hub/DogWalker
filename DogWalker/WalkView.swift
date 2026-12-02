//
//  WalkView.swift
//  DogWalker
//
//  Generated with Claude Code (Anthropic's AI coding assistant).
//
//  The walk-in-progress screen, matching the Figma walk screens (without the
//  "Hide watch" button and watch mock-up, since the real watch app does that):
//  full-screen map with the suggested route, hotspots, the phone's location and
//  live reaction dots; the "Walking with Luna" timer/distance card; the
//  "use your watch" card; and the "End walk" button.
//

import SwiftUI
import SwiftData
import MapKit

struct WalkView: View {
    @Environment(WalkController.self) private var walkController
    @Query private var profiles: [DogProfile]
    @Query private var hotspots: [Hotspot]

    private var dogName: String { profiles.first?.name ?? "your dog" }

    var body: some View {
        ZStack {
            WalkMap(route: walkController.route.path, hotspots: hotspots,
                    userLocation: walkController.currentLocation, reactions: walkController.reactions)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                statusCard
                Spacer()
                watchCard
                endButton
                    .padding(.top, 16)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 12)
        }
    }

    // MARK: Top card: timer and distance

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Circle().fill(Color.dwTeal).frame(width: 7, height: 7)
                Text("WALKING WITH \(dogName.uppercased())")
                    .font(DWFont.eyebrow)
                    .foregroundStyle(Color.dwTextSecondary)
            }
            HStack(alignment: .firstTextBaseline) {
                // Counts up from the start of the walk, e.g. 12:34.
                Text(walkController.startTime ?? .now, style: .timer)
                    .monospacedDigit()
                Spacer()
                Text("\(walkController.distanceMiles, specifier: "%.1f") mi")
                    .monospacedDigit()
            }
            .font(.system(size: 34, weight: .bold))
            .foregroundStyle(Color.dwTextPrimary)
        }
        .dwCard()
    }

    // MARK: Bottom card: use your watch

    private var watchCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Image(systemName: "applewatch")
                    .font(.system(size: 26))
                    .foregroundStyle(Color.dwTeal)
                    .frame(width: 56, height: 56)
                    .background(Color.dwTealLight, in: RoundedRectangle(cornerRadius: 14))
                Text("Put your phone away.\nYour watch has you covered.")
                    .font(DWFont.headline)
                    .foregroundStyle(Color.dwTextPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("Tap Reacted on your watch when \(dogName) barks or lunges, or Close call when \(dogName) almost did.")
                .font(DWFont.body)
                .foregroundStyle(Color.dwTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
            // Legend for the dots on the map.
            HStack(spacing: 16) {
                legendItem(.reacted)
                legendItem(.closeCall)
            }
        }
        .dwCard()
    }

    private func legendItem(_ kind: ReactionKind) -> some View {
        HStack(spacing: 6) {
            ReactionDot(kind: kind, size: 12)
            Text(kind.rawValue)
                .font(DWFont.caption)
                .foregroundStyle(Color.dwTextSecondary)
        }
    }

    // MARK: End walk

    private var endButton: some View {
        Button {
            walkController.end()
        } label: {
            Text("End walk")
                .font(DWFont.headline)
                .foregroundStyle(Color(hex: 0xC0392B))
                .padding(.horizontal, 36)
                .padding(.vertical, 14)
                .background(
                    Capsule()
                        .fill(Color.dwCard)
                        .shadow(color: .black.opacity(0.08), radius: 8, y: 2)
                )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Map

/// Full-screen walk map: teal suggested route, orange hotspot circles, the phone's
/// location (blue dot), and a dot for each reaction (bright orange) or close call (amber) on this walk.
struct WalkMap: View {
    let route: [Coordinate]
    let hotspots: [Hotspot]
    let userLocation: Coordinate?
    let reactions: [Reaction]

    @State private var position: MapCameraPosition = .automatic

    var body: some View {
        Map(position: $position) {
            MapPolyline(coordinates: route.map(\.clCoordinate))
                .stroke(Color.dwTeal, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))

            ForEach(hotspots) { spot in
                Annotation(spot.name, coordinate: spot.location.clCoordinate) {
                    ZStack {
                        Circle().fill(Color.dwOrange.opacity(0.25)).frame(width: 34, height: 34)
                        Circle().fill(Color.dwOrange).frame(width: 10, height: 10)
                    }
                }
                .annotationTitles(.hidden)
            }

            // Our own blue dot, from the same filtered readings used for distance,
            // so it always matches where reactions get saved. The pale halo stays
            // visible even when a reaction dot is logged right on top of it.
            if let userLocation {
                Annotation("You", coordinate: userLocation.clCoordinate) {
                    ZStack {
                        Circle().fill(Color.blue.opacity(0.18)).frame(width: 40, height: 40)
                        Circle().fill(Color.blue).frame(width: 14, height: 14)
                            .overlay(Circle().stroke(.white, lineWidth: 3))
                            .shadow(color: .black.opacity(0.2), radius: 2, y: 1)
                    }
                    .allowsHitTesting(false)
                }
                .annotationTitles(.hidden)
            }

            // Reactions logged close together (which would sit on top of each other
            // at this zoom) are drawn as one group, side by side in the order they
            // happened, so every dot stays visible. Taps pass through to the map, so
            // tapping can't reorder the dots (that was the orange/teal "flicker").
            ForEach(Self.groups(of: reactions)) { group in
                Annotation("", coordinate: group.coordinate.clCoordinate) {
                    HStack(spacing: 2) {
                        ForEach(group.kinds.indices, id: \.self) { i in
                            ReactionDot(kind: group.kinds[i], size: 18)
                        }
                    }
                    .allowsHitTesting(false)
                }
                .annotationTitles(.hidden)
            }
        }
        .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll, showsTraffic: false))
        .mapControls { }
        .onAppear {
            // Fit the route, with extra room at the top and bottom for the cards.
            var region = RouteMap.region(fitting: route + hotspots.map(\.location))
            region.span.latitudeDelta *= 2.0
            region.span.longitudeDelta *= 1.1
            region.center.latitude -= region.span.latitudeDelta * 0.12   // bottom cards are taller
            position = .region(region)
        }
    }

    /// Reactions within this many meters of each other share one map pin.
    static let groupingMeters = 40.0

    struct ReactionGroup: Identifiable {
        let id: Int
        let coordinate: Coordinate   // where the first reaction in the group was logged
        var kinds: [ReactionKind]    // in the order they happened
    }

    /// Groups reactions that were logged close together, oldest first.
    static func groups(of reactions: [Reaction]) -> [ReactionGroup] {
        var groups: [ReactionGroup] = []
        for reaction in reactions.sorted(by: { $0.time < $1.time }) {
            let here = reaction.location.clLocation
            if let i = groups.firstIndex(where: { $0.coordinate.clLocation.distance(from: here) <= groupingMeters }) {
                groups[i].kinds.append(reaction.kind)
            } else {
                groups.append(ReactionGroup(id: groups.count, coordinate: reaction.location, kinds: [reaction.kind]))
            }
        }
        return groups
    }
}

/// One reaction dot: bright orange (Reacted) or amber (Close call), with a white
/// outline and soft shadow so it stands out on the map and against the teal route.
struct ReactionDot: View {
    let kind: ReactionKind
    var size: CGFloat = 18

    var body: some View {
        Circle()
            .fill(kind.color)
            .frame(width: size, height: size)
            .overlay(Circle().stroke(.white, lineWidth: size / 6))
            .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
    }
}

#Preview {
    let container = SampleData.previewContainer
    let controller = WalkController(context: container.mainContext, connectivity: PhoneConnectivity())
    controller.start(route: SampleData.clarkParkLoop)
    return WalkView()
        .environment(controller)
        .modelContainer(container)
}
