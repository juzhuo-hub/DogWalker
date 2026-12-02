//
//  PhoneConnectivity.swift
//  DogWalker
//
//  Generated with Claude Code (Anthropic's AI coding assistant).
//
//  The phone's side of the phone ↔ watch connection (WatchConnectivity).
//  - Tells the watch when a walk starts or ends.
//  - Answers the watch when it asks "is a walk going on?" (it asks when it
//    opens and every few seconds during a walk, so it never stays stuck on the
//    walk screen after the phone app was closed and reopened).
//  - Receives "Reacted" / "Close call" taps and trigger picks from the watch
//    and hands them to WalkController. Every reply includes the walk state.
//

import Foundation
import WatchConnectivity
import os

nonisolated private let log = Logger(subsystem: "com.juliazhuo.DogWalker", category: "connectivity")

final class PhoneConnectivity: NSObject, WCSessionDelegate {

    /// Called (on the main thread) for every reaction or trigger the watch sends.
    var onEvent: ((WatchEvent) -> Void)?

    /// The current walk state. Locked because WatchConnectivity reads it from a background thread.
    /// Starts as "no walk": a freshly opened app never has a walk going on.
    nonisolated private let state = OSAllocatedUnfairLock(initialState: WalkState.inactive)

    /// Start the connection. Call once, as early as possible, so messages that
    /// arrive while the app launches in the background are not missed.
    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Tell the watch whether a walk is going on.
    func send(_ newState: WalkState) {
        state.withLock { $0 = newState }
        pushState()
    }

    /// Sends the current state to the watch.
    nonisolated private func pushState() {
        let session = WCSession.default
        guard WCSession.isSupported(), session.activationState == .activated else { return }
        let current = state.withLock { $0 }
        log.info("Sending walk state to watch: active=\(current.isActive) reachable=\(session.isReachable)")
        // Application context: the watch gets the newest value even if its app is closed right now.
        try? session.updateApplicationContext(current.dictionary)
        // Plus an instant message if the watch app is open, so it switches right away.
        if session.isReachable {
            session.sendMessage(current.dictionary, replyHandler: nil, errorHandler: nil)
        }
    }

    // MARK: - WCSessionDelegate (these run on a background thread)

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        // On a fresh launch this tells the watch "no walk".
        pushState()
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        // The watch app just opened: make sure it knows the current walk state.
        if session.isReachable { pushState() }
    }

    // Needed on iPhone for switching between paired watches.
    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}
    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        WCSession.default.activate()
    }

    /// Instant message from the watch: a reaction, a trigger, or "is a walk going on?".
    /// The reply tells the watch it arrived and what the walk state is.
    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any],
                             replyHandler: @escaping ([String: Any]) -> Void) {
        replyHandler(state.withLock { $0 }.dictionary)
        deliver(WatchEvent(dictionary: message))
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        deliver(WatchEvent(dictionary: message))
    }

    /// Queued message from the watch (sent while the phone was out of reach).
    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        deliver(WatchEvent(dictionary: userInfo))
    }

    nonisolated private func deliver(_ event: WatchEvent?) {
        guard let event else { return }   // e.g. "is a walk going on?" (answered in the reply)
        log.info("Received from watch: \(String(describing: event), privacy: .public)")
        Task { @MainActor in self.onEvent?(event) }
    }
}
