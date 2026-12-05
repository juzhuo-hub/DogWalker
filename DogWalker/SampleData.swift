//
//  SampleData.swift
//  DogWalker
//
//  Generated with Claude Code (Anthropic's AI coding assistant).
//
//  Realistic starter data for Luna in West Philadelphia (around Clark Park),
//  matching the numbers in our Figma screenshots. Dates are relative to today:
//  the walks cover the 5 weeks that end YESTERDAY, whatever day the app is opened.
//    - reactions per week: 9, 8, 7, 7, 4  (down 55%)
//    - close calls per week: 1, 1, 2, 3, 4  (going up)
//    - this week: 4 reactions, 5 calm walks; last week: 7 reactions
//    - most reactions between 5 and 7 PM
//    - triggers about 70% dogs, 20% bikes/cars, 10% kids
//    - hotspots: Baltimore Ave & 43rd St (5 reactions),
//                Pine St & 42nd St (3 reactions)
//    - yesterday's walk is the one on the "Walk complete" screen (6:12 PM, 31 min)
//  ("Week" = rolling 7 days ending today; see WalkStats.swift.)
//  Coordinates are real street corners (looked up on OpenStreetMap).
//

import Foundation
import SwiftData
import CoreLocation

enum SampleData {

    // MARK: - Real street corners

    struct Corner {
        let name: String
        let coordinate: Coordinate
        init(_ name: String, _ lat: Double, _ lon: Double) {
            self.name = name
            self.coordinate = Coordinate(latitude: lat, longitude: lon)
        }
    }

    static let baltimoreAnd45th = Corner("S 45th St & Baltimore Ave", 39.9487, -75.2132)
    static let baltimoreAnd44th = Corner("S 44th St & Baltimore Ave", 39.9491, -75.2114)
    static let baltimoreAnd43rd = Corner("Baltimore Ave & 43rd St", 39.9494, -75.2094)
    static let parkEntrance     = Corner("Clark Park entrance", 39.9483, -75.2093)
    static let insideClarkPark  = Corner("Clark Park", 39.9475, -75.2101)
    // These three were checked against Apple Maps to be inside the park.
    static let clarkParkSouth   = Corner("Clark Park (south lawn)", 39.94675, -75.21003)
    static let clarkParkWest    = Corner("Clark Park (west lawn)", 39.9478, -75.2113)
    static let clarkParkMiddle  = Corner("Clark Park (center)", 39.94808, -75.20978)
    static let chesterAnd42nd   = Corner("S 42nd St & Chester Ave", 39.9482, -75.2073)
    static let baltimoreAnd42nd = Corner("S 42nd St & Baltimore Ave", 39.9497, -75.2074)
    static let pineAnd42nd      = Corner("Pine St & 42nd St", 39.9510, -75.2076)
    static let spruceAnd42nd    = Corner("S 42nd St & Spruce St", 39.9520, -75.2074)
    static let spruceAnd43rd    = Corner("S 43rd St & Spruce St", 39.9523, -75.2095)
    static let spruceAnd44th    = Corner("S 44th St & Spruce St", 39.9525, -75.2114)
    static let spruceAnd45th    = Corner("S 45th St & Spruce St", 39.9528, -75.2134)
    static let spruceAnd47th    = Corner("S 47th St & Spruce St", 39.9533, -75.2167)
    static let baltimoreAnd46th = Corner("S 46th St & Baltimore Ave", 39.9486, -75.2151)
    static let baltimoreAnd47th = Corner("S 47th St & Baltimore Ave", 39.9485, -75.2171)
    static let baltimoreAnd48th = Corner("S 48th St & Baltimore Ave", 39.9483, -75.2192)
    static let baltimoreAnd49th = Corner("S 49th St & Baltimore Ave", 39.9481, -75.2214)
    static let cedarPark        = Corner("Cedar Park", 39.9476, -75.2224)

    /// Luna's home, where her walks start and end. (The Baltimore Ave Loop starts a block
    /// east of it, at 44th St, only so demos reach the hotspot quickly.) The calmer way
    /// home after a reaction leads here.
    static let home = baltimoreAnd45th

    // MARK: - Routes

    struct RoutePlan {
        let name: String
        let minutes: Int        // typical walk length
        let corners: [Corner]   // the main turns (also used to name nearby reactions)
        /// Street-by-street path, if we have one (see RoutePaths.swift).
        var streetPath: [Coordinate]? = nil
        /// What's drawn on maps: the street path, or straight lines between the corners.
        var path: [Coordinate] { streetPath ?? corners.map(\.coordinate) }
        var miles: Double { path.lengthInMiles }
    }

