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
