//
//  WatchWalkModel.swift
//  DogWalker Watch App
//
//  Generated with Claude Code (Anthropic's AI coding assistant).
//
//  What the watch is showing and what happens when buttons are tapped:
//    Walk screen → "Reacted" → Keep walking or Head home? (asked on the phone too;
//      first answer wins; Keep walking after 10 s)
//      → Directions page (away from the trigger, then the chosen way) with Moment passed
//      → What triggered Luna? → Directions page (still on the chosen way)
//    Walk screen → "Close call" → short confirmation → Walk screen
//  Each tap vibrates the watch and is sent to the phone right away.
//  The phone also tells us (inside the walk state):
//    - a hotspot warning: buzz and show it (once per warning), then back to the walk,
//    - the next turn of the calmer way home after "Reacted", shown as a big arrow,
//    - that "Keep walking / Head home" was answered on the phone (stop asking),
//    - "You're home": show it with an End walk button.
//  End walk ("End" at the top left of the walk screen, or on "You're home") asks
//  "End walk?" first, then ends the walk on the phone exactly like the phone's
//  End walk button. The watch shows "Ending walk…" until the phone confirms,
//  then "Walk saved" (time, distance, reactions), then "Start a walk on your phone".
//

import Foundation
import Observation
import WatchKit

@Observable
final class WatchWalkModel {

    enum Screen: Equatable {
        case walk
        case pickTrigger(reactionID: UUID)
        case triggerSaved
        case closeCallLogged
        case hotspotWarning(HotspotWarning)
        case nextStep(reactionID: UUID)
        case home
        case ending
        case walkSaved(WalkSaved)
    }

    /// The four standard trigger choices (must match the phone's Trigger names).
    static let triggers = ["Dog", "Bike/Car", "Kid", "Other"]
    /// The trigger picker's choices: from the phone (includes ones added in setup), or the standard four.
    var triggerChoices: [String] { walk.triggers.isEmpty ? Self.triggers : walk.triggers }
    enum Page { case logging, directions }
    var page: Page = .logging
    private(set) var requestedRoute: UUID?
    /// The reaction whose directions are showing and still waits for "Moment passed".
    private(set) var awaitingMomentPassed: UUID?
    /// Seconds to pick Keep walking / Head home before Keep walking is picked.
    static let choiceSeconds = 10.0
    /// When "Keep walking or Head home?" picks Keep walking by itself.
    private(set) var nextStepDeadline: Date?

    private(set) var walk = WalkState.inactive
    var screen: Screen = .walk
    /// "End walk?" is being asked.
    var confirmingEnd = false

    @ObservationIgnored private let connectivity = WatchConnectivityManager()
    /// Warnings already shown, so the same one (which arrives several ways) shows once.
    @ObservationIgnored private var shownWarnings: Set<String> = []
    /// "Not yet" was tapped on "You're home" (don't show it again until a new arrival).
    @ObservationIgnored private var homeDismissed = false
    /// The walk (by start time) this watch asked the phone to end.
    @ObservationIgnored private var endingWalk: Date?
    /// Walks (by start time) whose "Walk saved" screen was already shown.
    @ObservationIgnored private var shownSaved: Set<Date> = []

