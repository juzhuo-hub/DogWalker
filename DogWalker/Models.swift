//
//  Models.swift
//  DogWalker
//
//  Generated with Claude Code (Anthropic's AI coding assistant).
//
//  The app's data: walks, reactions, hotspots, and the dog profile.
//  These use SwiftData, so they are saved on the phone automatically
//  and are still there after the app is closed.
//

import Foundation
import SwiftData
import CoreLocation

// MARK: - Small helper types

/// One point on a map (latitude / longitude).
nonisolated struct Coordinate: Codable, Hashable {
    var latitude: Double
    var longitude: Double

    var clLocation: CLLocation { CLLocation(latitude: latitude, longitude: longitude) }
    var clCoordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }
}

@Model
final class SavedWalkRoute {
    var name: String
    var minutes: Int
    var path: [Coordinate]
    var savedAt: Date

    init(plan: SampleData.RoutePlan) {
        name = plan.name
        minutes = plan.minutes
        path = plan.path
        savedAt = .now
    }

    var plan: SampleData.RoutePlan {
        .init(name: name, minutes: minutes, corners: [], streetPath: path)
    }
}

/// Did the dog react, or almost react?
nonisolated enum ReactionKind: String, Codable, CaseIterable {
    case reacted = "Reacted"
    case closeCall = "Close call"
}

/// What set the dog off.
nonisolated enum Trigger: String, Codable, CaseIterable {
    case dog = "Dog"
    case bikeCar = "Bike/Car"
    case kid = "Kid"
    case other = "Other"
    case notSet = "Not set yet"   // logged on the watch, trigger not picked yet

    /// The four a user can pick (not "Not set yet").
    static let choices: [Trigger] = [.dog, .bikeCar, .kid, .other]

    /// "where dogs usually are", for route reasons.
    var usuallyText: String {
        switch self {
        case .dog: return "dogs usually are"
        case .bikeCar: return "bikes and cars usually are"
        case .kid: return "kids usually are"
        case .other, .notSet: return "she usually reacts"
        }
    }
}

/// How routes should treat a hotspot (from the "Walk complete" screen).
nonisolated enum HotspotStatus: String, Codable, CaseIterable {
    case temporarilyStressful = "Temporarily stressful"
    case consistentlyDifficult = "Consistently difficult"
}

/// The choice on the "Walk complete" screen for a place where Luna reacted.
nonisolated enum SpotChoice: String, CaseIterable, Identifiable {
    case justOnce = "Just this once"
    case temporarilyStressful = "Temporarily stressful"
    case consistentlyDifficult = "Consistently difficult"

    var id: String { rawValue }

    var detail: String {
        switch self {
        case .justOnce: return "A one-off. Don't change future routes"
        case .temporarilyStressful: return "Avoid it for the next couple of weeks"
        case .consistentlyDifficult: return "Avoid this area on future walks"
        }
    }
}

// MARK: - Walk

@Model
final class Walk {
    var startTime: Date
    var endTime: Date
    var distanceMiles: Double
    var routeName: String
    var route: [Coordinate]   // the path walked, in order
    /// true for walks recorded on this phone (false for the sample data).
    var isRecorded: Bool = false
    /// true while the walk is still going on (used to tidy up if the app closes mid-walk).
    var inProgress: Bool = false

    /// Reactions logged during this walk. Deleting a walk deletes its reactions.
    @Relationship(deleteRule: .cascade, inverse: \Reaction.walk)
    var reactions: [Reaction] = []

    init(startTime: Date, endTime: Date, distanceMiles: Double, routeName: String, route: [Coordinate]) {
        self.startTime = startTime
        self.endTime = endTime
        self.distanceMiles = distanceMiles
        self.routeName = routeName
        self.route = route
    }

    var durationMinutes: Int {
        Int(endTime.timeIntervalSince(startTime) / 60)
    }

    /// A "calm walk" has no reactions (close calls are OK).
    var isCalm: Bool {
        !reactions.contains { $0.kind == .reacted }
    }
}

// MARK: - Reaction

@Model
final class Reaction {
    var time: Date
    var location: Coordinate
    var placeName: String
    var kind: ReactionKind
    var trigger: Trigger
    var walk: Walk?
    /// The id the watch gave this reaction, so a trigger picked later finds it (nil for sample data).
    var watchID: UUID?
    /// Marked "Just this once" on the Walk complete screen: it doesn't count toward hotspots.
    var justOnce: Bool = false
    /// A trigger the user added in setup ("Skateboards"), picked on the watch. `trigger` is then .other.
    var customTrigger: String? = nil

