//
//  PhoneConnectivity.swift
//  DogWalker
//
//  Generated with Claude Code (Anthropic's AI coding assistant).
//
//  The phone's side of the phone ↔ watch connection (WatchConnectivity).
//  - Tells the watch when a walk starts or ends.
//  - Receives "Reacted" / "Close call" taps and trigger picks from the watch
//    and hands them to WalkController.
//

import Foundation
import WatchConnectivity

final class PhoneConnectivity: NSObject, WCSessionDelegate {

    /// Called (on the main thread) for every reaction or trigger the watch sends.
    var onEvent: ((WatchEvent) -> Void)?

    /// The latest walk state, re-sent once the connection is ready.
    private var latestState = WalkState.inactive

    /// Start the connection. Call once, as early as possible, so messages that
    /// arrive while the app launches in the background are not missed.
    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Tell the watch whether a walk is going on.
    func send(_ state: WalkState) {
        latestState = state
        let session = WCSession.default
        guard WCSession.isSupported(), session.activationState == .activated else { return }

        // Application context: the watch always gets the newest value, even if
        // its app is closed right now (it reads it the next time it opens).
        try? session.updateApplicationContext(state.dictionary)
        // Plus an instant message if the watch app is open, so it switches right away.
        if session.isReachable {
            session.sendMessage(state.dictionary, replyHandler: nil, errorHandler: nil)
        }
    }

    // MARK: - WCSessionDelegate (these run on a background thread)

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        Task { @MainActor in
            // Send whatever we have (on a fresh launch this tells the watch "no walk").
            self.send(self.latestState)
        }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        guard session.isReachable else { return }
        // The watch app just opened: make sure it knows the current walk state.
        Task { @MainActor in self.send(self.latestState) }
    }

    // Needed on iPhone for switching between paired watches.
    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}
    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        WCSession.default.activate()
    }

    /// Instant message from the watch (it waits for this reply to know it arrived).
    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any],
                             replyHandler: @escaping ([String: Any]) -> Void) {
        replyHandler(["received": true])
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
        guard let event else { return }
        Task { @MainActor in self.onEvent?(event) }
    }
}