    init() {
        connectivity.onWalkState = { [weak self] state in
            self?.update(state)
        }
        connectivity.activate()

        // During a walk (or while taps are still unsent), check in with the phone
        // every 5 seconds: retry unsent taps and confirm the walk is still going.
        // This is what returns the watch to "Start a walk on your phone" if the
        // phone app was closed and reopened.
        Task { [weak self] in
            while true {
                try? await Task.sleep(for: .seconds(5))
                guard let self else { return }
                if self.walk.isActive || self.connectivity.hasUnsentMessages { self.refresh() }
            }
        }

        #if DEBUG
        // Terminal shortcuts for testing (see DebugCommands.swift).
        DebugCommands.register("reacted") { [weak self] in self?.reacted() }
        DebugCommands.register("closeCall") { [weak self] in self?.closeCall() }
        DebugCommands.register("momentPassed") { [weak self] in
            if let self, let id = self.awaitingMomentPassed { self.momentPassed(id) }
        }
        for trigger in Self.triggers + ["Skateboards"] {
            DebugCommands.register("pick." + trigger.replacingOccurrences(of: "/", with: "")) { [weak self] in
                if let self, case .pickTrigger(let id) = self.screen { self.pick(trigger, for: id) }
            }
        }
        DebugCommands.register("skip") { [weak self] in
            if let self, case .pickTrigger(let id) = self.screen { self.skipTrigger(id) }
        }
        DebugCommands.register("dismiss") { [weak self] in self?.dismissWarning() }
        DebugCommands.register("keepWalking") { [weak self] in
            if let self, case .nextStep(let id) = self.screen { self.choose(.keepWalking, for: id) }
        }
        DebugCommands.register("headHome") { [weak self] in
            if let self, case .nextStep(let id) = self.screen { self.choose(.headHome, for: id) }
        }
        DebugCommands.register("endWalk") { [weak self] in self?.askToEndWalk() }
        DebugCommands.register("endWalk.confirm") { [weak self] in
            if self?.confirmingEnd == true { self?.confirmingEnd = false; self?.endWalk() }
        }
        DebugCommands.register("endWalk.cancel") { [weak self] in self?.confirmingEnd = false }
        #endif
    }

    private func update(_ state: WalkState) {
        let previous = walk
        if previous.startTime != state.startTime {
            page = .logging
            requestedRoute = nil
            awaitingMomentPassed = nil
            nextStepDeadline = nil
            screen = .walk
        }
        walk = state

        // A new hotspot warning: buzz, and show it unless the user is busy logging a reaction.
        if let warning = state.warning, state.isActive, !shownWarnings.contains(warning.id),
           Date.now.timeIntervalSince(warning.time) < 90 {
            shownWarnings.insert(warning.id)
            WKInterfaceDevice.current().play(.notification)
            switch screen {
            case .walk, .triggerSaved, .closeCallLogged, .hotspotWarning:
                show(.hotspotWarning(warning), thenReturnAfter: 15)
            case .pickTrigger, .nextStep, .home, .ending, .walkSaved:
                break
            }
        }

        // Answered on the phone (or by its 10-second default): stop asking, show the directions.
        if case .nextStep(let id) = screen, state.decidedReaction == id.uuidString {
            showDirections(for: id)
        }

        // The calmer way home reached home.
        if state.atHome, !previous.atHome {
            homeDismissed = false
            WKInterfaceDevice.current().play(.success)
        }
        if state.atHome, !homeDismissed {
            switch screen {
            case .walk, .triggerSaved, .closeCallLogged, .hotspotWarning, .nextStep:
                screen = .home   // (the arrow screen too: once home, there's nowhere left to go)
            case .pickTrigger, .home, .ending, .walkSaved:
                break           // finish picking first; "You're home" shows on the next update
            }
        }
        if !state.atHome, screen == .home { screen = .walk }

        // The next turn changed: a light tap so the user glances at the arrow.
        if let turn = state.guidance?.title, let before = previous.guidance?.title, turn != before {
            WKInterfaceDevice.current().play(.click)
        }

        if !state.isActive {
            confirmingEnd = false
            switch screen {
            case .hotspotWarning, .nextStep, .home, .ending: screen = .walk
            default: break
            }
            // The walk was saved (ended here, or with the phone's End walk a moment ago):
            // show "Walk saved" once, then "Start a walk on your phone".
            if let saved = state.saved, !shownSaved.contains(saved.startTime),
               saved.startTime == endingWalk || Date.now.timeIntervalSince(saved.endTime) < 60 {
                shownSaved.insert(saved.startTime)
                endingWalk = nil
                if screen != .ending { WKInterfaceDevice.current().play(.success) }
                show(.walkSaved(saved), thenReturnAfter: 6)
            }
            if screen == .ending { screen = .walk }
        }
    }

    /// Retry unsent taps and ask the phone whether a walk is going on.
    func refresh() {
        connectivity.flush()
        connectivity.requestWalkState()
    }

