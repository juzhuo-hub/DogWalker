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

/// Phone → watch: "you're getting close to a hotspot".
nonisolated struct HotspotWarning: Equatable, Sendable {
    /// Different for every warning, so the watch shows each one only once.
    var id: String
    var name: String           // "Baltimore Ave & 43rd St"
    var reactionCount: Int     // reactions that happened there
    var usualTrigger: String?  // "Dogs usually" (nil if no trigger is known)
    var time: Date

    var dictionary: [String: Any] {
        var dict: [String: Any] = ["id": id, "name": name, "count": reactionCount,
                                   "time": time.timeIntervalSince1970]
        if let usualTrigger { dict["trigger"] = usualTrigger }
        return dict
    }

    init(id: String, name: String, reactionCount: Int, usualTrigger: String?, time: Date) {
        self.id = id
        self.name = name
        self.reactionCount = reactionCount
        self.usualTrigger = usualTrigger
        self.time = time
    }

    init?(dictionary: [String: Any]?) {
        guard let dictionary, let id = dictionary["id"] as? String, let name = dictionary["name"] as? String,
              let count = dictionary["count"] as? Int, let time = dictionary["time"] as? Double else { return nil }
        self.init(id: id, name: name, reactionCount: count, usualTrigger: dictionary["trigger"] as? String,
                  time: Date(timeIntervalSince1970: time))
    }
}

/// Phone → watch: the next step of the calmer way home, shown as a big arrow.
nonisolated struct Guidance: Equatable, Sendable {
    /// SF Symbol for the arrow, e.g. "arrow.right".
    var symbol: String
    /// Extra rotation for the arrow in degrees (used by the "walk away" fallback arrow).
    var rotation: Double
    var title: String      // "Turn right on 43rd St"
    var detail: String     // "in 80 ft"

    var dictionary: [String: Any] {
        ["symbol": symbol, "rotation": rotation, "title": title, "detail": detail]
    }

    init(symbol: String, rotation: Double = 0, title: String, detail: String) {
        self.symbol = symbol
        self.rotation = rotation
        self.title = title
        self.detail = detail
    }

    init?(dictionary: [String: Any]?) {
        guard let dictionary, let symbol = dictionary["symbol"] as? String,
              let title = dictionary["title"] as? String else { return nil }
        self.init(symbol: symbol, rotation: dictionary["rotation"] as? Double ?? 0, title: title,
                  detail: dictionary["detail"] as? String ?? "")
    }
}

/// Phone → watch: is a walk going on right now? Also carries the latest hotspot
/// warning and the next turn of the calmer way home, so they reach the watch the
/// same reliable ways the walk state does (instant message, saved context, and
/// the watch's check-in every 5 seconds).
nonisolated struct WalkState: Equatable, Sendable {
    var isActive: Bool
    var startTime: Date?
    var dogName: String
    var warning: HotspotWarning? = nil
    var guidance: Guidance? = nil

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
        if let warning { dict["warning"] = warning.dictionary }
        if let guidance { dict["guidance"] = guidance.dictionary }
        return dict
    }

    init(isActive: Bool, startTime: Date?, dogName: String,
         warning: HotspotWarning? = nil, guidance: Guidance? = nil) {
        self.isActive = isActive
        self.startTime = startTime
        self.dogName = dogName
        self.warning = warning
        self.guidance = guidance
    }

    init?(dictionary: [String: Any]) {
        guard dictionary["type"] as? String == "walkState",
              let isActive = dictionary["isActive"] as? Bool else { return nil }
        self.isActive = isActive
        self.startTime = (dictionary["startTime"] as? Double).map(Date.init(timeIntervalSince1970:))
        self.dogName = dictionary["dogName"] as? String ?? "Luna"
        self.warning = HotspotWarning(dictionary: dictionary["warning"] as? [String: Any])
        self.guidance = Guidance(dictionary: dictionary["guidance"] as? [String: Any])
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
