//
//  RouteSuggester.swift
//  DogWalker
//
//  Generated with Claude Code (Anthropic's AI coding assistant).
//
//  "Today's suggested walk" on Home: a real recommendation instead of a fixed route.
//
//  1. Candidates: a few walking loops around home (45th & Baltimore). Each is made
//     from Apple Maps walking directions (MKDirections): home → A → B → home, with
//     A and B placed so the loop is about as long as Luna's usual walk, heading off
//     in eight different directions. Out-and-back spurs (walking down a street and
//     straight back) are cut off, and loops that still double back on the same
//     street for more than a short stretch are dropped. They're made once and saved on the phone (they
//     only change if her usual walk length changes), so re-scoring them is instant
//     and needs no internet. If Apple Maps can't give directions, the saved loops
//     (Clark Park Loop, Baltimore Ave Loop) are scored instead.
//
//  2. Score (lower is better), worked out again whenever hotspots or reactions change:
//     - passing an active hotspot: "Consistently difficult" counts 40 points,
//       "Temporarily stressful" 15, faded ones 0 (full points within 40 m of the
//       route, fading to nothing at 150 m),
//     - reactions within 40 m of the route in the last 30 days, weighted by how
//       common that trigger is among Luna's top triggers (from setup). Reactions
//       marked "Just this once", and ones on a walk still going on, don't count,
//       so a single one-off reaction never changes the suggestion,
//     - how far the loop's length is from her usual walk (median of recent walks).
//
//  3. The best one shows on Home with a short reason ("Skips the stretch of Baltimore Ave where
//     dogs usually are"); the next 2–3 are alternatives to choose from.
//

import Foundation
import MapKit
import SwiftData
import Observation
import os

nonisolated private let log = Logger(subsystem: "com.juliazhuo.DogWalker", category: "routes")

/// A loop made from Apple Maps directions (saved on the phone between launches).
nonisolated struct RouteCandidate: Codable, Sendable {
    let name: String
    let path: [Coordinate]
}

@Observable
final class RouteSuggester {

    struct Suggestion: Identifiable {
        var id: String { plan.name }
        let plan: SampleData.RoutePlan
        let score: Double
        /// Active hotspots the route stays more than 100 m from, and ones it comes closer to.
        let avoidedHotspots: Int
        let passedHotspots: Int
        /// One short line on why: "Skips the stretch of Baltimore Ave where dogs usually are".
        let reason: String
        /// True if this is a saved loop (Apple Maps directions weren't available).
        let isSaved: Bool
    }

    /// Best first: the suggestion, then up to 3 alternatives.
    private(set) var suggestions: [Suggestion] = []
    /// True while the loops are being made from Apple Maps directions.
    private(set) var isFinding = false
    /// The alternative picked on Home (nil = the best one).
    private(set) var chosenID: String?

    /// What Home shows and "Start walk" starts.
    var chosen: Suggestion? { suggestions.first { $0.id == chosenID } ?? suggestions.first }
    var isBestChosen: Bool { chosen?.id == suggestions.first?.id }

    func choose(_ suggestion: Suggestion) {
        chosenID = suggestion.id == suggestions.first?.id ? nil : suggestion.id
    }

    // MARK: Settings

    /// A route "avoids" a hotspot if it never comes within this many meters (same as the Home chip).
    static let avoidDistance = 100.0
    static let consistentlyDifficultPoints = 40.0
    static let temporarilyStressfulPoints = 15.0
    static let fullPointsWithin = 40.0
    static let noPointsBeyond = 150.0
    /// A reaction counts against a route if it happened within this many meters of it.
    static let reactionDistance = 40.0
    static let reactionPoints = 4.0
    static let recentDays = 30.0
    /// Points for being 100% longer or shorter than the usual walk.
    static let lengthPoints = 25.0
    /// Compass directions the candidate loops head off in.
    static let directions: [Double] = [0, 45, 90, 135, 180, 225, 270, 315]
    /// A loop is dropped if more than this share of it runs over a street it already used.
    static let maxDoubledBack = 0.12
    /// If Apple Maps directions fail, these are scored instead.
    static let savedLoops = [SampleData.clarkParkLoop, SampleData.baltimoreAveLoop]

