//
//  DogWalkerApp.swift
//  DogWalker
//
//  Created by Julia Zhuo on 11/30/26.
//
//  Edited with Claude Code (Anthropic's AI coding assistant):
//  the app opens on the "Hello Styles" screen, and sets up saved
//  data (SwiftData) with Luna's sample data on first launch.
//

import SwiftUI
import SwiftData

@main
struct DogWalkerApp: App {
    /// The on-phone database. Data saved here survives closing the app.
    let container: ModelContainer

    init() {
        do {
            container = try ModelContainer(for: Schema(SampleData.modelTypes))
        } catch {
            fatalError("Could not open the app's saved data: \(error)")
        }
        SampleData.loadIfEmpty(into: container.mainContext)
    }

    var body: some Scene {
        WindowGroup {
            HelloStylesView()
        }
        .modelContainer(container)
    }
}
