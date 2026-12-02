//
//  WatchWalkModel.swift
//  DogWalker Watch App
//
//  Generated with Claude Code (Anthropic's AI coding assistant).
//
//  What the watch is showing and what happens when buttons are tapped:
//    Walk screen → "Reacted" → Move away → What triggered Luna? → Trigger saved → Walk screen
//    Walk screen → "Close call" → short confirmation → Walk screen
//  Each tap vibrates the watch and is sent to the phone right away.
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
    }

    /// The four trigger choices (must match the phone's Trigger names).
    static let triggers = ["Dog", "Bike/Car", "Kid", "Other"]

    private(set) var walk = WalkState.inactive
    var screen: Screen = .walk

    @ObservationIgnored private let connectivity = WatchConnectivityManager()

    init() {
        connectivity.onWalkState = { [weak self] state in
            self?.walk = state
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
        for trigger in Self.triggers {
            DebugCommands.register("pick." + trigger.replacingOccurrences(of: "/", with: "")) { [weak self] in
                if let self, case .pickTrigger(let id) = self.screen { self.pick(trigger, for: id) }
            }
        }
        DebugCommands.register("skip") { [weak self] in self?.skipTrigger() }
        #endif
    }

    /// Retry unsent taps and ask the phone whether a walk is going on.
    func refresh() {
        connectivity.flush()
        connectivity.requestWalkState()
    }

    // MARK: - Walk screen

    func reacted() {
        let id = UUID()
        WKInterfaceDevice.current().play(.notification)   // strong buzz
        connectivity.send(.reaction(id: id, kind: "Reacted", time: .now))
        screen = .moveAway(reactionID: id)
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
        show(.triggerSaved, thenReturnAfter: 1.5)
    }

    func skipTrigger() {
        screen = .walk   // the reaction stays saved on the phone with no trigger yet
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
