//
//  EscapeRoute.swift
//  DogWalker
//
//  Generated with Claude Code (Anthropic's AI coding assistant).
//
//  "A calmer way home" after Luna reacts. Uses Apple Maps walking directions
//  (MKDirections) to find a path that:
//    1. leads away from where the reaction happened (not onward in the
//       direction we were walking, where the trigger probably is, and not
//       back past the reaction spot later),
//    2. never leads toward a known active hotspot (it may not get any closer
//       to one than the walker already is, and stays well clear of the rest),
//       unless every way Apple Maps offers does; a hotspot right by home is
//       ignored, since there's no way home without passing it,
//    3. then heads home.
//  It tries walking straight home plus a few detours through nearby street
//  corners, and keeps the best one. While walking it, `guidance(at:)` gives the
//  next turn ("Turn right on 43rd St", "in 80 ft") for the watch's big arrow.
//  If no directions can be found, `fallbackGuidance` gives an arrow pointing
//  away from the reaction spot instead.
//  The same planner also finds the way back onto the rest of the planned walk
//  when the walker picks "Keep walking" after a reaction (Arrival.rejoin).
//

import Foundation
import MapKit
import os

nonisolated private let log = Logger(subsystem: "com.juliazhuo.DogWalker", category: "escape")

struct EscapeRoute {
    /// One turn along the way, `along` meters from the start of the path.
    struct Maneuver {
        let along: Double
        let symbol: String   // SF Symbol for the arrow
        let title: String    // "Turn right on 43rd St"
    }

    /// The street-by-street path, from where the walker is to home.
    let path: [Coordinate]
    /// Meters from the start of the path to each point.
    let cumulative: [Double]
    /// Real turns only (going straight isn't listed), ending with "Arrive home".
    let maneuvers: [Maneuver]

    var length: Double { cumulative.last ?? 0 }

    init(path: [Coordinate], maneuvers: [Maneuver]) {
        self.path = path
        var total = 0.0
        var cumulative = [0.0]
        for i in path.indices.dropFirst() {
            total += Geo.meters(path[i - 1], path[i])
            cumulative.append(total)
        }
        self.cumulative = cumulative
        self.maneuvers = maneuvers
    }

    /// Planned routes supply a polyline without turn instructions. Sample either side
    /// of each corner so closely spaced GPS vertices don't create duplicate cues.
    init(plannedPath path: [Coordinate]) {
        let line = EscapeRoute(path: path, maneuvers: [])
        var turns: [Maneuver] = []
        for along in line.cumulative where along >= 10 && along <= line.length - 10 {
            let corner = Geo.point(atAlong: along, in: line)
            let before = Geo.point(atAlong: along - 10, in: line)
            let after = Geo.point(atAlong: along + 10, in: line)
            let angle = Geo.signedTurn(from: Geo.bearing(from: before, to: corner),
                                       to: Geo.bearing(from: corner, to: after))
            guard abs(angle) >= 40 else { continue }
            let cue = Geo.walkingCue(turn: angle, detail: "")
            if let last = turns.last, last.symbol == cue.symbol, along - last.along < 16 { continue }
            turns.append(Maneuver(along: along, symbol: cue.symbol, title: cue.title))
        }
        turns.append(Maneuver(along: line.length, symbol: "flag.checkered", title: "End of route"))
        self.init(path: path, maneuvers: turns)
    }

    // MARK: Following the route

    /// Where the walker is along the path (meters from the start) and how far off it they are.
    /// `after` is the last known progress, so a path that doubles back can't make progress jump backward.
    func progress(at location: Coordinate, after previous: Double) -> (along: Double, offBy: Double) {
        var best: (along: Double, offBy: Double) = (previous, .infinity)
        for i in path.indices.dropFirst() where cumulative[i] >= previous - 30 {
            let (t, distance) = Geo.project(location, ontoSegmentFrom: path[i - 1], to: path[i])
            if distance < best.offBy {
                best = (cumulative[i - 1] + t * (cumulative[i] - cumulative[i - 1]), distance)
            }
        }
        return best
    }

    /// The next turn for the watch, from how far along the path the walker is.
    func guidance(atAlong along: Double) -> Guidance {
        // A turn we're standing at still counts for a few meters, so "now" gets shown.
        guard let index = maneuvers.firstIndex(where: { $0.along > along - 5 }) ?? maneuvers.indices.last else {
            return Guidance(symbol: "arrow.up", title: "Follow the path", detail: "")
        }
        let next = maneuvers[index]
        let distance = Geo.distanceText(meters: next.along - along)
        if next.along - along > 22 {
            return Guidance(symbol: "arrow.up", title: "Go straight", detail: "",
                            nextStep: "\(next.title) \(distance)")
        }
        let following = maneuvers.indices.contains(index + 1) ? maneuvers[index + 1].title : nil
        return Guidance(symbol: next.symbol, title: next.title, detail: distance, nextStep: following)
    }

