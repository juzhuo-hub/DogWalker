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
    var nextStep: String?

    var dictionary: [String: Any] {
        var fields: [String: Any] = ["symbol": symbol, "rotation": rotation, "title": title, "detail": detail]
        fields["nextStep"] = nextStep
        return fields
    }

    init(symbol: String, rotation: Double = 0, title: String, detail: String, nextStep: String? = nil) {
        self.symbol = symbol
        self.rotation = rotation
        self.title = title
        self.detail = detail
        self.nextStep = nextStep
    }

    init?(dictionary: [String: Any]?) {
        guard let dictionary, let symbol = dictionary["symbol"] as? String,
              let title = dictionary["title"] as? String else { return nil }
        self.init(symbol: symbol, rotation: dictionary["rotation"] as? Double ?? 0, title: title,
                  detail: dictionary["detail"] as? String ?? "", nextStep: dictionary["nextStep"] as? String)
    }
}

/// Phone → watch: the walk that just ended and was saved, for the watch's "Walk saved" screen.
nonisolated struct WalkSaved: Equatable, Sendable {
    var startTime: Date
    var endTime: Date
    var miles: Double
    var reactions: Int     // "Reacted" taps
    var closeCalls: Int

    var minutes: Int { max(0, Int((endTime.timeIntervalSince(startTime) / 60).rounded())) }

    var dictionary: [String: Any] {
        ["start": startTime.timeIntervalSince1970, "end": endTime.timeIntervalSince1970,
         "miles": miles, "reactions": reactions, "closeCalls": closeCalls]
    }

    init(startTime: Date, endTime: Date, miles: Double, reactions: Int, closeCalls: Int) {
        self.startTime = startTime
        self.endTime = endTime
        self.miles = miles
        self.reactions = reactions
        self.closeCalls = closeCalls
    }

    init?(dictionary: [String: Any]?) {
        guard let dictionary, let start = dictionary["start"] as? Double, let end = dictionary["end"] as? Double
        else { return nil }
        self.init(startTime: Date(timeIntervalSince1970: start), endTime: Date(timeIntervalSince1970: end),
                  miles: dictionary["miles"] as? Double ?? 0, reactions: dictionary["reactions"] as? Int ?? 0,
                  closeCalls: dictionary["closeCalls"] as? Int ?? 0)
    }
}

/// What the walker picked after a reaction, once the moment passed.
nonisolated enum NextStep: String, Sendable {
    case keepWalking   // rejoin the rest of the planned route, avoiding the reaction spot
    case headHome      // follow the calmer way home
}

/// Phone → watch: is a walk going on right now? Also carries the latest hotspot
/// warning, the next turn of the calmer way home, the "Keep walking / Head home"
/// choice, and "You're home", so they reach the watch the same reliable ways the
/// walk state does (instant message, saved context, and the watch's check-in
/// every 5 seconds).
nonisolated struct WalkState: Equatable, Sendable {
    var isActive: Bool
    var startTime: Date?
    var dogName: String
    var warning: HotspotWarning? = nil
    var guidance: Guidance? = nil
    /// The reaction (watch id) whose "Keep walking / Head home" choice has been made,
    /// on either device (or by the 10-second default), so the other one stops asking.
    var decidedReaction: String? = nil
    /// True once the calmer way home reached home: show "You're home" and End walk.
    var atHome = false
    /// The trigger picker's choices: the four standard ones plus any added in setup.
    var triggers: [String] = []
    /// After a walk ends: what was saved (time, distance, reactions), for the watch's "Walk saved" screen.
    var saved: WalkSaved? = nil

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
        if let decidedReaction { dict["decided"] = decidedReaction }
        if atHome { dict["atHome"] = true }
        if !triggers.isEmpty { dict["triggers"] = triggers }
        if let saved { dict["saved"] = saved.dictionary }
        return dict
    }

    init(isActive: Bool, startTime: Date?, dogName: String,
         warning: HotspotWarning? = nil, guidance: Guidance? = nil,
         decidedReaction: String? = nil, atHome: Bool = false, triggers: [String] = [],
         saved: WalkSaved? = nil) {
        self.isActive = isActive
        self.startTime = startTime
        self.dogName = dogName
        self.warning = warning
        self.guidance = guidance
        self.decidedReaction = decidedReaction
        self.atHome = atHome
        self.triggers = triggers
        self.saved = saved
    }

    init?(dictionary: [String: Any]) {
        guard dictionary["type"] as? String == "walkState",
              let isActive = dictionary["isActive"] as? Bool else { return nil }
        self.isActive = isActive
        self.startTime = (dictionary["startTime"] as? Double).map(Date.init(timeIntervalSince1970:))
        self.dogName = dictionary["dogName"] as? String ?? "Luna"
        self.warning = HotspotWarning(dictionary: dictionary["warning"] as? [String: Any])
        self.guidance = Guidance(dictionary: dictionary["guidance"] as? [String: Any])
        self.decidedReaction = dictionary["decided"] as? String
        self.atHome = dictionary["atHome"] as? Bool ?? false
        self.triggers = dictionary["triggers"] as? [String] ?? []
        self.saved = WalkSaved(dictionary: dictionary["saved"] as? [String: Any])
    }
}