    // MARK: State

    @ObservationIgnored private let context: ModelContext
    @ObservationIgnored private var candidates: [RouteCandidate] = []
    @ObservationIgnored private var candidatesKey: String?
    @ObservationIgnored private var lastAttempt = Date.distantPast
    private static let cacheKey = "routeCandidates.v2"

    init(context: ModelContext) {
        self.context = context
    }

    // MARK: - Recalculating

    /// Re-scores the loops from the saved data (and makes the loops first if needed).
    @ObservationIgnored private var currentOrigin: Coordinate?

    func refresh(origin: Coordinate?) {
        currentOrigin = origin
        guard let home = origin else {
            candidatesKey = nil
            candidates = []
            rescore(gatherInputs())
            isFinding = false
            return
        }
        let inputs = gatherInputs()
        // Loops are made for the usual length rounded to a quarter mile, so one walk
        // a bit longer or shorter than usual doesn't throw them away.
        let target = max(0.5, (inputs.usualMiles * 4).rounded() / 4)
        let key = String(format: "%.5f,%.5f,%.2f", home.latitude, home.longitude, target)
        if candidatesKey != key {
            candidatesKey = key
            lastAttempt = .distantPast
            isFinding = false
            candidates = Self.loadCache(key: key) ?? []
        }
        if candidates.isEmpty, !isFinding, Date.now.timeIntervalSince(lastAttempt) > 60 {
            makeLoops(key: key, home: home, targetMiles: target)
        }
        rescore(inputs)
    }

    /// What the scores are made from, read from the saved data.
    struct Inputs {
        var hotspots: [(name: String, location: Coordinate, points: Double)]
        var reactions: [(location: Coordinate, trigger: Trigger, placeName: String)]
        var triggerWeights: [Trigger: Double]
        var usualMiles: Double
        var dogName: String
    }

    private func gatherInputs(now: Date = .now) -> Inputs {
        let hotspots = (try? context.fetch(FetchDescriptor<Hotspot>())) ?? []
        let reactions = (try? context.fetch(FetchDescriptor<Reaction>())) ?? []
        let walks = (try? context.fetch(FetchDescriptor<Walk>())) ?? []
        let profile = (try? context.fetch(FetchDescriptor<DogProfile>()))?.first

        let active = HotspotRules.active(hotspots, reactions: reactions, now: now).map {
            ($0.name, $0.location, $0.status == .consistentlyDifficult ? Self.consistentlyDifficultPoints
                                                                        : Self.temporarilyStressfulPoints)
        }
        let counted = Self.countedReactions(reactions, now: now)

        // Her top triggers (from setup) count most, by how often each one happens.
        let top = Set(profile?.knownTriggers ?? Trigger.choices)
        let tagged = counted.filter { $0.trigger != .notSet }
        var weights: [Trigger: Double] = [.notSet: 0.3]
        for trigger in Trigger.choices {
            let share = tagged.isEmpty ? 0 : Double(tagged.filter { $0.trigger == trigger }.count) / Double(tagged.count)
            weights[trigger] = top.contains(trigger) ? 0.3 + share : 0.1
        }

        // Her usual walk: the median of finished walks in the last 30 days (ignoring tiny ones).
        let recentWalks = walks.filter {
            !$0.inProgress && $0.distanceMiles >= 0.3 && now.timeIntervalSince($0.startTime) <= Self.recentDays * 86_400
        }.map(\.distanceMiles).sorted()
        let usual = recentWalks.isEmpty ? 1.2 : recentWalks[recentWalks.count / 2]

        return Inputs(hotspots: active,
                      reactions: counted.map { ($0.location, $0.trigger, $0.placeName) },
                      triggerWeights: weights, usualMiles: usual, dogName: profile?.name ?? "your dog")
    }