    /// The calm route the app suggests on Home (about 1.4 mi).
    /// Goes up 45th St, around via Spruce and 47th, then through Clark Park,
    /// following real streets (Apple Maps walking directions) and staying
    /// more than 100 m from both hotspots.
    static let clarkParkLoop = RoutePlan(name: "Clark Park Loop", minutes: 30, corners: [
        baltimoreAnd45th, spruceAnd45th, spruceAnd47th, baltimoreAnd47th, baltimoreAnd46th,
        baltimoreAnd45th, clarkParkSouth, clarkParkMiddle, clarkParkWest, baltimoreAnd45th,
    ], streetPath: RoutePaths.clarkParkLoop)

    /// A second saved route (about 0.9 mi) that goes right past the Baltimore Ave & 43rd St
    /// hotspot. It starts on Baltimore Ave at 44th St, about a minute before the hotspot, so
    /// the warning shows up within a minute or so of tapping Start (handy for demos), then
    /// goes north on 43rd St, west on Spruce St, south on 45th St and back along Baltimore Ave.
    /// Simulation/BaltimoreAveLoop.gpx walks it.
    static let baltimoreAveLoop = RoutePlan(name: "Baltimore Ave Loop", minutes: 19, corners: [
        baltimoreAnd44th, baltimoreAnd43rd, spruceAnd43rd, spruceAnd44th, spruceAnd45th,
        baltimoreAnd45th, baltimoreAnd44th,
    ], streetPath: RoutePaths.baltimoreAveLoop)

    /// Routes the user has saved, shown on Home under the suggested walk.
    static let savedRoutes: [RoutePlan] = [baltimoreAveLoop]

    /// Luna's old evening route (about 1.4 mi). It goes right past both hotspots,
    /// which is where most of her reactions happened.
    static let spruceHillLoop = RoutePlan(name: "Spruce Hill Loop", minutes: 31, corners: [
        baltimoreAnd45th, baltimoreAnd44th, baltimoreAnd43rd, parkEntrance, insideClarkPark,
        parkEntrance, chesterAnd42nd, baltimoreAnd42nd, pineAnd42nd, spruceAnd42nd,
        spruceAnd43rd, spruceAnd44th, spruceAnd45th, baltimoreAnd45th,
    ])

    /// Short loop through the park (about 0.6 mi) for mornings and late nights.
    static let parkLoop = RoutePlan(name: "Clark Park Short Loop", minutes: 14, corners: [
        baltimoreAnd45th, baltimoreAnd44th, baltimoreAnd43rd, parkEntrance,
        insideClarkPark, clarkParkSouth, baltimoreAnd45th,
    ])

    /// Out-and-back along Baltimore Ave to Cedar Park (about 1 mi).
    static let cedarParkWalk = RoutePlan(name: "Cedar Park Walk", minutes: 24, corners: [
        baltimoreAnd45th, baltimoreAnd46th, baltimoreAnd47th, baltimoreAnd48th, baltimoreAnd49th,
        cedarPark,
        baltimoreAnd49th, baltimoreAnd48th, baltimoreAnd47th, baltimoreAnd46th, baltimoreAnd45th,
    ])

    // MARK: - The walk plan

    /// Where a reaction happened: a named corner, or wherever Luna was on the route at that minute.
    enum Spot {
        case alongRoute
        case corner(Corner)
    }

    struct Event {
        let minute: Int          // minutes after the walk started
        let kind: ReactionKind
        let trigger: Trigger
        let spot: Spot
    }

    struct PlannedWalk {
        let daysAgo: Int         // 1 = yesterday, 34 = about 5 weeks ago
        let hour: Int
        let minute: Int
        let route: RoutePlan
        var events: [Event] = []
    }

    // Shorthand so the table below stays readable.
    private static func reacted(_ minute: Int, _ trigger: Trigger, at spot: Spot = .alongRoute) -> Event {
        Event(minute: minute, kind: .reacted, trigger: trigger, spot: spot)
    }
    private static func closeCall(_ minute: Int, _ trigger: Trigger, at spot: Spot = .alongRoute) -> Event {
        Event(minute: minute, kind: .closeCall, trigger: trigger, spot: spot)
    }

