//
//  DogWalkerApp.swift
//  DogWalker Watch App
//
//  Created by Julia Zhuo on 11/30/26.
//
//  Edited with Claude Code (Anthropic's AI coding assistant):
//  opens on the walk / idle screens and connects to the phone.
//

import SwiftUI

@main
struct DogWalker_Watch_AppApp: App {
    @State private var model = WatchWalkModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            WatchRootView()
                .environment(model)
        }
        // Each time the app comes to the front, check with the phone.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { model.refresh() }
        }
    }
}