    /// Reactions that count toward route scores: real reactions (not close calls) in the
    /// last 30 days, not marked "Just this once", and not on a walk that's still going on.
    static func countedReactions(_ reactions: [Reaction], now: Date = .now) -> [Reaction] {
        reactions.filter {
            $0.kind == .reacted && !$0.justOnce && $0.walk?.inProgress != true
                && now.timeIntervalSince($0.time) <= recentDays * 86_400
        }
    }

    /// Changes whenever anything the scores depend on changes (Home recalculates on it).
    static func fingerprint(hotspots: [Hotspot], reactions: [Reaction], profiles: [DogProfile]) -> String {
        let spots = HotspotRules.active(hotspots, reactions: reactions).map {
            String(format: "%.5f,%.5f,", $0.location.latitude, $0.location.longitude) + $0.status.rawValue
        }.sorted().joined(separator: ";")
        let counted = countedReactions(reactions).map { "\($0.time.timeIntervalSince1970)\($0.trigger.rawValue)" }
            .sorted().joined(separator: ",")
        let triggers = profiles.first?.knownTriggers.map(\.rawValue).joined(separator: ",") ?? ""
        return spots + "|" + counted + "|" + triggers
    }

    // MARK: - Scoring

    private func rescore(_ inputs: Inputs) {
        let pool: [(plan: SampleData.RoutePlan, isSaved: Bool)]
        if candidates.isEmpty {
            pool = Self.savedLoops.filter { plan in
                guard let origin = currentOrigin else { return true }
                guard let start = plan.path.first else { return false }
                return Geo.meters(origin, start) < 800
            }.map { ($0, true) }
        } else {
            pool = candidates.map { candidate in
                let minutes = Int((candidate.path.lengthInMiles / 2.8 * 60 / 5).rounded()) * 5
                return (SampleData.RoutePlan(name: candidate.name, minutes: max(5, minutes), corners: [],
                                             streetPath: candidate.path), false)
            }
        }
        let scored = pool.map { evaluate($0.plan, isSaved: $0.isSaved, inputs: inputs) }.sorted { $0.score < $1.score }
        let previousBest = suggestions.first?.id
        suggestions = Array(scored.prefix(4))
        // A new best route replaces a picked alternative (the data changed).
        if suggestions.first?.id != previousBest || !suggestions.contains(where: { $0.id == chosenID }) {
            chosenID = nil
        }
        let summary = suggestions.map {
            "\($0.plan.name) \(String(format: "%.2f", $0.plan.miles)) mi score \(Int($0.score.rounded())): \($0.reason)"
        }.joined(separator: " | ")
        log.info("Suggestions (usual \(String(format: "%.2f", inputs.usualMiles)) mi, \(inputs.hotspots.count) active hotspots): \(summary, privacy: .public)")
    }

    private func evaluate(_ plan: SampleData.RoutePlan, isSaved: Bool, inputs: Inputs) -> Suggestion {
        let path = plan.path
        var score = 0.0
        var avoided = 0
        var passed: [(name: String, points: Double)] = []
        for spot in inputs.hotspots {
            let distance = path.closestDistance(to: spot.location)
            let closeness = max(0, min(1, (Self.noPointsBeyond - distance) / (Self.noPointsBeyond - Self.fullPointsWithin)))
            score += spot.points * closeness
            if distance > Self.avoidDistance { avoided += 1 } else { passed.append((spot.name, spot.points)) }
        }
        for reaction in inputs.reactions where path.closestDistance(to: reaction.location) <= Self.reactionDistance {
            score += Self.reactionPoints * (inputs.triggerWeights[reaction.trigger] ?? 0.1)
        }
        let miles = path.lengthInMiles
        score += Self.lengthPoints * abs(miles - inputs.usualMiles) / max(inputs.usualMiles, 0.3)

        return Suggestion(plan: plan, score: score, avoidedHotspots: avoided, passedHotspots: passed.count,
                          reason: reason(path: path, miles: miles, passed: passed, inputs: inputs), isSaved: isSaved)
    }

