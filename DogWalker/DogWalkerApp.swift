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
//  It also makes the RouteSuggester behind Home's suggested walk.
//

import SwiftUI
import SwiftData

@main
struct DogWalkerApp: App {
    /// The on-phone database. Data saved here survives closing the app.
    let container: ModelContainer
    /// The walk going on right now (if any), shared by Home and the Walk screen.
    let walkController: WalkController
    /// Today's suggested walk and its alternatives (Home).
    let routeSuggester: RouteSuggester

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
        routeSuggester = RouteSuggester(context: container.mainContext)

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
        DebugCommands.register("askNextStep") { controller.simulateAskingNextStep() }
        DebugCommands.register("keepWalking") { controller.chooseNextStep(.keepWalking) }
        DebugCommands.register("headHome") { controller.chooseNextStep(.headHome) }
        DebugCommands.register("redoSetup") { UserDefaults.standard.set(false, forKey: SetupView.completeKey) }
        let suggester = routeSuggester
        DebugCommands.register("forgetLoops") { suggester.forgetLoops() }
        DebugCommands.register("startSuggested") {
            controller.start(route: suggester.chosen?.plan ?? SampleData.clarkParkLoop)
        }
        // The route-update check: Luna reacts on today's suggested walk and the spot is
        // marked "Consistently difficult" on Walk complete (same code as the real screen).
        DebugCommands.register("markSuggestedDifficult") {
            guard let plan = suggester.chosen?.plan else { return }
            let spot = plan.path.point(atFraction: 0.4)
            let now = Date.now
            let walk = Walk(startTime: now.addingTimeInterval(-1200), endTime: now, distanceMiles: plan.miles,
                            routeName: plan.name, route: plan.path)
            walk.isRecorded = true
            context.insert(walk)
            let reaction = Reaction(time: now.addingTimeInterval(-600), location: spot,
                                    placeName: SampleData.placeName(near: spot), kind: .reacted, trigger: .dog)
            context.insert(reaction)
            reaction.walk = walk
            try? context.save()
            let hotspots = (try? context.fetch(FetchDescriptor<Hotspot>())) ?? []
            for place in HotspotRules.places(on: walk, hotspots: hotspots) {
                HotspotRules.apply(.consistentlyDifficult, to: place, context: context)
            }
        }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .environment(walkController)
        .environment(routeSuggester)
        .modelContainer(container)
    }
}
