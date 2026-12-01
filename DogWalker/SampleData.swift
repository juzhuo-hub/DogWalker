//
//  SampleData.swift
//  DogWalker
//
//  Generated with Claude Code (Anthropic's AI coding assistant).
//
//  Realistic starter data for Luna in West Philadelphia (around Clark Park),
//  matching the numbers in our Figma screenshots:
//    - one walk a day from Tue Oct 6 to Tue Nov 10, 2026
//    - reactions per week: 9, 8, 7, 7, 4  (down 55%)
//    - close calls per week: 1, 1, 2, 3, 4  (going up)
//    - most reactions between 5 and 7 PM
//    - triggers about 70% dogs, 20% bikes/cars, 10% kids
//    - hotspots: Baltimore Ave & 43rd St (5 reactions),
//                Pine St & 42nd St (3 reactions)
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
    static let clarkParkSouth   = Corner("Clark Park (south lawn)", 39.9466, -75.2118)
    static let chesterAnd42nd   = Corner("S 42nd St & Chester Ave", 39.9482, -75.2073)
    static let baltimoreAnd42nd = Corner("S 42nd St & Baltimore Ave", 39.9497, -75.2074)
    static let pineAnd42nd      = Corner("Pine St & 42nd St", 39.9510, -75.2076)
    static let spruceAnd42nd    = Corner("S 42nd St & Spruce St", 39.9520, -75.2074)
    static let spruceAnd43rd    = Corner("S 43rd St & Spruce St", 39.9523, -75.2095)
    static let spruceAnd44th    = Corner("S 44th St & Spruce St", 39.9525, -75.2114)
    static let spruceAnd45th    = Corner("S 45th St & Spruce St", 39.9528, -75.2134)
    static let baltimoreAnd46th = Corner("S 46th St & Baltimore Ave", 39.9486, -75.2151)
    static let baltimoreAnd47th = Corner("S 47th St & Baltimore Ave", 39.9485, -75.2171)
    static let baltimoreAnd48th = Corner("S 48th St & Baltimore Ave", 39.9483, -75.2192)
    static let baltimoreAnd49th = Corner("S 49th St & Baltimore Ave", 39.9481, -75.2214)
    static let cedarPark        = Corner("Cedar Park", 39.9476, -75.2224)

    // MARK: - Routes

    struct RoutePlan {
        let name: String
        let minutes: Int        // typical walk length
        let corners: [Corner]
        var path: [Coordinate] { corners.map(\.coordinate) }
    }

    /// Main evening loop (about 1.4 mi). Passes both hotspots.
    static let clarkParkLoop = RoutePlan(name: "Clark Park Loop", minutes: 31, corners: [
        baltimoreAnd45th, baltimoreAnd44th, baltimoreAnd43rd, parkEntrance, insideClarkPark,
        parkEntrance, chesterAnd42nd, baltimoreAnd42nd, pineAnd42nd, spruceAnd42nd,
        spruceAnd43rd, spruceAnd44th, spruceAnd45th, baltimoreAnd45th,
    ])

    /// Short loop through the park (about 0.6 mi) for mornings and late nights.
    static let parkLoop = RoutePlan(name: "Clark Park Short Loop", minutes: 14, corners: [
        baltimoreAnd45th, baltimoreAnd44th, baltimoreAnd43rd, parkEntrance,
        insideClarkPark, clarkParkSouth, baltimoreAnd45th,
    ])

    /// Weekend out-and-back along Baltimore Ave to Cedar Park (about 1 mi).
    static let cedarParkWalk = RoutePlan(name: "Cedar Park Walk", minutes: 24, corners: [
        baltimoreAnd45th, baltimoreAnd46th, baltimoreAnd47th, baltimoreAnd48th, baltimoreAnd49th,
        cedarPark,
        baltimoreAnd49th, baltimoreAnd48th, baltimoreAnd47th, baltimoreAnd46th, baltimoreAnd45th,
    ])

    // MARK: - The walk plan

    /// Where a reaction happened: a named hotspot, or wherever Luna was on the route at that minute.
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
        let day: Int             // 0 = Tue Oct 6, 35 = Tue Nov 10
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
        let loop = clarkParkLoop, short = parkLoop, cedar = cedarParkWalk
        let balt43 = Spot.corner(baltimoreAnd43rd)
        let pine42 = Spot.corner(pineAnd42nd)
        return [
            // Week 1: Oct 6–13 (9 reactions, 1 close call)
            PlannedWalk(day: 0, hour: 17, minute: 40, route: loop, events: [reacted(9, .dog), reacted(26, .dog)]),
            PlannedWalk(day: 1, hour: 17, minute: 35, route: loop, events: [reacted(4, .dog, at: balt43)]),
            PlannedWalk(day: 2, hour: 7, minute: 45, route: short, events: [reacted(10, .dog)]),
            PlannedWalk(day: 3, hour: 17, minute: 45, route: loop, events: [reacted(12, .bikeCar), closeCall(25, .dog)]),
            PlannedWalk(day: 4, hour: 10, minute: 30, route: cedar, events: [reacted(5, .kid), reacted(17, .dog)]),
            PlannedWalk(day: 5, hour: 13, minute: 0, route: cedar, events: [reacted(8, .dog)]),
            PlannedWalk(day: 6, hour: 19, minute: 30, route: short, events: [reacted(7, .dog)]),
            PlannedWalk(day: 7, hour: 17, minute: 40, route: loop),

            // Week 2: Oct 14–20 (8 reactions, 1 close call)
            PlannedWalk(day: 8, hour: 17, minute: 40, route: loop, events: [reacted(10, .dog), reacted(24, .dog)]),
            PlannedWalk(day: 9, hour: 17, minute: 50, route: loop, events: [closeCall(14, .dog)]),
            PlannedWalk(day: 10, hour: 17, minute: 40, route: loop, events: [reacted(5, .dog, at: balt43)]),
            PlannedWalk(day: 11, hour: 10, minute: 15, route: cedar, events: [reacted(13, .dog)]),
            PlannedWalk(day: 12, hour: 13, minute: 30, route: cedar, events: [reacted(4, .bikeCar), reacted(19, .dog)]),
            PlannedWalk(day: 13, hour: 21, minute: 15, route: short, events: [reacted(12, .dog)]),
            PlannedWalk(day: 14, hour: 17, minute: 40, route: loop, events: [reacted(16, .bikeCar)]),

            // Week 3: Oct 21–27 (7 reactions, 2 close calls)
            PlannedWalk(day: 15, hour: 17, minute: 40, route: loop, events: [reacted(13, .dog)]),
            PlannedWalk(day: 16, hour: 19, minute: 45, route: short, events: [reacted(2, .kid)]),
            PlannedWalk(day: 17, hour: 17, minute: 40, route: loop, events: [reacted(4, .dog, at: balt43), reacted(28, .dog)]),
            PlannedWalk(day: 18, hour: 13, minute: 15, route: cedar, events: [reacted(9, .kid)]),
            PlannedWalk(day: 19, hour: 17, minute: 30, route: loop, events: [closeCall(13, .bikeCar)]),
            PlannedWalk(day: 20, hour: 17, minute: 40, route: loop, events: [closeCall(10, .dog), reacted(15, .bikeCar)]),
            PlannedWalk(day: 21, hour: 19, minute: 30, route: short, events: [reacted(9, .dog)]),

            // Week 4: Oct 28–Nov 3 (7 reactions, 3 close calls)
            PlannedWalk(day: 22, hour: 19, minute: 30, route: short, events: [closeCall(1, .dog), reacted(11, .dog)]),
            PlannedWalk(day: 23, hour: 17, minute: 45, route: loop, events: [reacted(14, .dog), reacted(30, .bikeCar)]),
            PlannedWalk(day: 24, hour: 17, minute: 40, route: loop, events: [reacted(5, .dog, at: balt43)]),
            PlannedWalk(day: 25, hour: 10, minute: 45, route: cedar, events: [closeCall(6, .kid)]),
            PlannedWalk(day: 26, hour: 17, minute: 35, route: loop, events: [reacted(20, .dog, at: pine42)]),
            PlannedWalk(day: 27, hour: 21, minute: 0, route: short, events: [reacted(8, .dog)]),
            PlannedWalk(day: 28, hour: 17, minute: 40, route: loop, events: [reacted(8, .bikeCar), closeCall(17, .dog)]),

            // Week 5: Nov 4–10 (4 reactions, 4 close calls, 5 calm walks)
            PlannedWalk(day: 29, hour: 17, minute: 40, route: loop, events: [closeCall(8, .dog)]),
            PlannedWalk(day: 30, hour: 17, minute: 45, route: loop),
            PlannedWalk(day: 31, hour: 17, minute: 40, route: loop, events: [reacted(1, .dog), reacted(20, .dog, at: pine42)]),
            PlannedWalk(day: 32, hour: 10, minute: 30, route: cedar, events: [closeCall(9, .dog)]),
            PlannedWalk(day: 33, hour: 13, minute: 0, route: cedar),
            PlannedWalk(day: 34, hour: 17, minute: 40, route: loop, events: [closeCall(14, .bikeCar)]),
            // Tue Nov 10, the "Walk complete" screen: 6:12 PM, 31 min, 1.4 mi.
            PlannedWalk(day: 35, hour: 18, minute: 12, route: loop, events: [
                reacted(7, .bikeCar, at: balt43),                       // 6:19 PM
                closeCall(13, .notSet, at: .corner(parkEntrance)),      // 6:25 PM, stayed calm
                reacted(19, .notSet, at: pine42),                       // 6:31 PM, trigger not picked yet
            ]),
        ]
    }()

    // MARK: - Loading

    /// All the data types the app saves.
    static let modelTypes: [any PersistentModel.Type] = [Walk.self, Reaction.self, Hotspot.self, DogProfile.self]

    /// In-memory copy of the sample data for Xcode previews (nothing is saved).
    @MainActor
    static var previewContainer: ModelContainer {
        let container = try! ModelContainer(for: Schema(modelTypes),
                                            configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        insertAll(into: container.mainContext)
        return container
    }

    /// Adds the sample data the first time the app runs (when there's no dog profile yet).
    static func loadIfEmpty(into context: ModelContext) {
        let profileCount = (try? context.fetchCount(FetchDescriptor<DogProfile>())) ?? 0
        if profileCount == 0 {
            insertAll(into: context)
        }
    }

    /// Wipes everything and loads the sample data again (used by the test screen).
    static func reload(into context: ModelContext) {
        try? context.delete(model: Reaction.self)
        try? context.delete(model: Walk.self)
        try? context.delete(model: Hotspot.self)
        try? context.delete(model: DogProfile.self)
        insertAll(into: context)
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
            let start = date(day: plan.day, hour: plan.hour, minute: plan.minute)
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
                    placeName = "Near " + nearestCorner(to: location, in: plan.route).name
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

    /// Times are Philadelphia local time. Day 0 is Tuesday, October 6, 2026.
    static let calendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "America/New_York")!
        return cal
    }()

    static let firstDay = calendar.date(from: DateComponents(year: 2026, month: 10, day: 6))!

    static func date(day: Int, hour: Int, minute: Int) -> Date {
        let dayStart = calendar.date(byAdding: .day, value: day, to: firstDay)!
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: dayStart)!
    }

    private static func nearestCorner(to point: Coordinate, in route: RoutePlan) -> Corner {
        route.corners.min {
            $0.coordinate.clLocation.distance(from: point.clLocation) <
            $1.coordinate.clLocation.distance(from: point.clLocation)
        }!
    }
}
