//
//  WatchConnectivityManager.swift
//  DogWalker Watch App
//
//  Generated with Claude Code (Anthropic's AI coding assistant).
//
//  The watch's side of the phone ↔ watch connection (WatchConnectivity).
//  - Listens for "walk started / ended" from the phone.
//  - Sends reactions and trigger picks to the phone: instantly when the phone
//    is reachable, otherwise queued (WatchConnectivity delivers queued items
//    in order once the phone is back in range).
//

import Foundation
import WatchConnectivity

final class WatchConnectivityManager: NSObject, WCSessionDelegate {

    /// Called (on the main thread) whenever the phone sends a new walk state.
    var onWalkState: ((WalkState) -> Void)?

    /// Events tapped before the connection finished starting up.
    private var waiting: [WatchEvent] = []

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Send a reaction or trigger to the phone.
    func send(_ event: WatchEvent) {
        let session = WCSession.default
        guard session.activationState == .activated else {
            waiting.append(event)
            return
        }
        let message = event.dictionary
        if session.isReachable {
            // Instant (well under 2 seconds). If it fails, fall back to the queue.
            session.sendMessage(message, replyHandler: { _ in }, errorHandler: { _ in
                WCSession.default.transferUserInfo(event.dictionary)
            })
        } else {
            session.transferUserInfo(message)
        }
    }

    // MARK: - WCSessionDelegate (these run on a background thread)

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        // The phone's last walk state, saved for us while this app was closed.
        let state = WalkState(dictionary: session.receivedApplicationContext)
        Task { @MainActor in
            if let state { self.onWalkState?(state) }
            let events = self.waiting
            self.waiting = []
            events.forEach(self.send)
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        deliver(WalkState(dictionary: applicationContext))
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        deliver(WalkState(dictionary: message))
    }

    nonisolated private func deliver(_ state: WalkState?) {
        guard let state else { return }
        Task { @MainActor in self.onWalkState?(state) }
    }
}