    static let walks: [PlannedWalk] = {
        let old = spruceHillLoop, calm = clarkParkLoop, short = parkLoop, cedar = cedarParkWalk
        let balt43 = Spot.corner(baltimoreAnd43rd)
        let pine42 = Spot.corner(pineAnd42nd)
        return [
            // 4 weeks ago: 34–28 days ago (9 reactions, 1 close call)
            PlannedWalk(daysAgo: 34, hour: 7, minute: 45, route: short, events: [reacted(10, .dog)]),
            PlannedWalk(daysAgo: 33, hour: 17, minute: 45, route: old, events: [reacted(12, .bikeCar), closeCall(25, .dog)]),
            PlannedWalk(daysAgo: 32, hour: 10, minute: 30, route: cedar, events: [reacted(5, .kid), reacted(17, .dog)]),
            PlannedWalk(daysAgo: 31, hour: 13, minute: 0, route: cedar, events: [reacted(8, .dog)]),
            PlannedWalk(daysAgo: 30, hour: 19, minute: 30, route: short, events: [reacted(7, .dog)]),
            PlannedWalk(daysAgo: 29, hour: 17, minute: 40, route: old, events: [reacted(4, .dog, at: balt43)]),
            PlannedWalk(daysAgo: 28, hour: 17, minute: 40, route: old, events: [reacted(10, .dog), reacted(24, .dog)]),

            // 3 weeks ago: 27–21 days ago (8 reactions, 1 close call)
            PlannedWalk(daysAgo: 27, hour: 17, minute: 50, route: old, events: [reacted(9, .dog), closeCall(14, .dog)]),
            PlannedWalk(daysAgo: 26, hour: 17, minute: 40, route: old, events: [reacted(5, .dog, at: balt43)]),
            PlannedWalk(daysAgo: 25, hour: 10, minute: 15, route: cedar, events: [reacted(13, .dog)]),
            PlannedWalk(daysAgo: 24, hour: 13, minute: 30, route: cedar, events: [reacted(4, .bikeCar), reacted(19, .dog)]),
            PlannedWalk(daysAgo: 23, hour: 21, minute: 15, route: short, events: [reacted(12, .dog)]),
            PlannedWalk(daysAgo: 22, hour: 17, minute: 40, route: old, events: [reacted(16, .bikeCar)]),
            PlannedWalk(daysAgo: 21, hour: 17, minute: 40, route: old, events: [reacted(13, .dog)]),

            // 2 weeks ago: 20–14 days ago (7 reactions, 2 close calls)
            PlannedWalk(daysAgo: 20, hour: 19, minute: 45, route: short, events: [reacted(2, .kid)]),
            PlannedWalk(daysAgo: 19, hour: 17, minute: 40, route: old, events: [reacted(4, .dog, at: balt43), reacted(28, .dog)]),
            PlannedWalk(daysAgo: 18, hour: 13, minute: 15, route: cedar, events: [reacted(9, .kid)]),
            PlannedWalk(daysAgo: 17, hour: 17, minute: 30, route: old, events: [closeCall(13, .bikeCar)]),
            PlannedWalk(daysAgo: 16, hour: 17, minute: 40, route: old, events: [closeCall(10, .dog), reacted(15, .bikeCar)]),
            PlannedWalk(daysAgo: 15, hour: 19, minute: 30, route: short, events: [reacted(9, .dog)]),
            PlannedWalk(daysAgo: 14, hour: 17, minute: 40, route: old, events: [reacted(26, .dog)]),

            // Last week: 13–7 days ago (7 reactions, 3 close calls)
            PlannedWalk(daysAgo: 13, hour: 17, minute: 45, route: old, events: [reacted(14, .dog), reacted(30, .bikeCar)]),
            PlannedWalk(daysAgo: 12, hour: 17, minute: 40, route: old, events: [reacted(5, .dog, at: balt43)]),
            PlannedWalk(daysAgo: 11, hour: 10, minute: 45, route: cedar, events: [closeCall(6, .kid)]),
            PlannedWalk(daysAgo: 10, hour: 17, minute: 35, route: old, events: [reacted(20, .dog, at: pine42)]),
            PlannedWalk(daysAgo: 9, hour: 21, minute: 0, route: short, events: [reacted(8, .dog)]),
            PlannedWalk(daysAgo: 8, hour: 17, minute: 40, route: old, events: [reacted(8, .bikeCar), closeCall(17, .dog)]),
            PlannedWalk(daysAgo: 7, hour: 19, minute: 30, route: short, events: [closeCall(1, .dog), reacted(11, .dog)]),

            // This week: 6–1 days ago (4 reactions, 4 close calls, 5 calm walks).
            // Luna has started trying the calmer Clark Park Loop.
            PlannedWalk(daysAgo: 6, hour: 17, minute: 45, route: calm, events: [closeCall(8, .dog)]),
            PlannedWalk(daysAgo: 5, hour: 17, minute: 40, route: old, events: [reacted(1, .dog), reacted(20, .dog, at: pine42)]),
            PlannedWalk(daysAgo: 4, hour: 10, minute: 30, route: cedar, events: [closeCall(9, .dog)]),
            PlannedWalk(daysAgo: 3, hour: 7, minute: 45, route: short),
            PlannedWalk(daysAgo: 3, hour: 13, minute: 0, route: cedar),
            PlannedWalk(daysAgo: 2, hour: 17, minute: 40, route: calm, events: [closeCall(14, .bikeCar)]),
            // Yesterday, the "Walk complete" screen: 6:12 PM, 31 min, 1.4 mi.
            PlannedWalk(daysAgo: 1, hour: 18, minute: 12, route: old, events: [
                reacted(7, .bikeCar, at: balt43),                       // 6:19 PM
                closeCall(13, .notSet, at: .corner(parkEntrance)),      // 6:25 PM, stayed calm
                reacted(19, .notSet, at: pine42),                       // 6:31 PM, trigger not picked yet
            ]),
        ]
    }()

