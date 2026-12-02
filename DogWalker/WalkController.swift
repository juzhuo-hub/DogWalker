//
//  WalkController.swift
//  DogWalker
//
//  Generated with Claude Code (Anthropic's AI coding assistant).
//
//  Runs the walk that is happening right now:
//  - starts and ends the walk (and tells the watch),
//  - follows the phone's location to measure distance and record the path,
//    skipping readings that can't be real (see `addReading`),
//  - saves reactions and close calls sent from the watch, at the phone's
//    location at that moment, and fills in the trigger when the watch picks one,
//  - tidies up a walk that was left open because the app was closed mid-walk.
//

import Foundation
import SwiftData
import CoreLocation
import Observation
import os

nonisolated private let log = Logger(subsystem: "com.juliazhuo.DogWalker", category: "walk")

@Observable
final class WalkController {

    /// One location reading during the walk.
    struct TrailPoint {
        let coordinate: Coordinate
        let time: Date
    }

    // Rules for which location readings count.
    /// Readings less accurate than this (in meters) are skipped.
    static let worstAccuracy = 30.0
    /// Moving faster than this between readings (meters per second, about 9 mph)
    /// isn't walking, so it's a GPS jump and doesn't add distance.
    static let fastestWalkingSpeed = 4.0
    /// Moves shorter than this (meters) are GPS jitter while standing still.
    static let smallestMove = 3.0

    /// The walk being recorded (nil when no walk is going on).
    private(set) var walk: Walk?
    private(set) var route: SampleData.RoutePlan = SampleData.clarkParkLoop
    private(set) var distanceMeters: Double = 0
    /// The path walked so far (good readings only).
    private(set) var trail: [TrailPoint] = []
    /// Where the phone is right now (the blue dot), from the latest good reading.
    private(set) var currentLocation: Coordinate?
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
    @ObservationIgnored private var skippedFirstReading = false
    /// The last reading distance was measured from.
    @ObservationIgnored private var lastReading: TrailPoint?
    @ObservationIgnored private var latestReading: TrailPoint?
    @ObservationIgnored private var lastProgressSave = Date.distantPast

    init(context: ModelContext, connectivity: PhoneConnectivity) {
        self.context = context
        self.connectivity = connectivity
        tracker.onUpdate = { [weak self] reading in
            self?.addReading(reading)
        }
        connectivity.onEvent = { [weak self] event in
            self?.handle(event)
        }
        finishWalksLeftOpen()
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
        newWalk.inProgress = true
        context.insert(newWalk)
        try? context.save()

        self.route = route
        walk = newWalk
        distanceMeters = 0
        trail = []
        reactions = []
        currentLocation = nil
        skippedFirstReading = false
        lastReading = nil
        latestReading = nil
        tracker.start()
        connectivity.send(WalkState(isActive: true, startTime: now, dogName: dogName))
    }

    /// Saves the finished walk.
    func end() {
        guard let walk else { return }
        tracker.stop()
        saveProgress(of: walk)
        walk.inProgress = false
        try? context.save()
        let summary = walk.reactions.sorted { $0.time < $1.time }
            .map { "\($0.kind.rawValue) (\($0.trigger.rawValue)) at \($0.placeName)" }.joined(separator: "; ")
        log.info("Saved walk: \(walk.distanceMiles) mi, \(walk.durationMinutes) min, \(walk.route.count) points. \(summary, privacy: .public)")

        self.walk = nil
        currentLocation = nil
        connectivity.send(WalkState(isActive: false, startTime: nil, dogName: dogName))
    }

    /// Copies the time, distance and path so far into the saved walk.
    private func saveProgress(of walk: Walk) {
        walk.endTime = .now
        walk.distanceMiles = (distanceMiles * 100).rounded() / 100
        walk.route = trail.map(\.coordinate)
        try? context.save()
        lastProgressSave = .now
    }

    /// If the app was closed during a walk, that walk is still marked "in progress".
    /// Close it at its last saved point, or delete it if nothing was recorded.
    private func finishWalksLeftOpen() {
        let walks = (try? context.fetch(FetchDescriptor<Walk>())) ?? []
        // (Walks recorded before `inProgress` existed show up as zero-length instead.)
        for open in walks where open.inProgress || (open.isRecorded && open.endTime == open.startTime) {
            open.inProgress = false
            if open.reactions.isEmpty && open.distanceMiles < 0.01 {
                context.delete(open)
            } else if let lastReaction = open.reactions.map(\.time).max(), lastReaction > open.endTime {
                open.endTime = lastReaction
            }
            log.info("Closed a walk left open when the app quit")
        }
        try? context.save()
    }

