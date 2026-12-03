//
//  WatchViews.swift
//  DogWalker Watch App
//
//  Generated with Claude Code (Anthropic's AI coding assistant).
//
//  The watch screens, matching the Figma watch designs:
//  idle ("Start a walk on your phone"), the walk screen (big bright-orange
//  "Reacted", amber "Close call"), "Move away from trigger" with a big arrow
//  for the next turn of the calmer way home ("Turn right on 43rd St", "in 80 ft"),
//  "Keep walking or Head home?" (right after Reacted), "What triggered Luna?", "Trigger saved",
//  "You're home" (with End walk), the close-call confirmation, the
//  "Hotspot ahead" warning, and End walk (scroll down on the walk screen;
//  asks "End walk?" first) → "Ending walk…" → "Walk saved".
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
        @Bindable var model = model
        NavigationStack {
            content
                .toolbar {
                    // Walk timer in the top corner, like the design's "12:34".
                    if model.walk.isActive, let start = model.walk.startTime {
                        ToolbarItem(placement: .topBarLeading) {
                            Text(start, style: .timer)
                                .monospacedDigit()
                                .foregroundStyle(.white)
                                .fixedSize()   // walks past 10 min showed "31…" without this
                        }
                    }
                }
        }
        .animation(.easeInOut(duration: 0.2), value: model.screen)
        // Asked before ending, so a bump while holding the leash doesn't end the walk.
        .alert("End walk?", isPresented: $model.confirmingEnd) {
            Button("End", role: .destructive) { model.endWalk() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The walk is saved on your iPhone.")
        }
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
        case .hotspotWarning(let warning):
            HotspotWarningView(warning: warning)
        case .nextStep(let id):
            NextStepView(reactionID: id)
        case .home:
            ArrivedHomeView()
        case .ending:
            EndingWalkView()
        case .walkSaved(let saved):
            WalkSavedView(saved: saved)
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
        // The buttons fill the screen exactly as before; End walk is only
        // reached by scrolling down (or turning the Digital Crown).
        ScrollView {
            VStack(spacing: 14) {
                buttons
                    .containerRelativeFrame(.vertical)
                endWalkButton
                    .padding(.bottom, 6)
            }
        }
        .scrollIndicators(.hidden)
    }

    private var endWalkButton: some View {
        Button(action: model.askToEndWalk) {
            Label("End walk", systemImage: "stop.fill")
                .font(.headline)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(Capsule().fill(Color.dwWatchGray))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 4)
    }

    private var buttons: some View {
        VStack(spacing: 6) {
            // After a reaction, the next turn home stays in view above the buttons.
            if let guidance = model.walk.guidance {
                NextTurnStrip(guidance: guidance)
            }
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
                            .minimumScaleFactor(0.45)
                            .padding(.horizontal, 8)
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

            // Hidden while the next-turn strip is showing, to keep Reacted big.
            if model.walk.guidance == nil {
                Text("Pinch to log")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 4)
    }
}

// MARK: - After "Reacted": move away

struct MoveAwayView: View {
    @Environment(WatchWalkModel.self) private var model
    let reactionID: UUID

    var body: some View {
        VStack(spacing: 2) {
            arrow
                .frame(height: 50)
            Text("MOVE AWAY FROM TRIGGER")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Color.dwTealBright)
                .padding(.top, 2)
            Text(model.walk.guidance?.title ?? (model.escapeFinished ? "You're clear" : "Calmly turn away"))
                .font(.system(.title3, weight: .bold))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .contentTransition(.opacity)
            Text(model.walk.guidance?.detail ?? (model.escapeFinished ? "Tap when \(model.walk.dogName) is calm" : "Finding a calmer way…"))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .monospacedDigit()
            Spacer(minLength: 4)
            Button {
                model.momentPassed(reactionID)
            } label: {
                Text("Moment Passed")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(Capsule().fill(Color.dwTeal))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 4)
        // Soft teal glow behind the arrow, like the Figma watch screen.
        .background(alignment: .top) {
            RadialGradient(colors: [Color.dwTeal.opacity(0.45), .clear], center: .top, startRadius: 0, endRadius: 140)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
        .animation(.easeInOut(duration: 0.3), value: model.walk.guidance)
    }

    private var arrow: some View {
        Image(systemName: model.walk.guidance?.symbol ?? (model.escapeFinished ? "checkmark" : "arrow.uturn.down"))
            .font(.system(size: 44, weight: .bold))
            .foregroundStyle(Color.dwTealBright)
            .rotationEffect(.degrees(model.walk.guidance?.rotation ?? 0))
            .shadow(color: Color.dwTealBright.opacity(0.5), radius: 8)
            .accessibilityHidden(true)
    }
}

/// Small "next turn" line on the walk screen while heading home after a reaction.
struct NextTurnStrip: View {
    let guidance: Guidance

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: guidance.symbol)
                .font(.system(size: 13, weight: .bold))
                .rotationEffect(.degrees(guidance.rotation))
                .foregroundStyle(Color.dwTealBright)
            Text(guidance.title)
                .font(.system(size: 12, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 2)
            Text(guidance.detail)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Capsule().fill(Color.dwTeal.opacity(0.25)))
    }
}

// MARK: - Hotspot warning

struct HotspotWarningView: View {
    @Environment(WatchWalkModel.self) private var model
    let warning: HotspotWarning

