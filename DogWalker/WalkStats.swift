//
//  WalkStats.swift
//  DogWalker
//
//  Generated with Claude Code (Anthropic's AI coding assistant).
//
//  Shared math for the numbers shown in the app (Home stats row, data test screen).
//  A "week" is a rolling 7 days: "this week" = today and the 6 days before it,
//  "last week" = the 7 days before that, and so on.
//

import Foundation

enum WalkStats {

    /// The date range for a week. weeksAgo 0 = this week, 1 = last week, ...
    static func week(_ weeksAgo: Int, now: Date = .now, calendar: Calendar = .current) -> Range<Date> {
        let startOfTomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))!
        let end = calendar.date(byAdding: .day, value: -7 * weeksAgo, to: startOfTomorrow)!
        let start = calendar.date(byAdding: .day, value: -7, to: end)!
        return start..<end
    }

    /// How many reactions (or close calls) happened in a given week.
    static func count(_ kind: ReactionKind, in reactions: [Reaction], weeksAgo: Int, now: Date = .now) -> Int {
        let range = week(weeksAgo, now: now)
        return reactions.filter { $0.kind == kind && range.contains($0.time) }.count
    }

    /// How many walks in a given week had no reactions (close calls are OK).
    static func calmWalks(in walks: [Walk], weeksAgo: Int, now: Date = .now) -> Int {
        let range = week(weeksAgo, now: now)
        return walks.filter { range.contains($0.startTime) && $0.isCalm }.count
    }
}
