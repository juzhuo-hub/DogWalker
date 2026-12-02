//
//  HotspotRules.swift
//  DogWalker
//
//  Generated with Claude Code (Anthropic's AI coding assistant).
//
//  The rules for hotspots, used everywhere hotspots appear (Home, the walk
//  map, warnings, Walk complete, Insights):
//    - A reaction counts toward a place if it's within 40 m of it and wasn't
//      marked "Just this once". A single "Just this once" never makes a hotspot.
//    - "Consistently difficult" hotspots always stay.
//    - "Temporarily stressful" hotspots fade 14 days after the last reaction
//      that counts there, or after the day it was marked (in setup or on Walk
//      complete), whichever is later.
//  It also saves the choices from the "How should routes treat this spot?" card.
//

import Foundation
import SwiftData
import CoreLocation

enum HotspotRules {
    /// Reactions within this many meters of a place count as happening there
    /// (the same distance used to name a reaction after a street corner).
    static let sameSpotDistance = 40.0
    /// A "Temporarily stressful" hotspot fades this many days after its last counted reaction.
    static let fadeDays = 14.0

    /// Reactions (not close calls) that count toward a place.
    static func countedReactions(near place: Coordinate, in reactions: [Reaction]) -> [Reaction] {
        reactions.filter {
            $0.kind == .reacted && !$0.justOnce
                && $0.location.clLocation.distance(from: place.clLocation) <= sameSpotDistance
        }
    }

    /// How many counted reactions happened at a hotspot.
    static func reactionCount(for hotspot: Hotspot, in reactions: [Reaction]) -> Int {
        countedReactions(near: hotspot.location, in: reactions).count
    }

    /// The day a "Temporarily stressful" hotspot stops counting (nil if it never fades).
    static func fadeDate(of hotspot: Hotspot, in reactions: [Reaction]) -> Date? {
        guard hotspot.status == .temporarilyStressful else { return nil }
        let lastReaction = countedReactions(near: hotspot.location, in: reactions).map(\.time).max() ?? .distantPast
        let last = max(lastReaction, hotspot.markedAt ?? .distantPast)
        return last.addingTimeInterval(fadeDays * 24 * 3600)
    }

    /// True if routes should still treat this place as a hotspot.
    static func isActive(_ hotspot: Hotspot, reactions: [Reaction], now: Date = .now) -> Bool {
        guard let fades = fadeDate(of: hotspot, in: reactions) else { return true }
        return now < fades
    }

    /// The hotspots that are still active.
    static func active(_ hotspots: [Hotspot], reactions: [Reaction], now: Date = .now) -> [Hotspot] {
        hotspots.filter { isActive($0, reactions: reactions, now: now) }
    }

    /// The existing hotspot at a place, if there is one.
    static func hotspot(at place: Coordinate, in hotspots: [Hotspot]) -> Hotspot? {
        hotspots
            .map { ($0, $0.location.clLocation.distance(from: place.clLocation)) }
            .filter { $0.1 <= sameSpotDistance }
            .min { $0.1 < $1.1 }?.0
    }

    // MARK: - Places on one walk

    /// A place where Luna reacted on a walk (reactions close together share one place).
    struct Place: Identifiable {
        let id: Int
        let name: String
        let location: Coordinate
        var reactions: [Reaction]
        /// The hotspot already there, if any.
        let hotspot: Hotspot?
    }

    /// Groups a walk's reactions (not close calls) by place, in the order they happened.
    static func places(on walk: Walk, hotspots: [Hotspot]) -> [Place] {
        var places: [Place] = []
        for reaction in walk.reactions.filter({ $0.kind == .reacted }).sorted(by: { $0.time < $1.time }) {
            let existing = hotspot(at: reaction.location, in: hotspots)
            let center = existing?.location ?? reaction.location
            if let i = places.firstIndex(where: {
                $0.location.clLocation.distance(from: center.clLocation) <= sameSpotDistance
            }) {
                places[i].reactions.append(reaction)
            } else {
                places.append(Place(id: places.count, name: existing?.name ?? reaction.placeName,
                                    location: center, reactions: [reaction], hotspot: existing))
            }
        }
        return places
    }

    /// What the choice for a place starts as: what was picked before, else "Just this once".
    static func currentChoice(for place: Place) -> SpotChoice {
        if place.reactions.contains(where: \.justOnce) { return .justOnce }
        switch place.hotspot?.status {
        case .consistentlyDifficult: return .consistentlyDifficult
        case .temporarilyStressful: return .temporarilyStressful
        case nil: return .justOnce
        }
    }

    // MARK: - Saving

    /// Saves the "How should routes treat this spot?" choices.
    static func apply(_ choice: SpotChoice, to place: Place, context: ModelContext) {
        for reaction in place.reactions {
            reaction.justOnce = choice == .justOnce
        }
        let allReactions = (try? context.fetch(FetchDescriptor<Reaction>())) ?? []
        switch choice {
        case .justOnce:
            // Doesn't create or change a hotspot. If one is already here, it keeps its
            // other reactions; these just don't count toward it.
            if let spot = place.hotspot {
                spot.reactionCount = reactionCount(for: spot, in: allReactions)
            }
        case .temporarilyStressful, .consistentlyDifficult:
            let status: HotspotStatus = choice == .consistentlyDifficult ? .consistentlyDifficult : .temporarilyStressful
            let spot = place.hotspot ?? {
                let new = Hotspot(name: place.name, location: place.location, reactionCount: 0, status: status)
                context.insert(new)
                return new
            }()
            spot.status = status
            spot.markedAt = .now
            spot.reactionCount = reactionCount(for: spot, in: allReactions)
        }
        try? context.save()
    }
}
