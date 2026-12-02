//
//  DebugCommands.swift
//  (an identical copy lives in both the DogWalker and DogWalker Watch App folders)
//
//  Generated with Claude Code (Anthropic's AI coding assistant).
//
//  DEBUG BUILDS ONLY. Lets you "press" app buttons from the Mac's Terminal,
//  so the phone + watch flow can be tested without clicking in the simulators.
//  Each command calls the same code the real button calls. Example:
//
//    xcrun simctl spawn "iPhone + Watch" notifyutil -p com.juliazhuo.dogwalker.debug.startWalk
//
//  Commands are listed where they are registered (DogWalkerApp.swift on the
//  phone, WatchWalkModel.swift on the watch). Not included in Release builds.
//

#if DEBUG
import Foundation

nonisolated enum DebugCommands {
    static let prefix = "com.juliazhuo.dogwalker.debug."
    nonisolated(unsafe) private static var handlers: [String: @MainActor () -> Void] = [:]

    /// Run `handler` (on the main thread) whenever the notification `prefix + name` is posted.
    @MainActor
    static func register(_ name: String, _ handler: @escaping @MainActor () -> Void) {
        let fullName = prefix + name
        handlers[fullName] = handler
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(), nil,
            { _, _, name, _, _ in
                guard let name = name?.rawValue as String? else { return }
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { DebugCommands.handlers[name]?() }
                }
            },
            fullName as CFString, nil, .deliverImmediately)
    }
}
#endif