    /// The trigger as shown to the user: the custom name if there is one.
    var triggerName: String { customTrigger ?? trigger.rawValue }

    init(time: Date, location: Coordinate, placeName: String, kind: ReactionKind, trigger: Trigger, walk: Walk? = nil) {
        self.time = time
        self.location = location
        self.placeName = placeName
        self.kind = kind
        self.trigger = trigger
        self.walk = walk
    }
}

// MARK: - Hotspot

@Model
final class Hotspot {
    var name: String
    var location: Coordinate
    var reactionCount: Int
    var status: HotspotStatus
    /// When this place was last marked stressful (in setup or on Walk complete).
    /// A "Temporarily stressful" place counts for 14 days from this or its last reaction,
    /// whichever is later, so a place added in setup counts right away.
    var markedAt: Date? = nil
    /// true for places added in the setup flow ("Places she dislikes").
    var fromSetup: Bool = false

    init(name: String, location: Coordinate, reactionCount: Int, status: HotspotStatus,
         markedAt: Date? = nil, fromSetup: Bool = false) {
        self.name = name
        self.location = location
        self.reactionCount = reactionCount
        self.status = status
        self.markedAt = markedAt
        self.fromSetup = fromSetup
    }
}

// MARK: - Dog profile

@Model
final class DogProfile {
    var name: String
    var knownTriggers: [Trigger]
    var dislikedPlaces: [String]
    /// Triggers the user typed in during setup ("Skateboards").
    var customTriggers: [String] = []
    /// The dog's photo from setup (a small JPEG), or nil to use the default.
    @Attribute(.externalStorage) var photoData: Data? = nil

    init(name: String, knownTriggers: [Trigger], dislikedPlaces: [String]) {
        self.name = name
        self.knownTriggers = knownTriggers
        self.dislikedPlaces = dislikedPlaces
    }
}

// MARK: - Route helpers

extension Array where Element == Coordinate {
    /// Total length of a path in miles.
    var lengthInMiles: Double {
        guard count > 1 else { return 0 }
        var meters = 0.0
        for i in 1..<count {
            meters += self[i - 1].clLocation.distance(from: self[i].clLocation)
        }
        return meters / 1609.344
    }

    /// How close (in meters) the path comes to a point. Used to check if a route avoids a hotspot.
    func closestDistance(to point: Coordinate) -> Double {
        guard let first = first else { return .infinity }
        // Over a few blocks the earth is flat enough: convert to meters on a flat grid.
        let metersPerDegreeLat = 111_320.0
        let metersPerDegreeLon = 111_320.0 * cos(point.latitude * .pi / 180)
        func xy(_ c: Coordinate) -> (x: Double, y: Double) {
            ((c.longitude - point.longitude) * metersPerDegreeLon, (c.latitude - point.latitude) * metersPerDegreeLat)
        }
        guard count > 1 else { let p = xy(first); return (p.x * p.x + p.y * p.y).squareRoot() }
        var best = Double.infinity
        for i in 1..<count {
            let a = xy(self[i - 1]), b = xy(self[i])
            let dx = b.x - a.x, dy = b.y - a.y
            let lengthSquared = dx * dx + dy * dy
            // How far along segment a→b the closest point is (0...1). The point itself is at (0, 0).
            let t = lengthSquared == 0 ? 0 : Swift.max(0, Swift.min(1, -(a.x * dx + a.y * dy) / lengthSquared))
            let cx = a.x + t * dx, cy = a.y + t * dy
            best = Swift.min(best, (cx * cx + cy * cy).squareRoot())
        }
        return best
    }

    /// The point a given fraction (0 to 1) of the way along the path.
    func point(atFraction fraction: Double) -> Coordinate {
        guard let first = first, count > 1 else { return first ?? Coordinate(latitude: 0, longitude: 0) }
        let target = Swift.max(0, Swift.min(1, fraction)) * lengthInMiles * 1609.344
        var travelled = 0.0
        for i in 1..<count {
            let a = self[i - 1], b = self[i]
            let leg = a.clLocation.distance(from: b.clLocation)
            if travelled + leg >= target, leg > 0 {
                let t = (target - travelled) / leg
                return Coordinate(latitude: a.latitude + (b.latitude - a.latitude) * t,
                                  longitude: a.longitude + (b.longitude - a.longitude) * t)
            }
            travelled += leg
        }
        return last ?? first
    }
}
