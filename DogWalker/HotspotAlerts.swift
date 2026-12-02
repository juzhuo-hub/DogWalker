//
//  HotspotAlerts.swift
//  DogWalker
//
//  Generated with Claude Code (Anthropic's AI coding assistant).
//
//  Which hotspots are worth a warning during a walk, and what to say about them.
//  A hotspot gets a warning only if it is marked "Consistently difficult", or if
//  Luna reacted there at least twice in the last 30 days. A place where she
//  reacted just once never triggers a warning.
//

import Foundation
import CoreLocation

struct HotspotAlert {
    let name: String
    let location: Coordinate
    /// How many reactions happened at this spot (all time).
    let reactionCount: Int
    /// "Dogs usually", or nil if no trigger has been picked for its reactions yet.
    let usualTrigger: String?

    /// Warn when the walk comes within this many meters of a hotspot.
    static let warningDistance = 75.0
    /// Reactions within this many meters of a hotspot count as happening there.
    static let sameSpotDistance = 50.0
    /// "Recent" means within this many days.
    static let recentDays = 30.0
    /// A hotspot that isn't "Consistently difficult" needs at least this many recent reactions.
    static let minimumRecentReactions = 2

    /// The hotspots that deserve a warning, with their counts and usual trigger.
    static func alerts(for hotspots: [Hotspot], reactions: [Reaction], now: Date = .now) -> [HotspotAlert] {
        let reacted = reactions.filter { $0.kind == .reacted }
        return hotspots.compactMap { spot in
            let here = reacted.filter {
                $0.location.clLocation.distance(from: spot.location.clLocation) <= sameSpotDistance
            }
            let recent = here.filter { now.timeIntervalSince($0.time) <= recentDays * 24 * 3600 }
            guard spot.status == .consistentlyDifficult || recent.count >= minimumRecentReactions else { return nil }
            return HotspotAlert(name: spot.name, location: spot.location,
                                reactionCount: max(here.count, spot.reactionCount),
                                usualTrigger: usualTrigger(in: here))
        }
    }

    /// The most common trigger picked for these reactions, worded for the warning.
    private static func usualTrigger(in reactions: [Reaction]) -> String? {
        var counts: [Trigger: Int] = [:]
        for reaction in reactions where reaction.trigger != .notSet {
            counts[reaction.trigger, default: 0] += 1
        }
        guard let top = counts.max(by: { $0.value < $1.value })?.key else { return nil }
        switch top {
        case .dog: return "Dogs usually"
        case .bikeCar: return "Bikes and cars usually"
        case .kid: return "Kids usually"
        case .other, .notSet: return nil
        }
    }
}