    /// The rest of the path from `along` meters on (starting exactly there).
    func path(after along: Double) -> [Coordinate] {
        guard !path.isEmpty else { return [] }
        return [Geo.point(atAlong: along, in: self)] + zip(path, cumulative).filter { $0.1 > along }.map(\.0)
    }

    // MARK: Fallback: an arrow pointing away from the reaction

    /// Used when Apple Maps can't give directions: point away from the reaction spot.
    /// The arrow is turned relative to the direction the walker is heading (if known).
    static func fallbackGuidance(at location: Coordinate, reaction: Coordinate, heading: Double?) -> Guidance {
        let distance = Geo.meters(reaction, location)
        let away: Double? = distance > 15 ? Geo.bearing(from: reaction, to: location)
                                          : heading.map { ($0 + 180).truncatingRemainder(dividingBy: 360) }
        guard let away else {
            return Guidance(symbol: "arrow.uturn.down", title: "Calmly turn around", detail: "away from the reaction")
        }
        guard let heading else {
            return Guidance(symbol: "location", title: "Move away from the trigger", detail: "")
        }
        return Geo.walkingCue(turn: Geo.signedTurn(from: heading, to: away),
                              detail: distance > 15 ? "\(Geo.distanceText(meters: distance, prefix: "")) from the reaction"
                                                    : "away from the reaction")
    }
}

// MARK: - Planning

enum EscapePlanner {
    /// The escape path stays at least this far from every active hotspot, unless the
    /// walker already starts closer (then it may only move away from that hotspot).
    static let hotspotClearance = 250.0
    /// A smaller clearance for "Keep walking": the planned route itself runs within a few
    /// blocks of hotspots, so 250 m would rule out every way back onto it.
    static let rejoinClearance = 120.0
    /// Hotspots this close to where a path ends are ignored (you can't get home without passing them).
    static let destinationGrace = 150.0

    /// Where an escape path ends.
    enum Arrival {
        case home     // the calmer way home
        case rejoin   // back onto the rest of the planned walk ("Keep walking")

        var symbol: String { self == .home ? "house.fill" : "arrow.triangle.merge" }
        var title: String { self == .home ? "Arrive home" : "Rejoin your route" }
    }

    /// A place the path may end, plus a cost added to its score (e.g. how much of the
    /// planned walk joining there would skip).
    struct Destination {
        let point: Coordinate
        var extraCost: Double = 0
    }

    /// Finds a calmer way home, or nil if Apple Maps can't give walking directions.
    /// - Parameters:
    ///   - start: where the walker is now
    ///   - reaction: where the reaction happened
    ///   - heading: compass direction the walker was going (degrees), if known
    ///   - home: where the walk started
    ///   - hotspots: places to stay away from
    static func plan(from start: Coordinate, reaction: Coordinate, heading: Double?,
                     home: Coordinate, hotspots: [Coordinate]) async -> EscapeRoute? {
        await plan(from: start, reaction: reaction, heading: heading, destinations: [Destination(point: home)],
                   hotspots: hotspots, clearance: hotspotClearance, detoursPerDestination: 3, arrival: .home)?.route
    }

