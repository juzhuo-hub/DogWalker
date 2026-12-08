//
//  DemoWalker.swift
//  DogWalker
//
//  Generated with Claude Code (Anthropic's AI coding assistant).
//
//  Demo mode (Profile > Demo mode): a pretend walker that moves along a path
//  at walking speed (or 2x / 4x for demos), so a walk can be shown anywhere,
//  on a real iPhone or the Simulator, without GPS or Xcode's Simulate Location.
//  It hands its positions to WalkController exactly like real GPS readings
//  (the same `addReading` path), so distance, reactions, hotspot warnings and
//  the calmer way home all work the same. After "Reacted" it stands still
//  while the escape route is worked out, then follows that route instead.
//

import Foundation

@MainActor
final class DemoWalker {
    /// Settings saved by the Profile toggle (UserDefaults keys).
    static let enabledKey = "demoMode"
    static let speedKey = "demoSpeed"
    static var isEnabled: Bool { UserDefaults.standard.bool(forKey: enabledKey) }
    /// 1, 2 or 4 (times walking speed).
    static var speedMultiplier: Double {
        let saved = UserDefaults.standard.integer(forKey: speedKey)
        return [1, 2, 4].contains(saved) ? Double(saved) : 1
    }

    /// A steady walk with a dog: 1.3 m/s, about 2.9 mph.
    static let walkingSpeed = 1.3
    /// One reading a second, like GPS.
    static let secondsBetweenReadings = 1.0

    var onUpdate: ((LocationTracker.Reading) -> Void)?

    private var path = EscapeRoute(path: [], maneuvers: [])
    private var along = 0.0
    private var holding = false
    private var speed = walkingSpeed
    private var timer: Task<Void, Never>?

    /// Starts walking `path` from its first point.
    func start(along newPath: [Coordinate], speedMultiplier: Double) {
        speed = Self.walkingSpeed * speedMultiplier
        follow(newPath)
        timer?.cancel()
        timer = Task { [weak self] in
            var last = Date.now
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(Self.secondsBetweenReadings))
                let now = Date.now
                self?.step(seconds: now.timeIntervalSince(last))
                last = now
            }
        }
        report()
    }

    func stop() {
        timer?.cancel()
        timer = nil
    }

    /// Stand still (keep reporting the same spot), e.g. while the escape route is worked out.
    func hold() {
        holding = true
    }

    /// Switch to a new path (it should start about where the walker is now) and walk it.
    func follow(_ newPath: [Coordinate]) {
        guard !newPath.isEmpty else { return }
        path = EscapeRoute(path: newPath, maneuvers: [])
        along = 0
        holding = false
    }

    private func step(seconds: Double) {
        if !holding {
            // At the end of the path the walker just stays there.
            along = min(path.length, along + speed * seconds)
        }
        report()
    }

    private func report() {
        guard !path.path.isEmpty else { return }
        let here = Geo.point(atAlong: along, in: path)
        let ahead = Geo.point(atAlong: min(path.length, along + 3), in: path)
        let course = here == ahead ? nil : Geo.bearing(from: here, to: ahead)
        onUpdate?(.init(coordinate: here, time: .now, accuracy: 5, course: course))
    }
}
