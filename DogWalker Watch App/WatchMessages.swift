//
//  WatchMessages.swift
//  (an identical copy lives in both the DogWalker and DogWalker Watch App folders)
//
//  Generated with Claude Code (Anthropic's AI coding assistant).
//
//  The messages the phone and watch send each other over WatchConnectivity.
//  WatchConnectivity only carries simple dictionaries, so each message knows
//  how to turn itself into a dictionary and back.
//  If you change this file, copy the change into the other folder too.
//

import Foundation

/// Phone → watch: is a walk going on right now?
nonisolated struct WalkState: Equatable, Sendable {
    var isActive: Bool
    var startTime: Date?
    var dogName: String

    static let inactive = WalkState(isActive: false, startTime: nil, dogName: "Luna")

    /// Watch → phone: "is a walk going on?" The phone replies with a WalkState dictionary.
    static var request: [String: Any] { ["type": "getWalkState"] }

    var dictionary: [String: Any] {
        var dict: [String: Any] = [
            "type": "walkState",
            "isActive": isActive,
            "dogName": dogName,
            // Always different, so the watch gets every update even if nothing else changed.
            "sentAt": Date().timeIntervalSince1970,
        ]
        if let startTime { dict["startTime"] = startTime.timeIntervalSince1970 }
        return dict
    }

    init(isActive: Bool, startTime: Date?, dogName: String) {
        self.isActive = isActive
        self.startTime = startTime
        self.dogName = dogName
    }

    init?(dictionary: [String: Any]) {
        guard dictionary["type"] as? String == "walkState",
              let isActive = dictionary["isActive"] as? Bool else { return nil }
        self.isActive = isActive
        self.startTime = (dictionary["startTime"] as? Double).map(Date.init(timeIntervalSince1970:))
        self.dogName = dictionary["dogName"] as? String ?? "Luna"
    }
}

/// Watch → phone: something the user tapped on the watch.
nonisolated enum WatchEvent: Sendable {
    /// A new "Reacted" or "Close call". `kind` is "Reacted" or "Close call".
    case reaction(id: UUID, kind: String, time: Date)
    /// The trigger picked for an earlier reaction: "Dog", "Bike/Car", "Kid" or "Other".
    case trigger(reactionID: UUID, trigger: String)

    var dictionary: [String: Any] {
        switch self {
        case let .reaction(id, kind, time):
            return ["type": "reaction", "id": id.uuidString, "kind": kind, "time": time.timeIntervalSince1970]
        case let .trigger(reactionID, trigger):
            return ["type": "trigger", "id": reactionID.uuidString, "trigger": trigger]
        }
    }

    init?(dictionary: [String: Any]) {
        guard let idText = dictionary["id"] as? String, let id = UUID(uuidString: idText) else { return nil }
        switch dictionary["type"] as? String {
        case "reaction":
            guard let kind = dictionary["kind"] as? String,
                  let time = dictionary["time"] as? Double else { return nil }
            self = .reaction(id: id, kind: kind, time: Date(timeIntervalSince1970: time))
        case "trigger":
            guard let trigger = dictionary["trigger"] as? String else { return nil }
            self = .trigger(reactionID: id, trigger: trigger)
        default:
            return nil
        }
    }
}
