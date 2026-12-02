//
//  WatchWalkModel.swift
//  DogWalker Watch App
//
//  Generated with Claude Code (Anthropic's AI coding assistant).
//
//  What the watch is showing and what happens when buttons are tapped:
//    Walk screen → "Reacted" → Keep walking or Head home? (Keep walking after 10 s)
//      → Move away (arrow along the chosen way) → Moment Passed
//      → What triggered Luna? → Trigger saved → Walk screen (still on the chosen way)
//    Walk screen → "Close call" → short confirmation → Walk screen
//  Each tap vibrates the watch and is sent to the phone right away.
//  The phone also tells us (inside the walk state):
//    - a hotspot warning: buzz and show it (once per warning), then back to the walk,
//    - the next turn of the calmer way home after "Reacted", shown as a big arrow,
//    - that "Keep walking / Head home" was answered on the phone (stop asking),
//    - "You're home": show it with an End walk button.
//

import Foundation
import Observation
import WatchKit

@Observable
final class WatchWalkModel {

    enum Screen: Equatable {
        case walk
        case moveAway(reactionID: UUID)
        case pickTrigger(reactionID: UUID)
        case triggerSaved
        case closeCallLogged
        case hotspotWarning(HotspotWarning)
        case nextStep(reactionID: UUID)
        case home
    }

    /// The four standard trigger choices (must match the phone's Trigger names).
    static let triggers = ["Dog", "Bike/Car", "Kid", "Other"]
    /// Seconds to pick Keep walking / Head home before Keep walking is picked.
    static let choiceSeconds = 10.0

    /// The trigger picker's choices: from the phone (includes ones added in setup), or the standard four.
    var triggerChoices: [String] { walk.triggers.isEmpty ? Self.triggers : walk.triggers }
    /// When "Keep walking or Head home?" picks Keep walking by itself.
    private(set) var nextStepDeadline: Date?

    private(set) var walk = WalkState.inactive
    var screen: Screen = .walk
    /// True once the calmer way home is finished (arrived, or well away from the reaction).
    private(set) var escapeFinished = false

    @ObservationIgnored private let connectivity = WatchConnectivityManager()
    /// Warnings already shown, so the same one (which arrives several ways) shows once.
    @ObservationIgnored private var shownWarnings: Set<String> = []
    /// "Not yet" was tapped on "You're home" (don't show it again until a new arrival).
    @ObservationIgnored private var homeDismissed = false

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
            if let self, case .moveAway(let id) = self.screen { self.momentPassed(id) }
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
        DebugCommands.register("endWalk") { [weak self] in self?.endWalk() }
        #endif
    }

    private func update(_ state: WalkState) {
        let previous = walk
        walk = state

        // A new hotspot warning: buzz, and show it unless the user is busy logging a reaction.
        if let warning = state.warning, state.isActive, !shownWarnings.contains(warning.id),
           Date.now.timeIntervalSince(warning.time) < 90 {
            shownWarnings.insert(warning.id)
            WKInterfaceDevice.current().play(.notification)
            switch screen {
            case .walk, .triggerSaved, .closeCallLogged, .hotspotWarning:
                show(.hotspotWarning(warning), thenReturnAfter: 15)
            case .moveAway, .pickTrigger, .nextStep, .home:
                break
            }
        }

        // Answered on the phone (or by its 10-second default): stop asking, show the arrow.
        if case .nextStep(let id) = screen, state.decidedReaction == id.uuidString {
            screen = .moveAway(reactionID: id)
        }

        // The calmer way home reached home.
        if state.atHome, !previous.atHome {
            homeDismissed = false
            WKInterfaceDevice.current().play(.success)
        }
        if state.atHome, !homeDismissed {
            switch screen {
            case .walk, .triggerSaved, .closeCallLogged, .hotspotWarning, .nextStep, .moveAway:
                screen = .home   // (the arrow screen too: once home, there's nowhere left to go)
            case .pickTrigger, .home:
                break            // finish picking first; "You're home" shows on the next update
            }
        }
        if !state.atHome, screen == .home { screen = .walk }

        // Directions just ended: the walker made it home, back onto the route, or is well clear.
        if previous.guidance != nil, state.guidance == nil, state.isActive, !state.atHome {
            escapeFinished = true
            WKInterfaceDevice.current().play(.success)
        }

        // The next turn changed: a light tap so the user glances at the arrow.
        if let turn = state.guidance?.title, let before = previous.guidance?.title, turn != before {
            WKInterfaceDevice.current().play(.click)
        }

        if !state.isActive {
            switch screen {
            case .hotspotWarning, .nextStep, .home: screen = .walk
            default: break
            }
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
        escapeFinished = false
        WKInterfaceDevice.current().play(.notification)   // strong buzz
        connectivity.send(.reaction(id: id, kind: "Reacted", time: .now))
        // Ask right away; Keep walking if nothing is picked in time.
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

    func momentPassed(_ reactionID: UUID) {
        screen = .pickTrigger(reactionID: reactionID)
    }

    func pick(_ trigger: String, for reactionID: UUID) {
        WKInterfaceDevice.current().play(.success)
        connectivity.send(.trigger(reactionID: reactionID, trigger: trigger))
        show(.triggerSaved, thenReturnAfter: 1.5)   // back to the walk, still on the chosen way
    }

    func skipTrigger(_ reactionID: UUID) {
        screen = walk.atHome ? .home : .walk   // the reaction stays saved on the phone with no trigger yet
    }

    // MARK: - Keep walking or Head home? (right after Reacted)

    func choose(_ step: NextStep, for reactionID: UUID) {
        guard screen == .nextStep(reactionID: reactionID) else { return }
        WKInterfaceDevice.current().play(.click)
        connectivity.send(.nextStep(reactionID: reactionID, step: step))
        nextStepDeadline = nil
        screen = .moveAway(reactionID: reactionID)   // the arrow now follows the chosen way
    }

    // MARK: - You're home

    func endWalk() {
        guard screen == .home else { return }
        WKInterfaceDevice.current().play(.success)
        connectivity.send(.endWalk(id: UUID()))
        screen = .walk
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
