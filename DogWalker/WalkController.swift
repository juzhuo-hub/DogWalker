//
//  WalkController.swift
//  DogWalker
//
//  Generated with Claude Code (Anthropic's AI coding assistant).
//
//  Runs the walk that is happening right now:
//  - starts and ends the walk (and tells the watch). The watch's End walk ends it
//    the same way, and gets back a short summary for its "Walk saved" screen,
//  - follows the phone's location to measure distance and record the path,
//    skipping readings that can't be real (see `addReading`),
//  - saves reactions and close calls sent from the watch, at the phone's
//    location at that moment, and fills in the trigger when the watch picks one,
//  - tidies up a walk that was left open because the app was closed mid-walk,
//  - warns (phone banner + watch) when the walk nears a hotspot, once per hotspot,
//  - after "Reacted", right away asks "Keep walking or Head home?" (watch and
//    phone; Keep walking if nothing is picked within 10 seconds) while an arrow
//    points away from the reaction. Keep walking finds a way back onto the rest
//    of the planned route that leads away from the trigger and avoids the
//    reaction spot and active hotspots; Head home finds a calmer way home
//    (EscapeRoute.swift). The watch's arrow follows the next turn as the walker moves,
//  - when the calmer way home reaches home, says "You're home" (watch and
//    phone) with an End walk button, instead of the walk carrying on,
//  - in Demo mode (Profile), takes its location from DemoWalker.swift instead of
//    GPS: same readings, same rules, so everything above works the same.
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
    /// Extra meters allowed on top of walking speed, so two readings that arrive a
    /// split second apart (or a little GPS wobble) aren't mistaken for a jump.
    static let jumpSlack = 10.0
    /// Moves shorter than this (meters) are GPS jitter while standing still.
    static let smallestMove = 3.0
    /// How many readings in a row must agree on a new place before we believe we moved there.
    static let readingsToConfirmNewPlace = 3

    /// The walk being recorded (nil when no walk is going on).
    private(set) var walk: Walk?
    private(set) var route: SampleData.RoutePlan = SampleData.clarkParkLoop
    private(set) var distanceMeters: Double = 0
    /// The path walked so far (good readings only).
    private(set) var trail: [TrailPoint] = []
    /// Where the phone is right now (the blue dot), from the latest good reading.
    private(set) var currentLocation: Coordinate?
    private var deviceHeading: Double?
    private var travelCourse: Double?
    var facingDirection: Double? { deviceHeading ?? travelCourse ?? heading }

    /// Reactions and close calls logged on this walk, newest last (drawn as dots on the map).
    private(set) var reactions: [Reaction] = []

    /// The walk that just ended, shown on the Walk complete screen until "Save walk".
    private(set) var finishedWalk: Walk?

    /// The hotspot we just warned about (shown as a banner on the phone), if any.
    private(set) var hotspotWarning: HotspotAlert?

    /// The calmer way home after a reaction.
    struct Escape {
        /// Where the reaction happened, and its place name ("Baltimore Ave & 43rd St").
        let reaction: Coordinate
        let placeName: String
        /// The reaction's id from the watch (nil for Terminal test taps).
        var reactionID: UUID? = nil
        /// Where this path ends: home, or back onto the planned route ("Keep walking").
        var arrival: EscapePlanner.Arrival = .home
        /// Apple Maps path home; nil while it's being worked out, or if directions failed.
        var route: EscapeRoute?
        /// True if Apple Maps couldn't give directions (the watch shows a "walk away" arrow).
        var directionsFailed = false
        /// Progress along `route`, in meters.
        var along = 0.0
        /// What the watch shows right now.
        var guidance: Guidance?

        /// The place to say we're avoiding: "S 45th St & Baltimore Ave".
        var avoidName: String {
            placeName == "On the walk" ? "the reaction spot" : placeName
        }
    }
    /// Set from a "Reacted" until the walker gets home (or the walk ends).
    private(set) var escape: Escape?

    /// The path still planned for this walk, drawn on the map: the chosen route, or
    /// after "Keep walking", the way back onto it plus the rest of it.
    private(set) var plannedPath: [Coordinate] = []
    /// The reaction whose "Keep walking or Head home?" is being asked right now (phone card).
    private(set) var askingNextStep: UUID?
    /// When the question picks Keep walking by itself (for the countdown).
    private(set) var nextStepDeadline: Date?
    /// Seconds to answer before Keep walking is picked.
    static let choiceSeconds = 10.0
    /// True once the calmer way home reached home ("You're home").
    private(set) var arrivedHome = false
    /// The walk that just ended, summed up for the watch's "Walk saved" screen.
    @ObservationIgnored private var lastSaved: WalkSaved?

    var isActive: Bool { walk != nil }
    var startTime: Date? { walk?.startTime }
    var distanceMiles: Double { distanceMeters / 1609.344 }

    @ObservationIgnored private let context: ModelContext
    @ObservationIgnored private let connectivity: PhoneConnectivity
    @ObservationIgnored private let tracker = LocationTracker()
    /// Set while a Demo mode walk is going on (then `tracker` stays off).
    @ObservationIgnored private var demo: DemoWalker?
    /// True if this walk is a Demo mode walk.
    var isDemo: Bool { demo != nil }
    /// Triggers that arrived before their reaction (can happen when messages were queued).
    @ObservationIgnored private var waitingTriggers: [UUID: String] = [:]
    @ObservationIgnored private var skippedFirstReading = false
    /// The last accepted reading: where we believe the phone is, and what distance is measured from.
    @ObservationIgnored private var lastGood: TrailPoint?
    /// When a reading last agreed with `lastGood`, and when `lastGood` last actually moved.
    @ObservationIgnored private var lastAgreed = Date.distantPast
    @ObservationIgnored private var lastMoved = Date.distantPast
    /// Readings that disagree with `lastGood` but agree with each other (a possible new place).
    @ObservationIgnored private var otherPlace: (first: TrailPoint, last: TrailPoint, count: Int)?
    @ObservationIgnored private var lastProgressSave = Date.distantPast

    // Hotspot warnings
    /// Hotspots worth a warning (see HotspotAlerts.swift), worked out when the walk starts.
    @ObservationIgnored private var alerts: [HotspotAlert] = []
    /// Names of the hotspots already warned about on this walk (each one warns only once).
    @ObservationIgnored private var warnedHotspots: Set<String> = []
    /// The warning sent to the watch, and when (it's sent for a minute, then dropped).
    @ObservationIgnored private var watchWarning: HotspotWarning?
    @ObservationIgnored private var bannerShownAt = Date.distantPast
    /// How long the phone banner stays up.
    static let bannerSeconds = 20.0

    // Escape route
    @ObservationIgnored private var planning: Task<Void, Never>?
    @ObservationIgnored private var readingsOffRoute = 0
    @ObservationIgnored private var lastPlanned = Date.distantPast
    /// The planned route still ahead, and how far along it the walker is (meters).
    @ObservationIgnored private var progressRoute = EscapeRoute(path: [], maneuvers: [])
    @ObservationIgnored private var plannedAlong = 0.0
    /// The latest reaction on this walk (used if the escape already finished before a choice).
    @ObservationIgnored private var lastReaction: (spot: Coordinate, placeName: String, id: UUID?)?
    /// The reaction whose "Keep walking / Head home" was answered (first answer wins).
    @ObservationIgnored private var decidedReaction: UUID?
    /// After "Keep walking": the part of the planned route after the join point.
    @ObservationIgnored private var rejoinRemainder: [Coordinate] = []
    /// Picks Keep walking when nobody answers in time.
    @ObservationIgnored private var defaultChoice: Task<Void, Never>?
    /// What the watch was last told, so we only send when something changed.
    @ObservationIgnored private var lastSentState: WalkState?

    init(context: ModelContext, connectivity: PhoneConnectivity) {
        self.context = context
        self.connectivity = connectivity
        tracker.onHeading = { [weak self] degrees in
            guard let self, self.isActive else { return }
            self.deviceHeading = degrees
            self.sendStateToWatch()
        }
        tracker.onUpdate = { [weak self] reading in
            guard self?.demo == nil else { return }   // demo walks ignore real GPS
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
        lastSaved = nil
        distanceMeters = 0
        deviceHeading = nil
        travelCourse = nil
        trail = []
        reactions = []
        currentLocation = nil
        skippedFirstReading = false
        lastGood = nil
        otherPlace = nil
        warnedHotspots = []
        watchWarning = nil
        hotspotWarning = nil
        planning?.cancel()
        escape = nil
        plannedPath = route.path
        progressRoute = EscapeRoute(plannedPath: route.path)
        plannedAlong = 0
        lastReaction = nil
        decidedReaction = nil
        askingNextStep = nil
        nextStepDeadline = nil
        defaultChoice?.cancel()
        arrivedHome = false
        rejoinRemainder = []
        refreshAlerts()
        if DemoWalker.isEnabled {
            let walker = DemoWalker()
            walker.onUpdate = { [weak self] reading in self?.addReading(reading) }
            demo = walker
            tracker.startHeading()
            walker.start(along: route.path, speedMultiplier: DemoWalker.speedMultiplier)
            log.info("Demo walk at \(DemoWalker.speedMultiplier)x")
        } else {
            tracker.start()
        }
        sendStateToWatch()
    }

    /// Saves the finished walk.
    func end() {
        guard let walk else { return }
        tracker.stop()
        demo?.stop()
        demo = nil
        saveProgress(of: walk)
        walk.inProgress = false
        try? context.save()
        let summary = walk.reactions.sorted { $0.time < $1.time }
            .map { "\($0.kind.rawValue) (\($0.trigger.rawValue)) at \($0.placeName)" }.joined(separator: "; ")
        log.info("Saved walk: \(walk.distanceMiles) mi, \(walk.durationMinutes) min, \(walk.route.count) points. \(summary, privacy: .public)")

        finishedWalk = walk
        lastSaved = WalkSaved(startTime: walk.startTime, endTime: walk.endTime, miles: walk.distanceMiles,
                              reactions: walk.reactions.filter { $0.kind == .reacted }.count,
                              closeCalls: walk.reactions.filter { $0.kind == .closeCall }.count)
        self.walk = nil
        currentLocation = nil
        planning?.cancel()
        defaultChoice?.cancel()
        escape = nil
        askingNextStep = nil
        nextStepDeadline = nil
        arrivedHome = false
        hotspotWarning = nil
        watchWarning = nil
        sendStateToWatch()
    }

    /// Closes the Walk complete screen (back to Home).
    func closeSummary() {
        finishedWalk = nil
    }

    private var plannedGuidance: Guidance? {
        guard progressRoute.length > 0 else { return nil }
        let instruction = progressRoute.guidance(atAlong: plannedAlong)
        if instruction.symbol == "arrow.up", let reference = heading ?? deviceHeading {
            let here = Geo.point(atAlong: plannedAlong, in: progressRoute)
            let ahead = Geo.point(atAlong: plannedAlong + 10, in: progressRoute)
            var alignment = Geo.walkingCue(turn: Geo.signedTurn(from: reference, to: Geo.bearing(from: here, to: ahead)),
                                           detail: "Now")
            if alignment.symbol != "arrow.up" {
                alignment.nextStep = instruction.nextStep
                return alignment
            }
        }
        return instruction
    }

    /// Tells the watch the walk state, with the latest hotspot warning and next turn.
    /// Only sends when something changed (location readings come every second or two).
    private func sendStateToWatch() {
        if let warning = watchWarning, Date.now.timeIntervalSince(warning.time) > 60 {
            watchWarning = nil   // old news: the watch has had a minute to get it
        }
        let state = WalkState(isActive: walk != nil, startTime: walk?.startTime, dogName: dogName,
                              warning: walk == nil ? nil : watchWarning,
                              guidance: walk == nil ? nil : (escape == nil ? plannedGuidance : escape?.guidance),
                              decidedReaction: walk == nil ? nil : decidedReaction?.uuidString,
                              atHome: walk != nil && arrivedHome,
                              triggers: triggerChoices,
                              saved: walk == nil ? lastSaved : nil)
        guard state != lastSentState else { return }
        lastSentState = state
        connectivity.send(state)
    }

    /// The watch's trigger picker: the four standard triggers plus any added in setup.
    private var triggerChoices: [String] {
        let custom = (try? context.fetch(FetchDescriptor<DogProfile>()).first?.customTriggers) ?? []
        return Trigger.choices.map(\.rawValue) + custom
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
        log.debug("Reading \(reading.coordinate.latitude), \(reading.coordinate.longitude) ±\(Int(reading.accuracy)) m")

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
        if let course = reading.course, course >= 0 { travelCourse = course }
        let point = TrailPoint(coordinate: reading.coordinate, time: reading.time)

        // The first reading after starting is often stale or rough, so it doesn't count.
        guard skippedFirstReading else {
            skippedFirstReading = true
            currentLocation = point.coordinate   // still show it until a good reading arrives
            log.info("Skipped first reading")
            return
        }

        guard let previous = lastGood else {
            accept(point, addingMeters: 0)
            return
        }

        // A reading we could have walked to since the last good one: count it.
        if Self.couldWalk(from: previous, to: point) {
            lastAgreed = point.time
            let meters = previous.coordinate.clLocation.distance(from: point.coordinate.clLocation)
            if meters >= Self.smallestMove {   // smaller moves are jitter; keep measuring from `previous`
                accept(point, addingMeters: meters)
            }
            return
        }

        // Otherwise it's a jump. It never adds distance, and we keep measuring from the
        // last good reading, so one odd reading can't throw off the next ones.
        if let place = otherPlace, Self.couldWalk(from: place.last, to: point) {
            otherPlace = (place.first, point, place.count + 1)
        } else {
            otherPlace = (point, point, 1)
        }
        guard let place = otherPlace, place.count >= Self.readingsToConfirmNewPlace else {
            log.info("Skipped jump to \(point.coordinate.latitude), \(point.coordinate.longitude)")
            return
        }
        // Several readings agree on a new place. Move there (still without adding the jump) if:
        //  - readings near the old place have stopped (the phone really is somewhere else), or
        //  - two places keep alternating (two location sources in the Simulator) and only
        //    the new one is moving: follow the one that's walking.
        let oldPlaceStopped = point.time.timeIntervalSince(lastAgreed) > 5
        let newPlaceIsMoving = place.first.coordinate.clLocation.distance(from: place.last.coordinate.clLocation) >= 10
        let oldPlaceIsStill = point.time.timeIntervalSince(lastMoved) > 10
        if oldPlaceStopped || (newPlaceIsMoving && oldPlaceIsStill) {
            log.info("Moved to new place \(point.coordinate.latitude), \(point.coordinate.longitude) (jump not counted)")
            otherPlace = nil
            lastAgreed = point.time
            accept(point, addingMeters: 0)
        }
    }

    /// True if walking (with a little slack) could get from `a` to `b` in the time between them.
    private static func couldWalk(from a: TrailPoint, to b: TrailPoint) -> Bool {
        let meters = a.coordinate.clLocation.distance(from: b.coordinate.clLocation)
        let seconds = max(0, b.time.timeIntervalSince(a.time))
        return meters <= fastestWalkingSpeed * seconds + jumpSlack
    }

    /// Makes `point` the phone's position: moves the blue dot, adds to the path and distance.
    private func accept(_ point: TrailPoint, addingMeters meters: Double) {
        distanceMeters += meters
        trail.append(point)
        lastGood = point
        lastMoved = point.time
        currentLocation = point.coordinate

        // Save progress every 30 seconds, so a closed app doesn't lose the whole walk.
        if let walk, Date.now.timeIntervalSince(lastProgressSave) > 30 {
            saveProgress(of: walk)
        }

        checkHotspots(near: point.coordinate)
        trackPlannedProgress(at: point.coordinate)
        followEscape(at: point.coordinate)
        sendStateToWatch()
    }

    /// The compass direction we've been walking (degrees), from the last ~15 m of the path.
    private var heading: Double? {
        guard let last = trail.last else { return nil }
        for earlier in trail.reversed() where last.time.timeIntervalSince(earlier.time) <= 60 {
            if Geo.meters(earlier.coordinate, last.coordinate) >= 15 {
                return Geo.bearing(from: earlier.coordinate, to: last.coordinate)
            }
        }
        return nil
    }

    // MARK: - Hotspot warnings

    /// Works out which hotspots deserve a warning (from saved hotspots and reactions).
    private func refreshAlerts() {
        let hotspots = (try? context.fetch(FetchDescriptor<Hotspot>())) ?? []
        let reactions = (try? context.fetch(FetchDescriptor<Reaction>())) ?? []
        alerts = HotspotAlert.alerts(for: hotspots, reactions: reactions)
        log.info("Hotspots that will warn: \(self.alerts.map { "\($0.name) (\($0.reactionCount), \($0.usualTrigger ?? "no trigger"))" }.joined(separator: "; "), privacy: .public)")
    }

    /// Warns (once per hotspot per walk) when the walker comes within 75 m of a hotspot.
    private func checkHotspots(near location: Coordinate) {
        // Take the phone banner down after a while, or once we've walked well past.
        if let shown = hotspotWarning,
           Date.now.timeIntervalSince(bannerShownAt) > Self.bannerSeconds
            || Geo.meters(shown.location, location) > HotspotAlert.warningDistance * 2 {
            hotspotWarning = nil
        }
        for alert in alerts where !warnedHotspots.contains(alert.name) {
            let distance = Geo.meters(alert.location, location)
            guard distance <= HotspotAlert.warningDistance else { continue }
            warnedHotspots.insert(alert.name)
            hotspotWarning = alert
            bannerShownAt = .now
            watchWarning = HotspotWarning(id: UUID().uuidString, name: alert.name, reactionCount: alert.reactionCount,
                                          usualTrigger: alert.usualTrigger, time: .now)
            log.info("Hotspot warning: \(alert.name, privacy: .public), \(Int(distance)) m away")
        }
    }

    /// The "×" on the phone banner.
    func dismissHotspotWarning() {
        hotspotWarning = nil
    }

    // MARK: - Calmer way home

    /// How far along the planned route the walker is (only while following it, not while rerouting).
    private func trackPlannedProgress(at location: Coordinate) {
        guard escape == nil, progressRoute.length > 0 else { return }
        let (along, offBy) = progressRoute.progress(at: location, after: plannedAlong)
        if offBy < 40 { plannedAlong = max(plannedAlong, along) }
    }

    /// After a "Reacted": point away from the reaction right away, and ask "Keep walking or
    /// Head home?" (watch and phone). The chosen way is planned as soon as there's an answer
    /// (or after 10 s, when Keep walking is picked).
    private func startEscape(from reaction: Coordinate, placeName: String, reactionID: UUID) {
        lastReaction = (reaction, placeName, reactionID)
        arrivedHome = false
        planning?.cancel()
        escape = Escape(reaction: reaction, placeName: placeName, reactionID: reactionID)
        escape?.guidance = EscapeRoute.fallbackGuidance(at: currentLocation ?? reaction, reaction: reaction,
                                                        heading: heading ?? deviceHeading)
        demo?.hold()   // the demo walker stops to calm the dog until a way is picked and planned
        askingNextStep = reactionID
        nextStepDeadline = Date.now.addingTimeInterval(Self.choiceSeconds)
        defaultChoice?.cancel()
        defaultChoice = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.choiceSeconds))
            guard let self, !Task.isCancelled, self.askingNextStep == reactionID else { return }
            log.info("No answer in \(Int(Self.choiceSeconds)) s; keep walking")
            self.chooseNextStep(.keepWalking, for: reactionID)
        }
        sendStateToWatch()
    }

    /// Asks Apple Maps for the escape route, from where the walker is now.
    private func plan() {
        guard let escape else { return }
        if escape.arrival == .rejoin {
            planRejoin()
            return
        }
        let start = currentLocation ?? escape.reaction
        let home = self.route.path.first ?? start
        let hotspots = activeHotspots
        let heading = self.heading ?? deviceHeading
        lastPlanned = .now
        readingsOffRoute = 0
        planning?.cancel()
        planning = Task { [weak self] in
            let found = await EscapePlanner.plan(from: start, reaction: escape.reaction, heading: heading,
                                                 home: home, hotspots: hotspots)
            guard let self, !Task.isCancelled, self.escape?.reaction == escape.reaction,
                  self.escape?.arrival == .home else { return }
            self.escape?.route = found
            self.escape?.directionsFailed = found == nil
            self.escape?.along = 0
            // The demo walker takes the new way; with no directions it heads back the way it came.
            if let found {
                self.demo?.follow(found.path)
            } else {
                self.demo?.follow([start] + self.trail.reversed().map(\.coordinate))
            }
            if let location = self.currentLocation { self.followEscape(at: location) }
            self.sendStateToWatch()
        }
    }

    /// Every hotspot that's still active (not only the ones worth a warning): the way home avoids them all.
    private var activeHotspots: [Coordinate] {
        let hotspots = (try? context.fetch(FetchDescriptor<Hotspot>())) ?? []
        let reactions = (try? context.fetch(FetchDescriptor<Reaction>())) ?? []
        var places = HotspotRules.active(hotspots, reactions: reactions).map(\.location)
        for alert in alerts where !places.contains(where: { Geo.meters($0, alert.location) < 40 }) {
            places.append(alert.location)
        }
        return places
    }

    /// Moves the watch's arrow along as the walker follows the escape route.
    private func followEscape(at location: Coordinate) {
        guard var current = escape else { return }
        guard let route = current.route else {
            // Still planning, or no directions: point away from the reaction.
            current.guidance = EscapeRoute.fallbackGuidance(at: location, reaction: current.reaction, heading: heading ?? deviceHeading)
            if current.directionsFailed, Geo.meters(current.reaction, location) > 200 {
                log.info("Well away from the reaction; arrow done")
                escape = nil
                return
            }
            escape = current
            return
        }
        let (along, offBy) = route.progress(at: location, after: current.along)
        if route.length - along < 20 || Geo.meters(location, route.path.last!) < 20 {
            escape = nil
            switch current.arrival {
            case .home:
                log.info("Home: escape route done, showing You're home")
                arrivedHome = true
                askingNextStep = nil
            case .rejoin:
                log.info("Back on the planned route")
                progressRoute = EscapeRoute(plannedPath: rejoinRemainder)
                plannedAlong = 0
            }
            return
        }
        // Wandered off the path for a while: work out a new way from here.
        readingsOffRoute = offBy > 40 ? readingsOffRoute + 1 : 0
        if readingsOffRoute >= 3, Date.now.timeIntervalSince(lastPlanned) > 30 {
            log.info("Off the escape route by \(Int(offBy)) m; finding a new way")
            plan()
        }
        current.along = max(current.along, along)
        current.guidance = route.guidance(atAlong: current.along)
        escape = current
    }

    // MARK: - Keep walking / Head home

    /// The answer to "Keep walking or Head home?", from the watch or the phone's card.
    /// `id` is the reaction it's about (nil = the one being asked about now). First answer wins.
    func chooseNextStep(_ step: NextStep, for id: UUID? = nil) {
        guard walk != nil, !arrivedHome else { return }
        let reactionID = id ?? askingNextStep ?? escape?.reactionID ?? lastReaction?.id
        if let id, id != lastReaction?.id { return }
        if let reactionID, reactionID == decidedReaction { return }   // already answered (or a re-sent message)
        decidedReaction = reactionID
        askingNextStep = nil
        nextStepDeadline = nil
        defaultChoice?.cancel()
        log.info("After the reaction: \(step.rawValue, privacy: .public)")
        switch step {
        case .keepWalking: keepWalking()
        case .headHome: headHome()
        }
        sendStateToWatch()
    }

    /// Head home: find the calmer way home (from where the walker is now).
    private func headHome() {
        if var current = escape {
            current.arrival = .home
            current.route = nil
            current.directionsFailed = false
            escape = current
        } else {
            guard let last = lastReaction ?? currentLocation.map({ ($0, "the reaction spot", nil) }) else { return }
            escape = Escape(reaction: last.spot, placeName: last.placeName, reactionID: last.id)
        }
        plannedPath = route.path
        demo?.hold()
        plan()
    }

    /// Keep walking: find a way back onto the rest of the planned route.
    private func keepWalking() {
        if var current = escape {
            current.arrival = .rejoin
            current.route = nil
            current.directionsFailed = false
            escape = current
        } else if let last = lastReaction {
            escape = Escape(reaction: last.spot, placeName: last.placeName, reactionID: last.id, arrival: .rejoin)
        } else {
            return
        }
        planRejoin()
    }

    /// Places to join the rest of the planned route: ahead of where the walker left it,
    /// well past the reaction spot, not next to a hotspot, and (if possible) where the
    /// rest of the route doesn't pass the reaction spot again. Nearest first, at most 2.
    private func rejoinPoints(reaction: Coordinate) -> [(destination: EscapePlanner.Destination, along: Double)] {
        let route = progressRoute
        let hotspots = activeHotspots
        var picks: [(EscapePlanner.Destination, Double)] = []
        for strict in [true, false] where picks.isEmpty {
            var along = plannedAlong + 80
            while along < route.length - 80, picks.count < 2 {
                let point = Geo.point(atAlong: along, in: route)
                var good = Geo.meters(point, reaction) >= 150
                if strict {
                    good = good && route.path(after: along).closestDistance(to: reaction) >= 60
                        && hotspots.allSatisfy { Geo.meters($0, point) >= 100 }
                }
                if good {
                    // Skipping more of the planned walk costs a little.
                    picks.append((EscapePlanner.Destination(point: point, extraCost: (along - plannedAlong) * 0.3), along))
                    along += 250
                } else {
                    along += 40
                }
            }
        }
        return picks
    }

    /// Asks Apple Maps for the way back onto the planned route, avoiding the reaction spot and hotspots.
    private func planRejoin() {
        guard let escape else { return }
        let start = currentLocation ?? escape.reaction
        let joins = rejoinPoints(reaction: escape.reaction)
        guard !joins.isEmpty else {
            // Nothing much left of the planned walk: the way home is the way to keep walking.
            log.info("No route left to rejoin; heading home instead")
            self.escape?.arrival = .home
            plan()
            return
        }
        let avoid = activeHotspots + [escape.reaction]
        let heading = self.heading ?? deviceHeading
        lastPlanned = .now
        readingsOffRoute = 0
        demo?.hold()
        sendStateToWatch()
        planning?.cancel()
        planning = Task { [weak self] in
            let found = await EscapePlanner.plan(from: start, reaction: escape.reaction, heading: heading,
                                                 destinations: joins.map(\.destination), hotspots: avoid,
                                                 clearance: EscapePlanner.rejoinClearance,
                                                 detoursPerDestination: 1, arrival: .rejoin)
            guard let self, !Task.isCancelled, self.escape?.reaction == escape.reaction,
                  self.escape?.arrival == .rejoin else { return }
            if let found {
                let remainder = self.progressRoute.path(after: joins[found.destination].along)
                self.rejoinRemainder = remainder
                self.escape?.route = found.route
                self.escape?.directionsFailed = false
                self.escape?.along = 0
                self.plannedPath = found.route.path + remainder
                self.demo?.follow(found.route.path + remainder)
            } else {
                // No directions: head straight for the nearest join point and carry on from there.
                log.error("No directions back to the route; walking straight to it")
                let remainder = self.progressRoute.path(after: joins[0].along)
                self.escape = nil
                self.progressRoute = EscapeRoute(plannedPath: [start] + remainder)
                self.plannedAlong = 0
                self.plannedPath = [start] + remainder
                self.demo?.follow([start] + remainder)
            }
            if let location = self.currentLocation { self.followEscape(at: location) }
            self.sendStateToWatch()
        }
    }

    /// Where the phone was at a given time on the current walk (from good readings only).
    private func phoneLocation(at time: Date) -> Coordinate {
        if let closest = trail.min(by: { abs($0.time.timeIntervalSince(time)) < abs($1.time.timeIntervalSince(time)) }) {
            return closest.coordinate
        }
        return currentLocation ?? route.path.first ?? SampleData.baltimoreAnd45th.coordinate
    }

    // MARK: - Messages from the watch

    private func handle(_ event: WatchEvent) {
        switch event {
        case let .reaction(id, kindText, time):
            guard let kind = ReactionKind(rawValue: kindText) else { return }
            logReaction(id: id, kind: kind, time: time)
        case let .trigger(id, triggerText):
            setTrigger(triggerText, forReaction: id)
        case .askingNextStep:
            break   // older watch builds; the phone asks as soon as the reaction arrives
        case let .nextStep(id, step):
            chooseNextStep(step, for: id)
        case let .endWalk(_, walkStart):
            // Ends the walk exactly like the phone's End walk button (opens Walk complete).
            // Only the walk the watch was showing: a late message can't end a newer walk.
            guard let walk else { return }
            if let walkStart {
                guard abs(walk.startTime.timeIntervalSince(walkStart)) < 2 else { return }
            } else {
                guard arrivedHome else { return }   // older watch builds: only from "You're home"
            }
            end()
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
                                kind: kind, trigger: .notSet)
        reaction.watchID = id
        if let waiting = waitingTriggers.removeValue(forKey: id) { Self.apply(waiting, to: reaction) }
        context.insert(reaction)
        reaction.walk = targetWalk
        try? context.save()

        if targetWalk === walk {
            reactions.append(reaction)
            refreshAlerts()   // a new reaction can turn a place into a hotspot worth warning about
            if kind == .reacted, Date.now.timeIntervalSince(time) < 120 {
                startEscape(from: location, placeName: reaction.placeName, reactionID: id)
            }
        }
        log.info("Saved \(kind.rawValue, privacy: .public) at \(location.latitude), \(location.longitude) (\(reaction.placeName, privacy: .public))")
    }

    #if DEBUG
    /// Terminal shortcut (see DogWalkerApp.swift): acts as if the watch's button was tapped now.
    func simulateWatchTap(_ kind: ReactionKind) {
        handle(.reaction(id: UUID(), kind: kind.rawValue, time: .now))
    }

    #endif

    /// `trigger` is a standard trigger ("Dog") or one added in setup ("Skateboards").
    private func setTrigger(_ trigger: String, forReaction id: UUID) {
        if let reaction = findReaction(id) {
            Self.apply(trigger, to: reaction)
            try? context.save()
            log.info("Set trigger \(trigger, privacy: .public) on reaction at \(reaction.placeName, privacy: .public)")
        } else {
            waitingTriggers[id] = trigger
        }
    }

    /// A custom trigger is saved as "Other" plus its name, so stats and routes still count it.
    private static func apply(_ trigger: String, to reaction: Reaction) {
        if let standard = Trigger(rawValue: trigger) {
            reaction.trigger = standard
            reaction.customTrigger = nil
        } else {
            reaction.trigger = .other
            reaction.customTrigger = trigger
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
        var course: Double? = nil
    }

    var onHeading: ((Double) -> Void)?
    var onUpdate: ((Reading) -> Void)?
    private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = kCLDistanceFilterNone
        manager.activityType = .fitness
        // Never let iOS pause updates when we stand still (e.g. stopping to calm Luna after a
        // reaction): once paused, iOS doesn't resume them by itself, so the walk froze.
        manager.pausesLocationUpdatesAutomatically = false
        // Keep updating with the phone locked in a pocket ("Put your phone away").
        let modes = Bundle.main.object(forInfoDictionaryKey: "UIBackgroundModes") as? [String] ?? []
        if modes.contains("location") {
            manager.allowsBackgroundLocationUpdates = true
            manager.showsBackgroundLocationIndicator = true
        }
    }

    private var lastReading = Date.distantPast
    private var watchdog: Task<Void, Never>?

    func startHeading() {
        if CLLocationManager.headingAvailable() {
            manager.headingFilter = 4
            manager.startUpdatingHeading()
        }
    }

    func start() {
        startHeading()
        manager.requestWhenInUseAuthorization()   // asks the first time only
        manager.startUpdatingLocation()           // begins as soon as permission is given
        lastReading = .now
        // If readings stop coming for a while, restart Core Location.
        watchdog?.cancel()
        watchdog = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(10))
                guard let self, !Task.isCancelled else { return }
                if Date.now.timeIntervalSince(self.lastReading) > 15 {
                    log.info("No location for 15 s; restarting location updates")
                    self.manager.stopUpdatingLocation()
                    self.manager.startUpdatingLocation()
                    self.lastReading = .now
                }
            }
        }
    }

    func stop() {
        watchdog?.cancel()
        watchdog = nil
        manager.stopUpdatingLocation()
        manager.stopUpdatingHeading()
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateHeading heading: CLHeading) {
        guard heading.headingAccuracy >= 0 else { return }
        let direction = heading.trueHeading >= 0 ? heading.trueHeading : heading.magneticHeading
        Task { @MainActor in self.onHeading?(direction) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let readings = locations.map {
            Reading(coordinate: Coordinate(latitude: $0.coordinate.latitude, longitude: $0.coordinate.longitude),
                    time: $0.timestamp, accuracy: $0.horizontalAccuracy, course: $0.course)
        }
        Task { @MainActor in
            self.lastReading = .now
            for reading in readings { self.onUpdate?(reading) }
        }
    }

    nonisolated func locationManagerDidPauseLocationUpdates(_ manager: CLLocationManager) {
        // Shouldn't happen (automatic pausing is off), but if it does, start again right away.
        Task { @MainActor in self.manager.startUpdatingLocation() }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // Keep going; Core Location retries on its own.
    }
}
