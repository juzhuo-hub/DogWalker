//
//  DogWalkerApp.swift
//  DogWalker
//
//  Created by Julia Zhuo on 11/30/26.
//
//  Edited with Claude Code (Anthropic's AI coding assistant):
//  the app opens on Home (inside the tab bar), and sets up saved
//  data (SwiftData) with Luna's sample data, dated to end yesterday,
//  and connects to the watch (WatchConnectivity) for live walks.
//

import SwiftUI
import SwiftData

@main
struct DogWalkerApp: App {
    /// The on-phone database. Data saved here survives closing the app.
    let container: ModelContainer
    /// The walk going on right now (if any), shared by Home and the Walk screen.
    let walkController: WalkController

    init() {
        do {
            container = try ModelContainer(for: Schema(SampleData.modelTypes))
        } catch {
            fatalError("Could not open the app's saved data: \(error)")
        }
        SampleData.prepare(in: container.mainContext)

        let connectivity = PhoneConnectivity()
        walkController = WalkController(context: container.mainContext, connectivity: connectivity)
        connectivity.activate()   // after WalkController is listening, so no watch message is missed

        #if DEBUG
        // Terminal shortcuts for testing (see DebugCommands.swift).
        let controller = walkController
        DebugCommands.register("startWalk") { controller.start(route: SampleData.clarkParkLoop) }
        DebugCommands.register("startBaltimoreWalk") { controller.start(route: SampleData.baltimoreAveLoop) }
        DebugCommands.register("endWalk") { controller.end() }
        DebugCommands.register("reacted") { controller.simulateWatchTap(.reacted) }
        DebugCommands.register("closeCall") { controller.simulateWatchTap(.closeCall) }
        DebugCommands.register("demoOn4x") {
            UserDefaults.standard.set(true, forKey: DemoWalker.enabledKey)
            UserDefaults.standard.set(4, forKey: DemoWalker.speedKey)
        }
        DebugCommands.register("demoOff") { UserDefaults.standard.set(false, forKey: DemoWalker.enabledKey) }
        let context = container.mainContext
        DebugCommands.register("reloadSampleData") { SampleData.reload(into: context) }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .environment(walkController)
        .modelContainer(container)
    }
}