    /// The one-line reason shown under the route name.
    private func reason(path: [Coordinate], miles: Double, passed: [(name: String, points: Double)],
                        inputs: Inputs) -> String {
        if let worst = passed.max(by: { $0.points < $1.points }) {
            return "Passes \(worst.name)"
        }
        if let skipped = Self.skippedStreet(path: path, reactions: inputs.reactions) {
            return "Skips the stretch of \(skipped.street) where \(skipped.trigger.usuallyText)"
        }
        if let nearest = inputs.hotspots.min(by: { path.closestDistance(to: $0.location) < path.closestDistance(to: $1.location) }) {
            return "Stays clear of \(nearest.name)"
        }
        return "Close to \(inputs.dogName)'s usual \(String(format: "%.1f", inputs.usualMiles)) mi walk"
    }

    /// The street where most of her top-trigger reactions happened that this route mostly
    /// stays away from (at least 3 reactions there, 70% of them over 50 m from the route).
    static func skippedStreet(path: [Coordinate],
                              reactions: [(location: Coordinate, trigger: Trigger, placeName: String)])
        -> (street: String, trigger: Trigger)? {
        var byStreet: [String: [(location: Coordinate, trigger: Trigger)]] = [:]
        for reaction in reactions where reaction.trigger != .notSet {
            for street in streets(in: reaction.placeName) {
                byStreet[street, default: []].append((reaction.location, reaction.trigger))
            }
        }
        let skipped = byStreet.filter { _, here in
            guard here.count >= 3 else { return false }
            let away = here.filter { path.closestDistance(to: $0.location) > 50 }.count
            return Double(away) / Double(here.count) >= 0.7
        }
        guard let (street, here) = skipped.max(by: { $0.value.count < $1.value.count }) else { return nil }
        let counts = Dictionary(grouping: here, by: \.trigger).mapValues(\.count)
        let trigger = counts.max { $0.value < $1.value }?.key ?? .other
        return (street, trigger)
    }

    /// "Near S 45th St & Baltimore Ave" → ["45th St", "Baltimore Ave"].
    static func streets(in placeName: String) -> [String] {
        var name = placeName
        if name.hasPrefix("Near ") { name.removeFirst("Near ".count) }
        return name.components(separatedBy: " & ").map { part in
            var street = part.trimmingCharacters(in: .whitespaces)
            for prefix in ["S ", "N ", "E ", "W "] where street.hasPrefix(prefix) { street.removeFirst(prefix.count) }
            return street
        }.filter { $0.hasSuffix(" St") || $0.hasSuffix(" Ave") }
    }

    // MARK: - Making the loops (Apple Maps)

    private func makeLoops(key: String, home: Coordinate, targetMiles: Double) {
        isFinding = true
        lastAttempt = .now
        Task { [weak self] in
            let loops = await Self.walkingLoops(home: home, targetMiles: targetMiles)
            guard let self else { return }
            guard self.candidatesKey == key else { return }
            self.isFinding = false
            if loops.isEmpty {
                log.error("No walking directions for loops; using the saved loops")
            } else {
                self.candidates = loops
                Self.saveCache(RouteCache(key: key, candidates: loops))
                log.info("Made \(loops.count) loops around home for \(targetMiles) mi")
            }
            self.rescore(self.gatherInputs())
        }
    }