/// Watch → phone: something the user tapped on the watch.
nonisolated enum WatchEvent: Sendable {
    /// A new "Reacted" or "Close call". `kind` is "Reacted" or "Close call".
    case reaction(id: UUID, kind: String, time: Date)
    /// The trigger picked for an earlier reaction: "Dog", "Bike/Car", "Kid", "Other",
    /// or a trigger added in setup ("Skateboards").
    case trigger(reactionID: UUID, trigger: String)
    /// (No longer sent: the phone asks "Keep walking or Head home?" as soon as a reaction arrives.)
    case askingNextStep(reactionID: UUID)
    /// The answer to "Keep walking or Head home?".
    case nextStep(reactionID: UUID, step: NextStep)
    /// "End walk" on the watch (below the walk buttons, or on "You're home").
    /// `walkStart` says which walk to end, so a late message can't end a newer walk.
    /// `id` keeps it from ending twice.
    case endWalk(id: UUID, walkStart: Date?)

    var dictionary: [String: Any] {
        switch self {
        case let .reaction(id, kind, time):
            return ["type": "reaction", "id": id.uuidString, "kind": kind, "time": time.timeIntervalSince1970]
        case let .trigger(reactionID, trigger):
            return ["type": "trigger", "id": reactionID.uuidString, "trigger": trigger]
        case let .askingNextStep(reactionID):
            return ["type": "askingNextStep", "id": reactionID.uuidString]
        case let .nextStep(reactionID, step):
            return ["type": "nextStep", "id": reactionID.uuidString, "step": step.rawValue]
        case let .endWalk(id, walkStart):
            var dict: [String: Any] = ["type": "endWalk", "id": id.uuidString]
            if let walkStart { dict["start"] = walkStart.timeIntervalSince1970 }
            return dict
        }
    }

    /// A unique key for the watch's outbox (so a retry doesn't send it twice at once).
    var key: String {
        switch self {
        case let .reaction(id, _, _): return "reaction-\(id.uuidString)"
        case let .trigger(id, _): return "trigger-\(id.uuidString)"
        case let .askingNextStep(id): return "asking-\(id.uuidString)"
        case let .nextStep(id, _): return "nextStep-\(id.uuidString)"
        case let .endWalk(id, _): return "endWalk-\(id.uuidString)"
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
        case "askingNextStep":
            self = .askingNextStep(reactionID: id)
        case "nextStep":
            guard let step = (dictionary["step"] as? String).flatMap(NextStep.init(rawValue:)) else { return nil }
            self = .nextStep(reactionID: id, step: step)
        case "endWalk":
            self = .endWalk(id: id, walkStart: (dictionary["start"] as? Double).map(Date.init(timeIntervalSince1970:)))
        default:
            return nil
        }
    }
}