    var body: some View {
        VStack(spacing: 3) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(Color.dwReacted)
            Text("HOTSPOT AHEAD")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Color.dwReacted)
            Text(warning.name)
                .font(.system(.headline, weight: .bold))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
            Text(warning.reactionCount == 0 ? "A place you marked to avoid"
                 : "\(warning.reactionCount) reaction\(warning.reactionCount == 1 ? "" : "s") here")
                .font(.footnote)
                .foregroundStyle(.secondary)
            if let trigger = warning.usualTrigger {
                Text(trigger)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.dwCloseCall)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.dwCloseCall.opacity(0.18)))
            }
            Spacer(minLength: 4)
            Button(action: model.dismissWarning) {
                Text("Got it")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(Capsule().fill(Color.dwTeal))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 4)
        .background(alignment: .top) {
            RadialGradient(colors: [Color.dwReacted.opacity(0.35), .clear], center: .top, startRadius: 0, endRadius: 130)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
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
                    ForEach(model.triggerChoices, id: \.self) { trigger in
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
                Button("Skip for now") { model.skipTrigger(reactionID) }
                    .buttonStyle(.plain)
                    .font(.footnote)
                    .foregroundStyle(Color.dwTealBright)
                    .padding(.top, 2)
            }
        }
    }
}

// MARK: - Keep walking or Head home? (right after Reacted)

struct NextStepView: View {
    @Environment(WatchWalkModel.self) private var model
    let reactionID: UUID

    var body: some View {
        VStack(spacing: 6) {
            Text("Keep walking or head home?")
                .font(.system(.headline, weight: .bold))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                model.choose(.keepWalking, for: reactionID)
            } label: {
                Label("Keep walking", systemImage: "arrow.triangle.merge")
                    .font(.system(.title3, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(RoundedRectangle(cornerRadius: 18).fill(Color.dwTeal))
            }
            .buttonStyle(.plain)
            Button {
                model.choose(.headHome, for: reactionID)
            } label: {
                Label("Head home", systemImage: "house.fill")
                    .font(.system(.title3, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(RoundedRectangle(cornerRadius: 18).fill(Color.dwWatchGray))
            }
            .buttonStyle(.plain)
            // "Keep walking in 7 s"
            if let deadline = model.nextStepDeadline {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text("Keep walking in \(max(0, Int(deadline.timeIntervalSince(context.date).rounded(.up)))) s")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
        }
        .padding(.horizontal, 4)
    }
}

// MARK: - You're home

struct ArrivedHomeView: View {
    @Environment(WatchWalkModel.self) private var model

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: "house.fill")
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(Color.dwTealBright)
                .shadow(color: Color.dwTealBright.opacity(0.5), radius: 8)
            Text("You're home")
                .font(.system(.title3, weight: .bold))
            Text("Nice job staying calm with \(model.walk.dogName).")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 4)
            Button(action: model.askToEndWalk) {
                Text("End walk")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(Capsule().fill(Color.dwTeal))
            }
            .buttonStyle(.plain)
            Button("Not yet", action: model.notHomeYet)
                .buttonStyle(.plain)
                .font(.footnote)
                .foregroundStyle(Color.dwTealBright)
        }
        .padding(.horizontal, 4)
        .background(alignment: .top) {
            RadialGradient(colors: [Color.dwTeal.opacity(0.45), .clear], center: .top, startRadius: 0, endRadius: 140)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
    }
}

// MARK: - Ending the walk

struct EndingWalkView: View {
    @Environment(WatchWalkModel.self) private var model
    @State private var shownAt = Date.now

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            // After 8 s with no answer the phone is probably out of reach.
            let waiting = context.date.timeIntervalSince(shownAt) > 8
            VStack(spacing: 8) {
                ProgressView()
                Text("Ending walk…")
                    .font(.system(.title3, weight: .bold))
                Text(waiting ? "Waiting for your iPhone. The walk ends once it’s back in reach."
                             : "Saving on your iPhone")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if waiting {
                    Button("Back", action: model.stopWaitingForEnd)
                        .buttonStyle(.plain)
                        .font(.footnote)
                        .foregroundStyle(Color.dwTealBright)
                }
            }
            .padding(.horizontal, 6)
        }
    }
}

struct WalkSavedView: View {
    @Environment(WatchWalkModel.self) private var model
    let saved: WalkSaved

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: "checkmark")
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(Color.dwTealBright)
            Text("Walk saved")
                .font(.system(.title3, weight: .bold))
            HStack(spacing: 10) {
                stat("\(saved.minutes)", unit: "min")
                stat(String(format: "%.1f", saved.miles), unit: "mi")   // same rounding as Walk complete
            }
            Text("\(saved.reactions) reaction\(saved.reactions == 1 ? "" : "s")"
                 + (saved.closeCalls > 0 ? " · \(saved.closeCalls) close call\(saved.closeCalls == 1 ? "" : "s")" : ""))
                .font(.footnote)
                .foregroundStyle(saved.reactions > 0 ? Color.dwReacted : .secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button(action: model.doneWithSummary) {
                Text("Done")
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

    private func stat(_ value: String, unit: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text(value)
                .font(.system(.title2, design: .rounded, weight: .bold))
                .monospacedDigit()
            Text(unit)
                .font(.footnote)
                .foregroundStyle(.secondary)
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