    // MARK: - Setup

    /// All the data types the app saves.
    static let modelTypes: [any PersistentModel.Type] = [Walk.self, Reaction.self, Hotspot.self, DogProfile.self, SavedWalkRoute.self]

    /// Bump this when the sample data changes, so phones with the old version get the new one.
    /// (This replaces everything saved, so only bump it while all data is still sample data.)
    static let version = 2
    private static let versionKey = "sampleDataVersion"

    /// Run when the app opens: load the sample data if it's missing or outdated,
    /// otherwise slide its dates forward so it still ends yesterday.
    static func prepare(in context: ModelContext) {
        let profileCount = (try? context.fetchCount(FetchDescriptor<DogProfile>())) ?? 0
        if profileCount == 0 || UserDefaults.standard.integer(forKey: versionKey) < version {
            reload(into: context)
            UserDefaults.standard.set(version, forKey: versionKey)
        } else {
            moveDatesToEndYesterday(in: context)
            dropNearFromPlaceNames(in: context)
        }
    }

    /// Wipes everything and loads the sample data again (Profile's data test screen and
    /// the Terminal "reloadSampleData" command). Deletes each saved object one by one,
    /// so nothing already loaded on screen (like a hotspot whose status was changed)
    /// survives the reload: every hotspot comes back with its sample status.
    static func reload(into context: ModelContext) {
        for reaction in (try? context.fetch(FetchDescriptor<Reaction>())) ?? [] { context.delete(reaction) }
        for walk in (try? context.fetch(FetchDescriptor<Walk>())) ?? [] { context.delete(walk) }
        for hotspot in (try? context.fetch(FetchDescriptor<Hotspot>())) ?? [] { context.delete(hotspot) }
        for profile in (try? context.fetch(FetchDescriptor<DogProfile>())) ?? [] { context.delete(profile) }
        try? context.save()
        insertAll(into: context)
    }

    /// Older versions saved place names like "Near S 46th St & Baltimore Ave"; the app no
    /// longer shows "Near", so it's taken off saved reactions and hotspots.
    static func dropNearFromPlaceNames(in context: ModelContext) {
        var changed = false
        for reaction in (try? context.fetch(FetchDescriptor<Reaction>())) ?? [] where reaction.placeName.hasPrefix("Near ") {
            reaction.placeName.removeFirst("Near ".count)
            changed = true
        }
        for hotspot in (try? context.fetch(FetchDescriptor<Hotspot>())) ?? [] where hotspot.name.hasPrefix("Near ") {
            hotspot.name.removeFirst("Near ".count)
            changed = true
        }
        if changed { try? context.save() }
    }