    /// Asks Apple Maps for home → A → B → home in each direction, then keeps the loops of a
    /// sensible length that aren't near-copies of one another.
    private static func walkingLoops(home: Coordinate, targetMiles: Double) async -> [RouteCandidate] {
        // A triangle with two sides of r and a 80° corner is about 3.3 r around; streets add ~10%.
        let radius = targetMiles * 1609.344 / 3.6
        let corners = directions.map { direction in
            (direction, offset(home, meters: radius, bearing: direction - 40),
             offset(home, meters: radius, bearing: direction + 40))
        }
        let legsByDirection = await withTaskGroup(of: (Double, [MKRoute]?).self) { group in
            for (direction, a, b) in corners {
                group.addTask {
                    guard let first = await EscapePlanner.walkingRoute(from: home, to: a),
                          let second = await EscapePlanner.walkingRoute(from: a, to: b),
                          let third = await EscapePlanner.walkingRoute(from: b, to: home) else { return (direction, nil) }
                    return (direction, [first, second, third])
                }
            }
            var results: [(direction: Double, legs: [MKRoute])] = []
            for await (direction, legs) in group {
                if let legs { results.append((direction, legs)) }
            }
            return results.sorted { $0.direction < $1.direction }
        }
        let made = legsByDirection.map { direction, legs in
            var path: [Coordinate] = []
            for leg in legs {
                for point in leg.polyline.coordinates where path.last.map({ Geo.meters($0, point) >= 0.5 }) ?? true {
                    path.append(point)
                }
            }
            return RouteCandidate(name: loopName(legs, direction: direction), path: path)
        }

        var kept: [RouteCandidate] = []
        for raw in made {
            let loop = RouteCandidate(name: raw.name, path: withoutSpurs(raw.path))
            let doubled = doubledBack(loop.path)
            guard doubled <= maxDoubledBack else {
                log.info("Dropped \(loop.name, privacy: .public): \(Int(doubled * 100))% doubles back")
                continue
            }
            let miles = loop.path.lengthInMiles
            guard miles >= targetMiles * 0.5, miles <= targetMiles * 1.7 else { continue }
            guard !kept.contains(where: { overlap($0.path, loop.path) > 0.8 }) else { continue }
            var name = loop.name
            var number = 2
            while kept.contains(where: { $0.name == name }) {
                name = "\(loop.name) \(number)"
                number += 1
            }
            kept.append(RouteCandidate(name: name, path: loop.path))
        }
        return kept
    }

    /// Names a loop after the two streets it spends longest on: "Spruce & 47th Loop".
    private static func loopName(_ legs: [MKRoute], direction: Double) -> String {
        var meters: [String: Double] = [:]
        for leg in legs {
            var street: String?
            for step in leg.steps {
                // An Apple step's instruction names the street the NEXT stretch is on.
                if let street { meters[street, default: 0] += step.distance }
                if let named = EscapePlanner.street(in: step.instructions) { street = named }
            }
        }
        let top = meters.sorted { $0.value > $1.value }.prefix(2).map { short($0.key) }
        switch top.count {
        case 2: return "\(top[0]) & \(top[1]) Loop"
        case 1: return "\(top[0]) Loop"
        default: return "\(Geo.compassName(direction).capitalized) Loop"
        }
    }

    /// "Baltimore Ave" → "Baltimore", "47th St" → "47th".
    private static func short(_ street: String) -> String {
        for suffix in [" Street", " Avenue", " St", " Ave"] where street.hasSuffix(suffix) {
            return String(street.dropLast(suffix.count))
        }
        return street
    }

    // MARK: - Doubling back

    /// Points every ~10 m along a path, with how far along the path each one is (meters).
    private static func samples(_ path: [Coordinate], every step: Double = 10) -> [(point: Coordinate, along: Double)] {
        guard path.count > 1 else { return path.map { ($0, 0) } }
        var result: [(Coordinate, Double)] = [(path[0], 0)]
        var along = 0.0
        for i in path.indices.dropFirst() {
            let leg = Geo.meters(path[i - 1], path[i])
            let pieces = max(1, Int((leg / step).rounded(.up)))
            for piece in 1...pieces {
                let t = Double(piece) / Double(pieces)
                result.append((Coordinate(latitude: path[i - 1].latitude + (path[i].latitude - path[i - 1].latitude) * t,
                                          longitude: path[i - 1].longitude + (path[i].longitude - path[i - 1].longitude) * t),
                               along + leg * t))
            }
            along += leg
        }
        return result
    }

