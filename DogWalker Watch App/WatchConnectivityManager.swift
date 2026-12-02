//
//  WatchConnectivityManager.swift
//  DogWalker Watch App
//
//  Generated with Claude Code (Anthropic's AI coding assistant).
//
//  The watch's side of the phone ↔ watch connection (WatchConnectivity).
//  - Learns whether a walk is going on: the phone tells us when it changes,
//    and we also ask the phone ourselves (when the app opens and every few
//    seconds during a walk), so a missed message can't leave us stuck.
//  - Sends reactions and trigger picks to the phone. Each one waits in an
//    "outbox" (saved on the watch) until the phone confirms it arrived:
//      phone reachable → sent instantly (well under 2 seconds),
//      not reachable / failed → also handed to WatchConnectivity's background
//      queue, and retried instantly as soon as the phone is reachable again.
//    The phone ignores duplicates, so sending twice is safe.
//

import Foundation
import WatchConnectivity
import os

nonisolated private let log = Logger(subsystem: "com.juliazhuo.DogWalker", category: "connectivity")

final class WatchConnectivityManager: NSObject, WCSessionDelegate {

    /// Called (on the main thread) whenever we learn the phone's walk state.
    var onWalkState: ((WalkState) -> Void)?

    private static let outboxKey = "outbox"
    /// Messages not yet confirmed by the phone, oldest first. Each has a unique "key".
    private var outbox: [[String: Any]] = UserDefaults.standard.array(forKey: outboxKey) as? [[String: Any]] ?? []
    /// Keys being sent right now (so a retry doesn't send the same one twice at once).
    private var sending: Set<String> = []
    /// Keys already handed to the background queue.
    private var queued: Set<String> = []

    var hasUnsentMessages: Bool { !outbox.isEmpty }

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    // MARK: - Sending reactions and triggers

    /// Send a reaction or trigger to the phone.
    func send(_ event: WatchEvent) {
        var message = event.dictionary
        let key: String
        switch event {
        case let .reaction(id, _, _): key = "reaction-\(id.uuidString)"
        case let .trigger(id, _): key = "trigger-\(id.uuidString)"
        }
        message["key"] = key
        outbox.append(message)
        saveOutbox()
        log.info("Sending to phone (reachable=\(WCSession.default.isReachable)): \(String(describing: event), privacy: .public)")

        let session = WCSession.default
        if session.activationState == .activated, !session.isReachable {
            queueInBackground(message, key: key)
        }
        flush()
    }

    /// Try to send everything in the outbox instantly.
    func flush() {
        let session = WCSession.default
        guard session.activationState == .activated, session.isReachable else { return }
        for message in outbox {
            guard let key = message["key"] as? String, !sending.contains(key) else { continue }
            sending.insert(key)
            sendInstantly(message, key: key)
        }
    }

    nonisolated private func sendInstantly(_ message: [String: Any], key: String) {
        WCSession.default.sendMessage(message, replyHandler: { reply in
            let state = WalkState(dictionary: reply)
            Task { @MainActor in self.confirmed(key, phoneState: state) }
        }, errorHandler: { error in
            log.error("Instant send failed, will retry: \(error.localizedDescription, privacy: .public)")
            Task { @MainActor in self.failed(key) }
        })
    }

    private func confirmed(_ key: String, phoneState: WalkState?) {
        sending.remove(key)
        outbox.removeAll { $0["key"] as? String == key }
        saveOutbox()
        log.info("Phone confirmed \(key, privacy: .public)")
        if let phoneState { onWalkState?(phoneState) }
    }

    private func failed(_ key: String) {
        sending.remove(key)
        if let message = outbox.first(where: { $0["key"] as? String == key }) {
            queueInBackground(message, key: key)
        }
    }

    /// WatchConnectivity's own queue: delivered in order, even if this app is closed.
    private func queueInBackground(_ message: [String: Any], key: String) {
        guard !queued.contains(key) else { return }
        queued.insert(key)
        WCSession.default.transferUserInfo(message)
    }

    private func saveOutbox() {
        UserDefaults.standard.set(outbox, forKey: Self.outboxKey)
    }

    // MARK: - Asking the phone about the walk

    /// Ask the phone "is a walk going on?" (only works while the phone is reachable).
    func requestWalkState() {
        let session = WCSession.default
        guard session.activationState == .activated, session.isReachable else { return }
        askPhone()
    }

    nonisolated private func askPhone() {
        WCSession.default.sendMessage(WalkState.request, replyHandler: { [weak self] reply in
            self?.deliver(WalkState(dictionary: reply))
        }, errorHandler: nil)
    }

    // MARK: - WCSessionDelegate (these run on a background thread)

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        // The phone's last walk state, saved for us while this app was closed.
        deliver(WalkState(dictionary: session.receivedApplicationContext))
        Task { @MainActor in
            self.flush()
            self.requestWalkState()
        }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        guard session.isReachable else { return }
        Task { @MainActor in
            self.flush()
            self.requestWalkState()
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
        log.info("Walk state from phone: active=\(state.isActive)")
        Task { @MainActor in self.onWalkState?(state) }
    }
}
