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
//  After a reaction, the calmer way home is drawn on the map (zoomed to show all
//  of it), a "Rerouting away from reaction" label sits above the bottom card
//  (off the map, so it never covers the path or the dot), and the bottom card
//  becomes "A calmer way home. Follow your watch."
//  Right after Reacted, the same "Keep walking / Head home" choice as the watch
//  shows here (Keep walking after 10 seconds), with the arrow pointing away from
//  the reaction; Keep walking draws the way back onto the rest of the route.
//  When the calmer way home reaches home, a "You're home" card with End walk
//  replaces the bottom card.
//

import SwiftUI
import SwiftData
import MapKit

struct WalkView: View {
    @Environment(WalkController.self) private var walkController
    @Query private var profiles: [DogProfile]
    @Query private var hotspots: [Hotspot]
    @Query private var allReactions: [Reaction]

    @State private var followsWalker = true

    private var dogName: String { profiles.first?.name ?? "your dog" }

    var body: some View {
        ZStack {
            WalkMap(followsWalker: $followsWalker, route: walkController.route.path,
                    plannedPath: walkController.plannedPath,
                    hotspots: HotspotRules.active(hotspots, reactions: allReactions),
                    userLocation: walkController.currentLocation, facingDirection: walkController.facingDirection,
                    reactions: walkController.reactions,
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
                if !followsWalker {
                    HStack {
                        Spacer()
                        Button {
                            followsWalker = true
                        } label: {
                            Label("Recenter", systemImage: "location.fill")
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 14)
                                .frame(minHeight: 44)
                                .background(.regularMaterial, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Resumes the close-up map facing your direction")
                    }
                    .padding(.bottom, 8)
                }
                if walkController.arrivedHome {
                    ArrivedHomeCard(dogName: dogName, onEnd: walkController.end)
                        .transition(.opacity)
                } else {
                    if walkController.askingNextStep != nil {
                        NextStepCard(dogName: dogName, deadline: walkController.nextStepDeadline,
                                     guidance: walkController.escape?.guidance) { walkController.chooseNextStep($0) }
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    } else if let escape = walkController.escape {
                        VStack(alignment: .leading, spacing: 10) {
                            if escape.route != nil {
                                ReroutingLabel(arrival: escape.arrival)
                            }
                            EscapeCard(escape: escape, dogName: dogName)
                        }
                        .transition(.opacity)
                    } else {
                        watchCard
                    }
                    endButton
                        .padding(.top, 16)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 12)
            .animation(.easeInOut(duration: 0.3), value: walkController.hotspotWarning?.name)
            .animation(.easeInOut(duration: 0.3), value: walkController.escape == nil)
            .animation(.easeInOut(duration: 0.3), value: walkController.askingNextStep)
            .animation(.easeInOut(duration: 0.3), value: walkController.arrivedHome)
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
                if walkController.isDemo {
                    Spacer()
                    Text("DEMO \(Int(DemoWalker.speedMultiplier))x")
                        .font(DWFont.eyebrow)
                        .foregroundStyle(Color(hex: 0x1E6F65))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.dwTealLight, in: Capsule())
                }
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
        let count = alert.reactionCount == 0 ? "A place you marked to avoid"
            : "\(alert.reactionCount) reaction\(alert.reactionCount == 1 ? "" : "s") here"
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
                     : escape.arrival == .rejoin ? "Back to your walk.\nFollow your watch."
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
            return "Couldn't get walking directions, so your watch points away from \(escape.avoidName)."
        }
        if escape.arrival == .rejoin {
            if escape.route == nil { return "Finding a way back onto your route…" }
            return "Rejoining your route, away from \(escape.avoidName) and hotspots."
        }
        if escape.route == nil { return "Finding a calmer way home…" }
        return "Route adjusted to avoid \(escape.avoidName)."
    }
}

/// "Keep walking or Head home?" right after Reacted (the watch asks the same; whichever
/// is answered first wins, and Keep walking is picked after 10 seconds). Shows the
/// "move away" arrow while waiting.
struct NextStepCard: View {
    let dogName: String
    let deadline: Date?
    let guidance: Guidance?
    let onChoose: (NextStep) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("\(dogName.uppercased()) REACTED")
                        .font(DWFont.eyebrow)
                        .foregroundStyle(Color(hex: 0xC2671E))
                    Spacer()
                    if let deadline {
                        TimelineView(.periodic(from: .now, by: 1)) { context in
                            Text("Keep walking in \(max(0, Int(deadline.timeIntervalSince(context.date).rounded(.up)))) s")
                                .font(DWFont.caption)
                                .foregroundStyle(Color.dwTextSecondary)
                                .monospacedDigit()
                        }
                    }
                }
                Text("Keep walking or head home?")
                    .font(DWFont.headline)
                    .foregroundStyle(Color.dwTextPrimary)
                Text("Either way, you'll first move away from the trigger.")
                    .font(DWFont.caption)
                    .foregroundStyle(Color.dwTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let guidance {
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
                        .lineLimit(1)
                }
            }
            HStack(spacing: 10) {
                Button { onChoose(.keepWalking) } label: {
                    Label("Keep walking", systemImage: "arrow.triangle.merge")
                        .font(DWFont.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(Color.dwTeal, in: Capsule())
                }
                Button { onChoose(.headHome) } label: {
                    Label("Head home", systemImage: "house.fill")
                        .font(DWFont.headline)
                        .foregroundStyle(Color.dwTeal)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(Color.dwTealLight, in: Capsule())
                }
            }
            .buttonStyle(.plain)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
        .dwCard()
    }
}