    /// Cuts off out-and-back spurs: stretches where the path goes down a street and comes
    /// straight back the same way (it then just carries on from where the spur began).
    static func withoutSpurs(_ path: [Coordinate]) -> [Coordinate] {
        var points = samples(path)
        var changed = true
        while changed {
            changed = false
            let n = points.count
            search: for i in 0..<n {
                // The farthest point later on that's back at (almost) the same spot.
                for j in stride(from: n - 1, to: i + 3, by: -1) {
                    guard i > 0 || j < n - 1 else { continue }   // never cut the whole loop
                    let span = points[j].along - points[i].along
                    guard span > 40, Geo.meters(points[i].point, points[j].point) < 15 else { continue }
                    if isOutAndBack(Array(points[i...j])) {
                        points.removeSubrange((i + 1)..<j)
                        changed = true
                        break search
                    }
                }
            }
        }
        return points.map(\.point)
    }

    /// True if the stretch goes out and comes back over itself: each point on the way out
    /// is next to the matching point on the way back.
    private static func isOutAndBack(_ stretch: [(point: Coordinate, along: Double)]) -> Bool {
        guard let start = stretch.first?.along, let end = stretch.last?.along, end > start else { return false }
        let length = end - start
        func point(at distance: Double) -> Coordinate {
            stretch.min { abs($0.along - start - distance) < abs($1.along - start - distance) }!.point
        }
        return stride(from: 0.1, through: 0.45, by: 0.05).allSatisfy { f in
            Geo.meters(point(at: length * f), point(at: length * (1 - f))) < 20
        }
    }

    /// The share of the path (0...1) that runs over a street the path already used.
    static func doubledBack(_ path: [Coordinate]) -> Double {
        let points = samples(path)
        guard points.count > 2 else { return 0 }
        let reused = points.indices.filter { i in
            points.indices.contains { j in
                j < i && points[i].along - points[j].along > 60 && Geo.meters(points[i].point, points[j].point) < 12
            }
        }
        // Leaving home and coming back to it always overlap a little; that's fine.
        let nearHome = reused.filter { Geo.meters(points[$0].point, points[0].point) < 60 }.count
        return Double(reused.count - nearHome) / Double(points.count)
    }

    /// How much of `b` runs along `a` (0...1), checked at 40 points.
    private static func overlap(_ a: [Coordinate], _ b: [Coordinate]) -> Double {
        let samples = (0..<40).map { b.point(atFraction: Double($0) / 39) }
        return Double(samples.filter { a.closestDistance(to: $0) <= 25 }.count) / 40
    }

    /// The point `meters` away from `start` in compass direction `bearing`.
    private static func offset(_ start: Coordinate, meters: Double, bearing: Double) -> Coordinate {
        let radians = bearing * .pi / 180
        let metersPerDegreeLat = 111_320.0
        let metersPerDegreeLon = 111_320.0 * cos(start.latitude * .pi / 180)
        return Coordinate(latitude: start.latitude + meters * cos(radians) / metersPerDegreeLat,
                          longitude: start.longitude + meters * sin(radians) / metersPerDegreeLon)
    }

    // MARK: - Saved on the phone

    private static func loadCache(key: String) -> [RouteCandidate]? {
        guard let data = UserDefaults.standard.data(forKey: cacheKey),
              let cache = try? JSONDecoder().decode(RouteCache.self, from: data), cache.key == key else { return nil }
        return cache.candidates
    }

    private static func saveCache(_ cache: RouteCache) {
        if let data = try? JSONEncoder().encode(cache) { UserDefaults.standard.set(data, forKey: cacheKey) }
    }

    #if DEBUG
    /// Terminal shortcut: forget the saved loops (they're made again from Apple Maps).
    func forgetLoops() {
        UserDefaults.standard.removeObject(forKey: Self.cacheKey)
        candidates = []
        candidatesKey = nil
        lastAttempt = .distantPast
        refresh(origin: currentOrigin)
    }
    #endif
}

nonisolated struct RouteCache: Codable, Sendable {
    let key: String
    let candidates: [RouteCandidate]
}
