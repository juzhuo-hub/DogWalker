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
//  Near a hotspot, a "Hotspot ahead" banner drops in under the top card.
//  After a reaction, the calmer way home is drawn on the map with a
//  "Rerouting away from reaction" label, and the bottom card becomes
//  "A calmer way home. Follow your watch."
//

import SwiftUI
import SwiftData
import MapKit

struct WalkView: View {
    @Environment(WalkController.self) private var walkController
    @Query private var profiles: [DogProfile]
    @Query private var hotspots: [Hotspot]
    @Query private var allReactions: [Reaction]

    private var dogName: String { profiles.first?.name ?? "your dog" }

    var body: some View {
        ZStack {
            WalkMap(route: walkController.route.path,
                    hotspots: HotspotRules.active(hotspots, reactions: allReactions),
                    userLocation: walkController.currentLocation, reactions: walkController.reactions,
                    escapePath: walkController.escape?.route?.path)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                statusCard
                if let warning = walkController.hotspotWarning {
                    HotspotBanner(alert: warning, onDismiss: walkController.dismissHotspotWarning)
                        .padding(.top, 10)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
                Spacer()
                if let escape = walkController.escape {
                    EscapeCard(escape: escape, dogName: dogName)
                        .transition(.opacity)
                } else {
                    watchCard
                }
                endButton
                    .padding(.top, 16)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 12)
            .animation(.easeInOut(duration: 0.3), value: walkController.hotspotWarning?.name)
            .animation(.easeInOut(duration: 0.3), value: walkController.escape == nil)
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

// MARK: - Hotspot banner

/// "Hotspot ahead": the place, how many reactions happened there, and the usual trigger.
struct HotspotBanner: View {
    let alert: HotspotAlert
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 22))
                .foregroundStyle(Color.dwOrange)
                .frame(width: 48, height: 48)
                .background(Color.dwOrangeLight, in: RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 4) {
                Text("HOTSPOT AHEAD")
                    .font(DWFont.eyebrow)
                    .foregroundStyle(Color(hex: 0xC2671E))   // darker orange, readable on white
                Text(alert.name)
                    .font(DWFont.headline)
                    .foregroundStyle(Color.dwTextPrimary)
                Text(details)
                    .font(DWFont.caption)
                    .foregroundStyle(Color.dwTextSecondary)
            }
            Spacer(minLength: 0)
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.dwTextSecondary)
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss")
        }
        .dwCard()
        .accessibilityElement(children: .combine)
    }

    private var details: String {
        let count = "\(alert.reactionCount) reaction\(alert.reactionCount == 1 ? "" : "s") here"
        return [count, alert.usualTrigger].compactMap { $0 }.joined(separator: " · ")
    }
}

// MARK: - Calmer way home card

/// Replaces the "use your watch" card after a reaction, like the Figma reroute screen.
struct EscapeCard: View {
    let escape: WalkController.Escape
    let dogName: String

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Image(systemName: "applewatch")
                    .font(.system(size: 26))
                    .foregroundStyle(Color.dwTeal)
                    .frame(width: 56, height: 56)
                    .background(Color.dwTealLight, in: RoundedRectangle(cornerRadius: 14))
                Text(escape.directionsFailed ? "Give \(dogName) some space.\nFollow your watch."
                                             : "A calmer way home.\nFollow your watch.")
                    .font(DWFont.headline)
                    .foregroundStyle(Color.dwTextPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(message)
                .font(DWFont.body)
                .foregroundStyle(Color.dwTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if let guidance = escape.guidance {
                // The same next turn the watch is showing.
                HStack(spacing: 10) {
                    Image(systemName: guidance.symbol)
                        .font(.system(size: 16, weight: .bold))
                        .rotationEffect(.degrees(guidance.rotation))
                        .foregroundStyle(Color.dwTeal)
                        .frame(width: 32, height: 32)
                        .background(Color.dwTealLight, in: Circle())
                    Text(guidance.title)
                        .font(DWFont.body.weight(.semibold))
                        .foregroundStyle(Color.dwTextPrimary)
                    Spacer(minLength: 4)
                    Text(guidance.detail)
                        .font(DWFont.caption)
                        .foregroundStyle(Color.dwTextSecondary)
                        .monospacedDigit()
                }
            }
        }
        .dwCard()
    }

    private var message: String {
        if escape.directionsFailed {
            return "Couldn't get walking directions, so your watch points away from \(escape.placeName)."
        }
        if escape.route == nil { return "Finding a calmer way home…" }
        return "Route adjusted to avoid \(escape.placeName)."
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
    /// The calmer way home after a reaction (drawn on top, with the planned route faded).
    var escapePath: [Coordinate]? = nil

    @State private var position: MapCameraPosition = .automatic

    var body: some View {
        Map(position: $position) {
            MapPolyline(coordinates: route.map(\.clCoordinate))
                .stroke(Color.dwTeal.opacity(escapePath == nil ? 1 : 0.3),
                        style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))

            if let escapePath {
                // White edge under the teal line, like the Figma reroute screen.
                MapPolyline(coordinates: escapePath.map(\.clCoordinate))
                    .stroke(.white, style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round))
                MapPolyline(coordinates: escapePath.map(\.clCoordinate))
                    .stroke(Color.dwTeal, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                // Floats just above the new path, so it doesn't cover it.
                Annotation("", coordinate: Self.labelPoint(on: escapePath).clCoordinate, anchor: .bottom) {
                    Text("Rerouting away from reaction")
                        .font(.system(.footnote, weight: .semibold))
                        .foregroundStyle(Color(hex: 0x1E6F65))   // darker teal, readable on white
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(.white).shadow(color: .black.opacity(0.12), radius: 6, y: 2))
                        .padding(.bottom, 14)
                        .allowsHitTesting(false)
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
        .onChange(of: escapePath?.count) { _, count in
            // Show the whole calmer way home when it appears.
            guard count != nil, let escapePath else { return }
            var region = RouteMap.region(fitting: escapePath + (userLocation.map { [$0] } ?? []))
            region.span.latitudeDelta = max(region.span.latitudeDelta * 2.2, 0.006)
            region.span.longitudeDelta = max(region.span.longitudeDelta * 1.3, 0.004)
            region.center.latitude -= region.span.latitudeDelta * 0.12
            withAnimation(.easeInOut(duration: 0.6)) { position = .region(region) }
        }
    }

    /// Where the "Rerouting away from reaction" label goes: a little way along the new path.
    static func labelPoint(on path: [Coordinate]) -> Coordinate {
        let route = EscapeRoute(path: path, maneuvers: [])
        return Geo.point(atAlong: min(120, route.length / 2), in: route)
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