    /// Finds the best calm path to any of `destinations` (see the other `plan`), and which one it reached.
    static func plan(from start: Coordinate, reaction: Coordinate, heading: Double?,
                     destinations: [Destination], hotspots: [Coordinate], clearance: Double,
                     detoursPerDestination: Int, arrival: Arrival) async -> (route: EscapeRoute, destination: Int)? {
        // Detour corners: a block or a few away, not ahead of us, not near a hotspot.
        let corners = SampleData.allCorners.map(\.coordinate).filter { corner in
            let distance = Geo.meters(reaction, corner)
            guard distance >= 150, distance <= 500 else { return false }
            guard !leadsTowardHotspot([start, corner], hotspots: hotspots, clearance: clearance) else { return false }
            if let heading, abs(Geo.signedTurn(from: heading, to: Geo.bearing(from: reaction, to: corner))) < 60 {
                return false   // straight ahead, toward where the trigger probably is
            }
            return true
        }
        // (Kept to a few options: Apple Maps limits how many directions an app can ask for per minute.)
        var candidates: [(destination: Int, via: Coordinate?)] = []
        for (index, destination) in destinations.enumerated() {
            let end = destination.point
            let detours = corners
                .filter { Geo.meters($0, end) >= 60 }
                .sorted { Geo.meters(reaction, $0) + Geo.meters($0, end) < Geo.meters(reaction, $1) + Geo.meters($1, end) }
                .prefix(detoursPerDestination)
            candidates.append((index, nil))
            candidates += detours.map { (index, Optional($0)) }
        }

        // Ask Apple Maps for every option at once.
        let options = await withTaskGroup(of: (Int, Coordinate?, [MKRoute]?).self) { group in
            for candidate in candidates {
                let end = destinations[candidate.destination].point
                group.addTask {
                    if let via = candidate.via {
                        guard let first = await walkingRoute(from: start, to: via),
                              let second = await walkingRoute(from: via, to: end) else { return (candidate.destination, via, nil) }
                        return (candidate.destination, via, [first, second])
                    }
                    return (candidate.destination, nil, await walkingRoute(from: start, to: end).map { [$0] })
                }
            }
            var results: [(destination: Int, via: Coordinate?, legs: [MKRoute])] = []
            for await (destination, via, legs) in group {
                if let legs { results.append((destination, via, legs)) }
            }
            return results
        }

        var best: (route: EscapeRoute, destination: Int, score: Double)?
        for option in options {
            let route = build(from: option.legs, heading: heading, arrival: arrival)
            let via = option.via.map { SampleData.placeName(near: $0) } ?? "direct"
            var score = self.score(route, reaction: reaction, heading: heading) + destinations[option.destination].extraCost
            // A hotspot right next to where the path ends (e.g. at home) can't be avoided, so it
            // doesn't count. A way that leads toward any other hotspot is only used if every
            // way does (so there are always directions when Apple Maps gives any).
            let end = destinations[option.destination].point
            let avoid = hotspots.filter { Geo.meters($0, end) > destinationGrace }
            if leadsTowardHotspot(route.path, hotspots: avoid, clearance: clearance) {
                log.info("Escape option \(option.destination) via \(via, privacy: .public) leads toward a hotspot")
                score += 5000
            }
            log.info("Escape option \(option.destination) via \(via, privacy: .public): \(Int(route.length)) m, score \(Int(score))")
            if best == nil || score < best!.score { best = (route, option.destination, score) }
        }
        if let best {
            log.info("Escape route (\(arrival.title, privacy: .public)): \(Int(best.route.length)) m, turns: \(best.route.maneuvers.map(\.title).joined(separator: " → "), privacy: .public)")
        } else {
            log.error("No walking directions for \(arrival.title, privacy: .public)")
        }
        return best.map { ($0.route, $0.destination) }
    }

    /// True if walking `path` would bring the walker toward an active hotspot: closer than
    /// `hotspotClearance` to one, or (if they already start that close) any closer than they are now.
    static func leadsTowardHotspot(_ path: [Coordinate], hotspots: [Coordinate],
                                   clearance: Double = hotspotClearance) -> Bool {
        guard let start = path.first else { return false }
        return hotspots.contains { hotspot in
            let now = Geo.meters(start, hotspot)
            // A little slack for GPS and street corners, but never back past a hotspot we're at.
            let limit = min(clearance, max(now - 20, now * 0.6))
            return densified(path).contains { Geo.meters($0, hotspot) < limit }
        }
    }

    /// The path with extra points every ~10 m, so long straight stretches can't skip past a hotspot.
    private static func densified(_ path: [Coordinate]) -> [Coordinate] {
        guard path.count > 1 else { return path }
        var points: [Coordinate] = [path[0]]
        for i in path.indices.dropFirst() {
            let steps = max(1, Int(Geo.meters(path[i - 1], path[i]) / 10))
            for step in 1...steps {
                let t = Double(step) / Double(steps)
                points.append(Coordinate(latitude: path[i - 1].latitude + (path[i].latitude - path[i - 1].latitude) * t,
                                         longitude: path[i - 1].longitude + (path[i].longitude - path[i - 1].longitude) * t))
            }
        }
        return points
    }

    /// Shorter is better; leading toward the trigger or back past the reaction is worse.
    private static func score(_ route: EscapeRoute, reaction: Coordinate, heading: Double?) -> Double {
        var score = route.length
        // Coming back past the reaction spot later on.
        let muchLater = zip(route.path, route.cumulative).filter { $0.1 > 120 }.map(\.0)
        if muchLater.closestDistance(to: reaction) < 60 { score += 800 }
        // Heading on in the direction we were walking (toward the trigger).
        if let heading, route.path.count > 1 {
            let firstLeg = Geo.bearing(from: route.path[0], to: Geo.point(atAlong: 20, in: route))
            if abs(Geo.signedTurn(from: heading, to: firstLeg)) < 45 { score += 500 }
        }
        return score
    }