/// "You're home": shown when the calmer way home reaches home, instead of the walk carrying on.
struct ArrivedHomeCard: View {
    let dogName: String
    let onEnd: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                Image(systemName: "house.fill")
                    .font(.system(size: 24))
                    .foregroundStyle(Color.dwTeal)
                    .frame(width: 56, height: 56)
                    .background(Color.dwTealLight, in: RoundedRectangle(cornerRadius: 14))
                VStack(alignment: .leading, spacing: 4) {
                    Text("You're home")
                        .font(DWFont.title)
                        .foregroundStyle(Color.dwTextPrimary)
                    Text("Nice job staying calm with \(dogName).")
                        .font(DWFont.body)
                        .foregroundStyle(Color.dwTextSecondary)
                }
            }
            Button("End walk", action: onEnd)
                .buttonStyle(.dwPrimary)
        }
        .dwCard()
    }
}

/// "Rerouting away from reaction" (or "Rejoining your route"), shown just above the bottom card.
struct ReroutingLabel: View {
    var arrival: EscapePlanner.Arrival = .home

    var body: some View {
        Label(arrival == .rejoin ? "Rejoining your route" : "Rerouting away from reaction",
              systemImage: "arrow.triangle.turn.up.right.diamond.fill")
            .font(.system(.footnote, weight: .semibold))
            .foregroundStyle(Color(hex: 0x1E6F65))   // darker teal, readable on white
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Capsule().fill(.white).shadow(color: .black.opacity(0.12), radius: 6, y: 2))
            .allowsHitTesting(false)
    }
}

// MARK: - Map

/// Full-screen walk map: teal suggested route, orange hotspot circles, the phone's
/// location (blue dot), and a dot for each reaction (bright orange) or close call (amber) on this walk.
struct WalkMap: View {
    @Binding var followsWalker: Bool
    let route: [Coordinate]
    /// The path still planned (differs from `route` after "Keep walking": the way back plus the rest).
    var plannedPath: [Coordinate]? = nil
    let hotspots: [Hotspot]
    let userLocation: Coordinate?
    let facingDirection: Double?
    let reactions: [Reaction]
    /// The calmer way home after a reaction (drawn on top, with the planned route faded).
    var escapePath: [Coordinate]? = nil
    @State private var position: MapCameraPosition = .automatic

    private var isRerouted: Bool {
        guard let plannedPath, !plannedPath.isEmpty else { return false }
        return plannedPath != route
    }
    @State private var mapHeading = 0.0
    @State private var followsHeading = false

    var body: some View {
        Map(position: $position) {
            MapPolyline(coordinates: route.map(\.clCoordinate))
                .stroke(Color.dwTeal.opacity(escapePath == nil && !isRerouted ? 1 : 0.3),
                        style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))

            if isRerouted, let plannedPath {
                MapPolyline(coordinates: plannedPath.map(\.clCoordinate))
                    .stroke(Color.dwTeal, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
            }

            if let escapePath {
                // White edge under the teal line, like the Figma reroute screen.
                MapPolyline(coordinates: escapePath.map(\.clCoordinate))
                    .stroke(.white, style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round))
                MapPolyline(coordinates: escapePath.map(\.clCoordinate))
                    .stroke(Color.dwTeal, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
            }

            ForEach(hotspots) { spot in
                Annotation(spot.name, coordinate: spot.location.clCoordinate) {
                    HotspotPin(spot: spot)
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
                        Image(systemName: "location.north.fill")
                            .font(.system(size: 25, weight: .bold))
                            .foregroundStyle(.blue)
                            .shadow(color: .white, radius: 1)
                            .rotationEffect(.degrees((facingDirection ?? mapHeading) - mapHeading))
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
        .onMapCameraChange(frequency: .continuous) { context in
            mapHeading = context.camera.heading
        }
        .onChange(of: position.positionedByUser) { _, userMoved in
            if userMoved { followsWalker = false }
        }
        .onChange(of: userLocation, initial: true) { _, _ in updateFollowCamera() }
        .onChange(of: facingDirection) { _, _ in updateFollowCamera() }
        .onChange(of: followsWalker) { _, following in
            if following {
                followsHeading = true
                updateFollowCamera(recenter: true)
            }
        }
    }

    private func updateFollowCamera(recenter: Bool = false) {
        guard followsWalker, recenter || !position.positionedByUser,
              let center = userLocation ?? route.first else { return }
        position = .camera(MapCamera(centerCoordinate: center.clCoordinate, distance: 320,
                                     heading: followsHeading ? (facingDirection ?? mapHeading) : 0, pitch: 0))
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
        let reacted = kind == .reacted
        let shape = reacted ? AnyShape(Circle()) : AnyShape(RoundedRectangle(cornerRadius: size * 0.12))
        let side = reacted ? size : size * 0.78
        ZStack {
            shape.fill(Color(hex: reacted ? 0xD94B41 : 0xF4CB32))
                .overlay(shape.stroke(.white, lineWidth: max(1, size * 0.08)))
                .frame(width: side, height: side)
                .rotationEffect(.degrees(reacted ? 0 : 45))
            if reacted {
                Image(systemName: "exclamationmark")
                    .font(.system(size: size * 0.6, weight: .heavy))
                    .foregroundStyle(.white)
            } else {
                Circle().fill(.black.opacity(0.8)).frame(width: size * 0.24, height: size * 0.24)
            }
        }
            .frame(width: size, height: size)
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