    /// If the newest sample walk is older than yesterday, shift every walk and reaction forward
    /// by whole days (same times of day) so the newest walk is yesterday again.
    static func moveDatesToEndYesterday(in context: ModelContext, now: Date = .now) {
        let newest = FetchDescriptor<Walk>(sortBy: [SortDescriptor(\.startTime, order: .reverse)])
        guard let latest = (try? context.fetch(newest))?.first(where: { !$0.isRecorded }) else { return }

        let daysSince = calendar.dateComponents([.day], from: calendar.startOfDay(for: latest.startTime),
                                                to: calendar.startOfDay(for: now)).day ?? 0
        let shift = daysSince - 1
        guard shift > 0 else { return }

        // Only the sample walks move; walks recorded on this phone keep their real dates.
        func moved(_ date: Date) -> Date { calendar.date(byAdding: .day, value: shift, to: date)! }
        for walk in (try? context.fetch(FetchDescriptor<Walk>())) ?? [] where !walk.isRecorded {
            walk.startTime = moved(walk.startTime)
            walk.endTime = moved(walk.endTime)
        }
        for reaction in (try? context.fetch(FetchDescriptor<Reaction>())) ?? [] where reaction.walk?.isRecorded != true {
            reaction.time = moved(reaction.time)
        }
        try? context.save()
    }

    /// In-memory copy of the sample data for Xcode previews (nothing is saved).
    @MainActor
    static var previewContainer: ModelContainer {
        let container = try! ModelContainer(for: Schema(modelTypes),
                                            configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        insertAll(into: container.mainContext)
        return container
    }

    private static func insertAll(into context: ModelContext) {
        context.insert(DogProfile(
            name: "Luna",
            knownTriggers: [.dog, .bikeCar, .kid],
            dislikedPlaces: [baltimoreAnd43rd.name, pineAnd42nd.name]
        ))

        context.insert(Hotspot(name: baltimoreAnd43rd.name, location: baltimoreAnd43rd.coordinate,
                               reactionCount: 5, status: .consistentlyDifficult))
        context.insert(Hotspot(name: pineAnd42nd.name, location: pineAnd42nd.coordinate,
                               reactionCount: 3, status: .temporarilyStressful))

        for plan in walks {
            let start = date(daysAgo: plan.daysAgo, hour: plan.hour, minute: plan.minute)
            let end = start.addingTimeInterval(Double(plan.route.minutes) * 60)
            let path = plan.route.path
            let walk = Walk(startTime: start, endTime: end,
                            distanceMiles: (path.lengthInMiles * 100).rounded() / 100,
                            routeName: plan.route.name, route: path)
            context.insert(walk)

            for event in plan.events {
                let location: Coordinate
                let placeName: String
                switch event.spot {
                case .corner(let corner):
                    location = corner.coordinate
                    placeName = corner.name
                case .alongRoute:
                    location = path.point(atFraction: Double(event.minute) / Double(plan.route.minutes))
                    placeName = nearestCorner(to: location, in: plan.route).name
                }
                let reaction = Reaction(time: start.addingTimeInterval(Double(event.minute) * 60),
                                        location: location, placeName: placeName,
                                        kind: event.kind, trigger: event.trigger)
                context.insert(reaction)
                reaction.walk = walk
            }
        }

        try? context.save()
    }

    // MARK: - Helpers

    /// The phone's own calendar and time zone, so "yesterday" and "5–7 PM" match the phone.
    static var calendar: Calendar { .current }

    static func date(daysAgo: Int, hour: Int, minute: Int, now: Date = .now) -> Date {
        let day = calendar.date(byAdding: .day, value: -daysAgo, to: calendar.startOfDay(for: now))!
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)!
    }

    /// Every named corner above, for naming where a live reaction happened.
    static let allCorners: [Corner] = [
        baltimoreAnd45th, baltimoreAnd44th, baltimoreAnd43rd, parkEntrance, insideClarkPark,
        clarkParkSouth, clarkParkWest, clarkParkMiddle, chesterAnd42nd, baltimoreAnd42nd,
        pineAnd42nd, spruceAnd42nd, spruceAnd43rd, spruceAnd44th, spruceAnd45th, spruceAnd47th,
        baltimoreAnd46th, baltimoreAnd47th, baltimoreAnd48th, baltimoreAnd49th, cedarPark,
    ]

    /// A readable place name: the nearest corner (within about 400 m), e.g. "S 46th St & Baltimore Ave".
    static func placeName(near point: Coordinate) -> String {
        let closest = allCorners.min {
            $0.coordinate.clLocation.distance(from: point.clLocation) <
            $1.coordinate.clLocation.distance(from: point.clLocation)
        }!
        let meters = closest.coordinate.clLocation.distance(from: point.clLocation)
        if meters <= 400 { return closest.name }
        return "On the walk"
    }

    private static func nearestCorner(to point: Coordinate, in route: RoutePlan) -> Corner {
        route.corners.min {
            $0.coordinate.clLocation.distance(from: point.clLocation) <
            $1.coordinate.clLocation.distance(from: point.clLocation)
        }!
    }
}