    static func walkingRoute(from a: Coordinate, to b: Coordinate) async -> MKRoute? {
        let request = MKDirections.Request()
        request.source = MKMapItem(location: a.clLocation, address: nil)
        request.destination = MKMapItem(location: b.clLocation, address: nil)
        request.transportType = .walking
        do {
            return try await MKDirections(request: request).calculate().routes.first
        } catch {
            log.error("Walking directions failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    /// Joins the legs into one path and turns Apple's steps into arrow-sized turns.
    private static func build(from legs: [MKRoute], heading: Double?, arrival: Arrival) -> EscapeRoute {
        // Each Apple step is "walk this stretch, then do this" ("Take a right onto S 43rd St"),
        // so its instruction belongs at the END of its stretch.
        var path: [Coordinate] = []
        var stepEnds: [(index: Int, street: String?)] = []
        for leg in legs {
            for step in leg.steps {
                for point in step.polyline.coordinates {
                    // Skip repeated points so every bit of the path has a direction.
                    if path.last.map({ Geo.meters($0, point) >= 0.5 }) ?? true { path.append(point) }
                }
                if !path.isEmpty { stepEnds.append((path.count - 1, street(in: step.instructions))) }
            }
        }
        let draft = EscapeRoute(path: path, maneuvers: [])

        var maneuvers: [EscapeRoute.Maneuver] = []
        var currentStreet: String?   // the last street Apple named
        for end in stepEnds {
            let along = draft.cumulative[end.index]
            let street = end.street   // nil for footpaths and unnamed steps
            let alreadyOnIt = street != nil && street == currentStreet
            defer { if let street { currentStreet = street } }
            // Small jogs right before the end are covered by "Arrive home" / "Rejoin your route".
            guard along < draft.length - 45 || along < 1 else { continue }
            let outgoing = Geo.bearing(from: Geo.point(atAlong: along, in: draft),
                                       to: Geo.point(atAlong: along + 12, in: draft))
            let incoming: Double?
            if along < 1 {
                incoming = heading   // the very first step: compare with the way we were walking
            } else {
                incoming = Geo.bearing(from: Geo.point(atAlong: along - 12, in: draft),
                                       to: Geo.point(atAlong: along, in: draft))
            }
            if along < 1, incoming == nil {
                // Don't know which way we were facing: say which way to head.
                maneuvers.append(.init(along: 0, symbol: "arrow.up",
                                       title: "Follow the path" + (street.map { " on \($0)" } ?? "")))
                continue
            }
            guard let incoming else { continue }
            let turn = Geo.signedTurn(from: incoming, to: outgoing)
            let onStreet = alreadyOnIt ? "" : street.map { " on \($0)" } ?? ""
            switch abs(turn) {
            case ..<30:
                continue   // going straight isn't a turn
            case ..<60 where alreadyOnIt:
                continue   // a bend in the street we're already on
            case ..<60:
                maneuvers.append(.init(along: along, symbol: turn > 0 ? "arrow.up.right" : "arrow.up.left",
                                       title: "Bear \(turn > 0 ? "right" : "left")\(onStreet)"))
            case ..<150:
                maneuvers.append(.init(along: along, symbol: turn > 0 ? "arrow.right" : "arrow.left",
                                       title: "Turn \(turn > 0 ? "right" : "left")\(onStreet)"))
            default:
                maneuvers.append(.init(along: along, symbol: "arrow.uturn.down", title: "Turn around"))
            }
        }
        // Two steps at the same corner: keep the later one (it names the street we turn onto).
        maneuvers = maneuvers.reduce(into: []) { result, maneuver in
            if let last = result.last, maneuver.along - last.along < 8 { result.removeLast() }
            result.append(maneuver)
        }
        maneuvers.append(.init(along: draft.length, symbol: arrival.symbol, title: arrival.title))
        return EscapeRoute(path: path, maneuvers: maneuvers)
    }

    /// The street name in an Apple Maps instruction, shortened the way people say it:
    /// "Take a right onto S 43rd St" → "43rd St". Nil for paths and unnamed steps.
    static func street(in instruction: String) -> String? {
        for marker in [" onto ", " on "] {
            guard let range = instruction.range(of: marker, options: .backwards) else { continue }
            var name = String(instruction[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
            for prefix in ["S ", "N ", "E ", "W "] where name.hasPrefix(prefix) {
                name.removeFirst(prefix.count)
            }
            if name.isEmpty || name.lowercased().hasPrefix("the ") || name.lowercased().contains("path")
                || name.lowercased().contains("route") || name.lowercased().contains("your ") { return nil }
            return name
        }
        return nil
    }
}

// MARK: - Geometry

enum Geo {
    static func meters(_ a: Coordinate, _ b: Coordinate) -> Double {
        a.clLocation.distance(from: b.clLocation)
    }

    /// Compass direction from a to b, 0–360 degrees (0 = north, 90 = east).
    static func bearing(from a: Coordinate, to b: Coordinate) -> Double {
        let lat1 = a.latitude * .pi / 180, lat2 = b.latitude * .pi / 180
        let dLon = (b.longitude - a.longitude) * .pi / 180
        let y = sin(dLon) * cos(lat2)
        let x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(dLon)
        let degrees = atan2(y, x) * 180 / .pi
        return (degrees + 360).truncatingRemainder(dividingBy: 360)
    }

    /// How far to turn from one direction to another: -180...180, positive = right.
    static func signedTurn(from a: Double, to b: Double) -> Double {
        var turn = (b - a).truncatingRemainder(dividingBy: 360)
        if turn > 180 { turn -= 360 }
        if turn < -180 { turn += 360 }
        return turn
    }

    static func walkingCue(turn: Double, detail: String) -> Guidance {
        switch abs(turn) {
        case ..<30: return Guidance(symbol: "arrow.up", title: "Go straight", detail: detail)
        case 150...: return Guidance(symbol: "arrow.uturn.down", title: "Turn around", detail: detail)
        default:
            return Guidance(symbol: turn > 0 ? "arrow.right" : "arrow.left",
                            title: turn > 0 ? "Turn right" : "Turn left", detail: detail)
        }
    }

    static func compassName(_ bearing: Double) -> String {
        let names = ["north", "northeast", "east", "southeast", "south", "southwest", "west", "northwest"]
        return names[Int((bearing / 45).rounded()) % 8]
    }

    /// Where the closest point of segment a→b is (0...1 along it) and how far away it is, in meters.
    static func project(_ p: Coordinate, ontoSegmentFrom a: Coordinate, to b: Coordinate) -> (t: Double, meters: Double) {
        let metersPerDegreeLat = 111_320.0
        let metersPerDegreeLon = 111_320.0 * cos(p.latitude * .pi / 180)
        let ax = (a.longitude - p.longitude) * metersPerDegreeLon, ay = (a.latitude - p.latitude) * metersPerDegreeLat
        let bx = (b.longitude - p.longitude) * metersPerDegreeLon, by = (b.latitude - p.latitude) * metersPerDegreeLat
        let dx = bx - ax, dy = by - ay
        let lengthSquared = dx * dx + dy * dy
        let t = lengthSquared == 0 ? 0 : max(0, min(1, -(ax * dx + ay * dy) / lengthSquared))
        let cx = ax + t * dx, cy = ay + t * dy
        return (t, (cx * cx + cy * cy).squareRoot())
    }

    /// The point `along` meters from the start of the route.
    static func point(atAlong along: Double, in route: EscapeRoute) -> Coordinate {
        let path = route.path, cumulative = route.cumulative
        guard let first = path.first else { return Coordinate(latitude: 0, longitude: 0) }
        if along <= 0 { return first }
        for i in path.indices.dropFirst() where cumulative[i] >= along {
            let leg = cumulative[i] - cumulative[i - 1]
            let t = leg > 0 ? (along - cumulative[i - 1]) / leg : 0
            return Coordinate(latitude: path[i - 1].latitude + (path[i].latitude - path[i - 1].latitude) * t,
                              longitude: path[i - 1].longitude + (path[i].longitude - path[i - 1].longitude) * t)
        }
        return path.last!
    }

    /// "in 80 ft", "in 0.2 mi", or "now" for a turn right here.
    static func distanceText(meters: Double, prefix: String = "in ") -> String {
        if meters < 8 { return prefix.isEmpty ? "0 ft" : "now" }
        let feet = meters * 3.28084
        if feet < 528 {   // under 0.1 mi: feet, rounded to 10
            return "\(prefix)\(max(10, Int((feet / 10).rounded()) * 10)) ft"
        }
        return prefix + String(format: "%.1f mi", meters / 1609.344)
    }
}

extension MKPolyline {
    var coordinates: [Coordinate] {
        var points = [CLLocationCoordinate2D](repeating: .init(), count: pointCount)
        getCoordinates(&points, range: NSRange(location: 0, length: pointCount))
        return points.map { Coordinate(latitude: $0.latitude, longitude: $0.longitude) }
    }
}
