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

    var body: some Scene {
        WindowGroup {
            WatchRootView()
                .environment(model)
        }
    }
}