    // MARK: - Walk screen

    func reacted() {
        let id = UUID()
        requestedRoute = nil
        awaitingMomentPassed = nil
        WKInterfaceDevice.current().play(.notification)   // strong buzz
        connectivity.send(.reaction(id: id, kind: "Reacted", time: .now))
        // Ask right away (the phone asks too); Keep walking if nothing is picked in time.
        screen = .nextStep(reactionID: id)
        nextStepDeadline = Date.now.addingTimeInterval(Self.choiceSeconds)
        Task {
            try? await Task.sleep(for: .seconds(Self.choiceSeconds))
            if screen == .nextStep(reactionID: id) { choose(.keepWalking, for: id) }
        }
    }

    func closeCall() {
        WKInterfaceDevice.current().play(.click)          // light tap
        connectivity.send(.reaction(id: UUID(), kind: "Close call", time: .now))
        show(.closeCallLogged, thenReturnAfter: 1.5)
    }

    // MARK: - After "Reacted"

    /// "Moment passed" on the directions page: ask what triggered the reaction.
    func momentPassed(_ reactionID: UUID) {
        guard awaitingMomentPassed == reactionID else { return }
        awaitingMomentPassed = nil
        screen = .pickTrigger(reactionID: reactionID)
    }

    func pick(_ trigger: String, for reactionID: UUID) {
        WKInterfaceDevice.current().play(.success)
        connectivity.send(.trigger(reactionID: reactionID, trigger: trigger))
        finishTagging()
    }

    func skipTrigger(_ reactionID: UUID) {
        finishTagging()
    }

    private func finishTagging() {
        page = .directions
        screen = walk.atHome ? .home : .walk
    }

    // MARK: - Keep walking or Head home? (right after Reacted)

    func choose(_ step: NextStep, for reactionID: UUID) {
        guard screen == .nextStep(reactionID: reactionID) else { return }
        WKInterfaceDevice.current().play(.click)
        connectivity.send(.nextStep(reactionID: reactionID, step: step))
        showDirections(for: reactionID)
    }

    /// The way was picked (here, on the phone, or by the 10-second default):
    /// show the directions page, with Moment passed, while the phone plans the way.
    private func showDirections(for reactionID: UUID) {
        nextStepDeadline = nil
        requestedRoute = reactionID
        awaitingMomentPassed = reactionID
        page = .directions
        screen = walk.atHome ? .home : .walk
    }

    // MARK: - End walk ("End" on the walk screen, or "You're home")

    /// Shows "End walk?" (End / Cancel), so it isn't ended by accident.
    func askToEndWalk() {
        guard walk.isActive, screen == .walk || screen == .home else { return }
        confirmingEnd = true
    }

    /// "End" was tapped: ask the phone to end and save the walk, like its own End walk button.
    func endWalk() {
        guard walk.isActive, let start = walk.startTime else { return }
        WKInterfaceDevice.current().play(.success)
        endingWalk = start
        nextStepDeadline = nil
        awaitingMomentPassed = nil
        connectivity.send(.endWalk(id: UUID(), walkStart: start))
        screen = .ending   // until the phone says it's saved
    }

    /// "Back" on "Ending walk…" when the phone hasn't answered (out of reach).
    /// The request stays in the outbox and still ends the walk once the phone gets it.
    func stopWaitingForEnd() {
        if screen == .ending { screen = .walk }
    }

    /// "Done" on "Walk saved".
    func doneWithSummary() {
        if case .walkSaved = screen { screen = .walk }
    }

    func notHomeYet() {
        homeDismissed = true
        screen = .walk
    }

    // MARK: - Hotspot warning

    func dismissWarning() {
        if case .hotspotWarning = screen { screen = .walk }
    }

    /// Shows a confirmation screen, then goes back to the walk screen on its own.
    private func show(_ confirmation: Screen, thenReturnAfter seconds: Double) {
        screen = confirmation
        Task {
            try? await Task.sleep(for: .seconds(seconds))
            if screen == confirmation { screen = .walk }
        }
    }
}
