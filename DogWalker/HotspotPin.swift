import SwiftUI
import SwiftData

struct HotspotPin: View {
    let spot: Hotspot
    var active = true
    @State private var details = false

    var body: some View {
        Button { details = true } label: {
            ZStack {
                Circle().fill(Color.dwOrange.opacity(active ? 0.25 : 0.12)).frame(width: 34, height: 34)
                Circle().fill(active ? Color.dwOrange : Color.gray).frame(width: 10, height: 10)
            }
            .frame(width: 44, height: 44).contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Hotspot details for \(spot.name)")
        .sheet(isPresented: $details) { HotspotDetails(spot: spot, active: active) }
    }
}

private struct HotspotDetails: View {
    @Environment(\.dismiss) private var dismiss
    @Query private var reactions: [Reaction]
    let spot: Hotspot
    let active: Bool
    var body: some View {
        let history = HotspotRules.countedReactions(near: spot.location, in: reactions)
        let triggers = Dictionary(grouping: history.filter { $0.trigger != .notSet }, by: \.triggerName)
        NavigationStack {
            List {
                Section {
                    Text(spot.name).font(.headline)
                    Text(active ? spot.status.rawValue : "No longer active")
                    if spot.fromSetup { Text("Marked as a place to avoid in your dog's profile.") }
                }
                Section("Triggers from previous walks") {
                    if triggers.isEmpty { Text("No trigger recorded here yet.") }
                    ForEach(triggers.keys.sorted(), id: \.self) { name in
                        LabeledContent(name, value: String(triggers[name]?.count ?? 0))
                    }
                }
            }
            .navigationTitle("Hotspot details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
        .presentationDetents([.medium, .large])
    }
}