    // MARK: - Location

    private func addReading(_ reading: LocationTracker.Reading) {
        guard let walk else { return }

        // Skip poor accuracy and old cached readings (e.g. where the phone was hours ago).
        guard reading.accuracy >= 0, reading.accuracy <= Self.worstAccuracy else {
            log.info("Skipped reading: poor accuracy \(reading.accuracy) m")
            return
        }
        guard reading.time >= walk.startTime.addingTimeInterval(-5),
              Date.now.timeIntervalSince(reading.time) < 15 else {
            log.info("Skipped reading: old cached location")
            return
        }

        let point = TrailPoint(coordinate: reading.coordinate, time: reading.time)
        currentLocation = point.coordinate   // the blue dot always shows the latest good reading
        latestReading = point

        // The first reading after starting is often stale or rough, so it doesn't count toward distance.
        guard skippedFirstReading else {
            skippedFirstReading = true
            log.info("Skipped first reading for distance")
            return
        }
        guard let previous = lastReading else {
            lastReading = point
            trail.append(point)
            return
        }

        let meters = previous.coordinate.clLocation.distance(from: point.coordinate.clLocation)
        guard meters >= Self.smallestMove else { return }
        let seconds = point.time.timeIntervalSince(previous.time)
        let speed = seconds > 0 ? meters / seconds : .infinity
        lastReading = point

        if speed > Self.fastestWalkingSpeed {
            // Impossible jump: start measuring again from here without adding the jump.
            log.info("Skipped jump of \(Int(meters)) m in \(seconds, format: .fixed(precision: 1)) s")
            return
        }
        distanceMeters += meters
        trail.append(point)

        // Save progress every 30 seconds, so a closed app doesn't lose the whole walk.
        if Date.now.timeIntervalSince(lastProgressSave) > 30 {
            saveProgress(of: walk)
        }
    }

    /// Where the phone was at a given time on the current walk.
    private func phoneLocation(at time: Date) -> Coordinate {
        let readings = trail + [latestReading].compactMap { $0 }
        if let closest = readings.min(by: { abs($0.time.timeIntervalSince(time)) < abs($1.time.timeIntervalSince(time)) }) {
            return closest.coordinate
        }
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
            location = pastWalk.route.isEmpty ? (route.path.first ?? SampleData.baltimoreAnd45th.coordinate)
                                              : pastWalk.route.point(atFraction: fraction)
        } else {
            log.info("Ignored a reaction that was not during any walk")
            return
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
        log.info("Saved \(kind.rawValue, privacy: .public) at \(location.latitude), \(location.longitude) (\(reaction.placeName, privacy: .public))")
    }

    private func setTrigger(_ trigger: Trigger, forReaction id: UUID) {
        if let reaction = findReaction(id) {
            reaction.trigger = trigger
            try? context.save()
            log.info("Set trigger \(trigger.rawValue, privacy: .public) on reaction at \(reaction.placeName, privacy: .public)")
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

/// Thin wrapper around Core Location that reports each new location reading of the phone.
final class LocationTracker: NSObject, CLLocationManagerDelegate {
    nonisolated struct Reading {
        let coordinate: Coordinate
        let time: Date
        let accuracy: Double   // meters; negative means "no fix"
    }

    var onUpdate: ((Reading) -> Void)?
    private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = kCLDistanceFilterNone
        manager.activityType = .fitness
    }

    func start() {
        manager.requestWhenInUseAuthorization()   // asks the first time only
        manager.startUpdatingLocation()           // begins as soon as permission is given
    }

    func stop() {
        manager.stopUpdatingLocation()
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let readings = locations.map {
            Reading(coordinate: Coordinate(latitude: $0.coordinate.latitude, longitude: $0.coordinate.longitude),
                    time: $0.timestamp, accuracy: $0.horizontalAccuracy)
        }
        Task { @MainActor in
            for reading in readings { self.onUpdate?(reading) }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // Keep going; Core Location retries on its own.
    }
}
