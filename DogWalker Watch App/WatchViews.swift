//
//  WatchViews.swift
//  DogWalker Watch App
//
//  Generated with Claude Code (Anthropic's AI coding assistant).
//
//  The watch screens, matching the Figma watch designs:
//  idle ("Start a walk on your phone"), the walk screen (big bright-orange
//  "Reacted", amber "Close call"), "Move away from trigger", "What triggered Luna?",
//  "Trigger saved", and the close-call confirmation.
//

import SwiftUI

// MARK: - Colors (same brand colors as the phone app)

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
    static let dwTeal = Color(hex: 0x2A9D8F)       // buttons
    static let dwTealBright = Color(hex: 0x5ED6C4) // arrow, small teal text on black
    // Same reaction colors as the phone's map dots and legend.
    static let dwReacted = Color(hex: 0xF77F00)    // "Reacted": bright orange
    static let dwCloseCall = Color(hex: 0xFFC300)  // "Close call": bright amber
    static let dwWatchGray = Color(hex: 0x2C2C2E)  // trigger buttons
}

// MARK: - Root

struct WatchRootView: View {
    @Environment(WatchWalkModel.self) private var model

    var body: some View {
        NavigationStack {
            content
                .toolbar {
                    // Walk timer in the top corner, like the design's "12:34".
                    if model.walk.isActive, let start = model.walk.startTime {
                        ToolbarItem(placement: .topBarLeading) {
                            Text(start, style: .timer)
                                .monospacedDigit()
                                .foregroundStyle(.white)
                        }
                    }
                }
        }
        .animation(.easeInOut(duration: 0.2), value: model.screen)
    }

    @ViewBuilder private var content: some View {
        switch model.screen {
        case .walk:
            if model.walk.isActive { WalkButtonsView() } else { IdleView() }
        case .moveAway(let id):
            MoveAwayView(reactionID: id)
        case .pickTrigger(let id):
            TriggerPickerView(reactionID: id)
        case .triggerSaved:
            ConfirmationView(title: "Trigger saved", message: "You can edit it later in your Walk Report.")
        case .closeCallLogged:
            ConfirmationView(title: "Close call logged", message: "Nice work keeping \(model.walk.dogName) calm.",
                             color: .dwCloseCall)
        }
    }
}

// MARK: - No walk yet

struct IdleView: View {
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "pawprint.fill")
                .font(.system(size: 30))
                .foregroundStyle(Color.dwTealBright)
            Text("Start a walk on your phone")
                .font(.headline)
                .multilineTextAlignment(.center)
            Text("This screen switches on its own when the walk begins.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 6)
    }
}

// MARK: - Walk screen

struct WalkButtonsView: View {
    @Environment(WatchWalkModel.self) private var model

    var body: some View {
        VStack(spacing: 6) {
            Button(action: model.reacted) {
                // The square frame keeps the word inside the circle on every watch size.
                Circle()
                    .fill(Color.dwReacted)
                    .aspectRatio(1, contentMode: .fit)
                    .overlay {
                        Text("Reacted")
                            .font(.system(size: 26, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .padding(.horizontal, 10)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .handGestureShortcut(.primaryAction)   // double-tap / pinch logs a reaction
            .accessibilityHint("Logs a reaction at this spot")

            Button(action: model.closeCall) {
                Text("Close call")
                    .font(.system(.headline, weight: .semibold))
                    .foregroundStyle(.black)   // dark text reads better on amber
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(Capsule().fill(Color.dwCloseCall))
            }
            .buttonStyle(.plain)

            Text("Pinch to log")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 4)
    }
}

// MARK: - After "Reacted": move away

struct MoveAwayView: View {
    @Environment(WatchWalkModel.self) private var model
    let reactionID: UUID

    var body: some View {
        VStack(spacing: 4) {
            // Placeholder arrow; real turn-by-turn directions come later.
            Image(systemName: "arrow.uturn.backward")
                .font(.system(size: 34, weight: .bold))
                .foregroundStyle(Color.dwTealBright)
            Text("MOVE AWAY FROM TRIGGER")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Color.dwTealBright)
            Text("Calmly turn away")
                .font(.system(.title3, weight: .bold))
                .multilineTextAlignment(.center)
            Text("Give \(model.walk.dogName) some space")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Spacer(minLength: 4)
            Button {
                model.momentPassed(reactionID)
            } label: {
                Text("Moment passed")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(Capsule().fill(Color.dwTeal))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 4)
    }
}

// MARK: - What triggered Luna?

struct TriggerPickerView: View {
    @Environment(WatchWalkModel.self) private var model
    let reactionID: UUID

    private let columns = [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)]

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Text("What triggered \(model.walk.dogName)?")
                    .font(.headline)
                    .multilineTextAlignment(.center)
                LazyVGrid(columns: columns, spacing: 6) {
                    ForEach(WatchWalkModel.triggers, id: \.self) { trigger in
                        Button {
                            model.pick(trigger, for: reactionID)
                        } label: {
                            Text(trigger)
                                .font(.system(.body, weight: .semibold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                                .frame(maxWidth: .infinity, minHeight: 40)
                                .background(RoundedRectangle(cornerRadius: 12).fill(Color.dwWatchGray))
                        }
                        .buttonStyle(.plain)
                    }
                }
                Button("Skip for now", action: model.skipTrigger)
                    .buttonStyle(.plain)
                    .font(.footnote)
                    .foregroundStyle(Color.dwTealBright)
                    .padding(.top, 2)
            }
        }
    }
}

// MARK: - Check-mark confirmation

struct ConfirmationView: View {
    let title: String
    let message: String
    var color: Color = .dwTealBright

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "checkmark")
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(color)
            Text(title)
                .font(.system(.title3, weight: .bold))
                .multilineTextAlignment(.center)
            Text(message)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 6)
    }
}

#Preview {
    WatchRootView()
        .environment(WatchWalkModel())
}
