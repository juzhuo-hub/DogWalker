//
//  WalkController.swift
//  DogWalker
//
//  Generated with Claude Code (Anthropic's AI coding assistant).
//
//  Runs the walk that is happening right now:
//  - starts and ends the walk (and tells the watch),
//  - follows the phone's location to measure distance and record the path,
//  - saves reactions and close calls sent from the watch, at the phone's
//    location at that moment, and fills in the trigger when the watch picks one.
//

import Foundation
import SwiftData
import CoreLocation
import Observation

@Observable
final class WalkController {

    /// One recorded point on the walk.
    struct TrailPoint {
        let coordinate: Coordinate
        let time: Date
    }

    /// The walk being recorded (nil when no walk is going on).
    private(set) var walk: Walk?
    private(set) var route: SampleData.RoutePlan = SampleData.clarkParkLoop
    private(set) var distanceMeters: Double = 0
    private(set) var trail: [TrailPoint] = []
    /// Reactions and close calls logged on this walk, newest last (drawn as dots on the map).
    private(set) var reactions: [Reaction] = []

    var isActive: Bool { walk != nil }
    var startTime: Date? { walk?.startTime }
    var distanceMiles: Double { distanceMeters / 1609.344 }

    @ObservationIgnored private let context: ModelContext
    @ObservationIgnored private let connectivity: PhoneConnectivity
    @ObservationIgnored private let tracker = LocationTracker()
    /// Triggers that arrived before their reaction (can happen when messages were queued).
    @ObservationIgnored private var waitingTriggers: [UUID: Trigger] = [:]

    init(context: ModelContext, connectivity: PhoneConnectivity) {
        self.context = context
        self.connectivity = connectivity
        tracker.onUpdate = { [weak self] coordinate, time in
            self?.addTrailPoint(coordinate, time: time)
        }
        connectivity.onEvent = { [weak self] event in
            self?.handle(event)
        }
    }

    private var dogName: String {
        (try? context.fetch(FetchDescriptor<DogProfile>()).first?.name) ?? "Luna"
    }

    // MARK: - Start / end

    func start(route: SampleData.RoutePlan) {
        guard walk == nil else { return }
        let now = Date()
        let newWalk = Walk(startTime: now, endTime: now, distanceMiles: 0, routeName: route.name, route: [])
        newWalk.isRecorded = true
        context.insert(newWalk)
        try? context.save()

        self.route = route
        walk = newWalk
        distanceMeters = 0
        trail = []
        reactions = []
        tracker.start()
        connectivity.send(WalkState(isActive: true, startTime: now, dogName: dogName))
    }

    /// Saves the finished walk.
    func end() {
        guard let walk else { return }
        tracker.stop()
        walk.endTime = .now
        walk.distanceMiles = (distanceMiles * 100).rounded() / 100
        walk.route = trail.map(\.coordinate)
        try? context.save()

        self.walk = nil
        connectivity.send(WalkState(isActive: false, startTime: nil, dogName: dogName))
    }

    // MARK: - Location

    private func addTrailPoint(_ coordinate: Coordinate, time: Date) {
        guard walk != nil else { return }
        if let last = trail.last {
            let meters = last.coordinate.clLocation.distance(from: coordinate.clLocation)
            // Ignore tiny GPS jitter while standing still.
            guard meters >= 3 else { return }
            distanceMeters += meters
        }
        trail.append(TrailPoint(coordinate: coordinate, time: time))
    }

    /// Where the phone was at a given time on the current walk.
    private func phoneLocation(at time: Date) -> Coordinate {
        if let closest = trail.min(by: { abs($0.time.timeIntervalSince(time)) < abs($1.time.timeIntervalSince(time)) }) {
            return closest.coordinate
        }
        if let current = tracker.currentLocation { return current }
        return route.path.first ?? SampleData.baltimoreAnd45th.coordinate
    }

    // MARK: - Messages from the watch

    private func handle(_ event: WatchEvent) {
        switch event {
        case let .reaction(id, kindText, time):
            guard let kind = ReactionKind(rawValue: kindText) else { return }
            logReaction(id: id, kind: kind, time: time)
        case let .trigger(id, triggerText):
            guard let trigger = Trigger(rawValue: triggerText) else { return }
            setTrigger(trigger, forReaction: id)
        }
    }

    private func logReaction(id: UUID, kind: ReactionKind, time: Date) {
        // The same tap can arrive twice if a message was re-sent; only save it once.
        guard findReaction(id) == nil else { return }

        let targetWalk: Walk
        let location: Coordinate
        if let walk, time >= walk.startTime.addingTimeInterval(-60) {
            targetWalk = walk
            location = phoneLocation(at: time)
        } else if let pastWalk = recordedWalk(containing: time) {
            // Arrived late (the watch was out of reach): estimate where on that walk it happened.
            targetWalk = pastWalk
            let length = pastWalk.endTime.timeIntervalSince(pastWalk.startTime)
            let fraction = length > 0 ? time.timeIntervalSince(pastWalk.startTime) / length : 1
            location = pastWalk.route.point(atFraction: fraction)
        } else {
            return   // not during any walk we know about
        }

        let reaction = Reaction(time: time, location: location, placeName: SampleData.placeName(near: location),
                                kind: kind, trigger: waitingTriggers.removeValue(forKey: id) ?? .notSet)
        reaction.watchID = id
        context.insert(reaction)
        reaction.walk = targetWalk
        try? context.save()

        if targetWalk === walk {
            reactions.append(reaction)
        }
    }

    private func setTrigger(_ trigger: Trigger, forReaction id: UUID) {
        if let reaction = findReaction(id) {
            reaction.trigger = trigger
            try? context.save()
        } else {
            waitingTriggers[id] = trigger
        }
    }

    private func findReaction(_ id: UUID) -> Reaction? {
        if let match = reactions.first(where: { $0.watchID == id }) { return match }
        let all = (try? context.fetch(FetchDescriptor<Reaction>())) ?? []
        return all.first { $0.watchID == id }
    }

    private func recordedWalk(containing time: Date) -> Walk? {
        let walks = (try? context.fetch(FetchDescriptor<Walk>())) ?? []
        return walks.first {
            $0.isRecorded && time >= $0.startTime.addingTimeInterval(-60) && time <= $0.endTime.addingTimeInterval(60)
        }
    }
}

// MARK: - Location tracker

/// Thin wrapper around Core Location that reports each new location of the phone.
final class LocationTracker: NSObject, CLLocationManagerDelegate {
    var onUpdate: ((Coordinate, Date) -> Void)?
    private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = 3          // meters
        manager.activityType = .fitness
    }

    var currentLocation: Coordinate? {
        manager.location.map { Coordinate(latitude: $0.coordinate.latitude, longitude: $0.coordinate.longitude) }
    }

    func start() {
        manager.requestWhenInUseAuthorization()   // asks the first time only
        manager.startUpdatingLocation()
    }

    func stop() {
        manager.stopUpdatingLocation()
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let points = locations
            .filter { $0.horizontalAccuracy >= 0 && $0.horizontalAccuracy <= 50 }   // skip poor fixes
            .map { (Coordinate(latitude: $0.coordinate.latitude, longitude: $0.coordinate.longitude), $0.timestamp) }
        Task { @MainActor in
            for (coordinate, time) in points { self.onUpdate?(coordinate, time) }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // Keep going; Core Location retries on its own.
    }
}
