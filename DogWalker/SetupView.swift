//
//  SetupView.swift
//  DogWalker
//
//  Generated with Claude Code (Anthropic's AI coding assistant).
//
//  The setup flow, shown the first time the app opens (before the first walk)
//  and again from Profile > Redo setup. Three short steps, in the app's
//  card style:
//    1. the dog's name and photo,
//    2. which triggers bother her (Dog, Bike/Car, Kid, Other, plus any the
//       user types in),
//    3. places she dislikes: tap the map or search an address, and mark each
//       "Temporarily stressful" or "Consistently difficult".
//  "Finish setup" saves it all to the dog profile. Disliked places are saved
//  as hotspots right away, so Home's suggested walk avoids them immediately.
//  Redo setup starts from what's saved now (e.g. Luna's sample data).
//

import SwiftUI
import SwiftData
import MapKit
import PhotosUI

struct SetupView: View {
    /// UserDefaults key: true once setup has been finished (Profile > Redo setup clears it).
    static let completeKey = "setupComplete"

    @Environment(\.modelContext) private var context
    @Query private var profiles: [DogProfile]
    @Query private var hotspots: [Hotspot]
    let onFinish: () -> Void

    /// A disliked place being edited (saved as a Hotspot on Finish).
    struct DraftPlace: Identifiable {
        let id = UUID()
        var name: String
        var location: Coordinate
        var status: HotspotStatus
        /// The hotspot this came from, if it's already saved.
        var existing: Hotspot?
    }

    private static let stepCount = 3
    @State private var step = 0
    @State private var loaded = false
    @State private var name = ""
    @State private var photoData: Data?
    @State private var photoItem: PhotosPickerItem?
    @State private var triggers: Set<Trigger> = []
    @State private var customTriggers: [String] = []
    @State private var newTrigger = ""
    @State private var places: [DraftPlace] = []
    /// Saved hotspots taken off the list (no longer "places she dislikes").
    @State private var removed: [Hotspot] = []

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var dogName: String { trimmedName.isEmpty ? "your dog" : trimmedName }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    switch step {
                    case 0: nameStep
                    case 1: triggerStep
                    default: SetupPlacesStep(dogName: dogName, places: $places, removed: $removed)
                    }
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .dwScrollAnchor()
            bottomBar
        }
        .background(Color.dwOffWhite)
        .animation(.easeInOut(duration: 0.25), value: step)
        .onAppear(perform: load)
        .onChange(of: photoItem) { _, item in loadPhoto(item) }
        #if DEBUG
        .onAppear {
            // Terminal shortcuts for screenshots (see DebugCommands.swift).
            DebugCommands.register("setup.next") { if step < Self.stepCount - 1 { step += 1 } }
            DebugCommands.register("setup.finish") { finish() }
            DebugCommands.register("setup.addSkateboards") {
                newTrigger = "Skateboards"
                addCustomTrigger()
            }
        }
        #endif
    }

    // MARK: Top and bottom bars

    private var topBar: some View {
        HStack {
            Button {
                step -= 1
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Color.dwTextPrimary)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .opacity(step > 0 ? 1 : 0)
            .disabled(step == 0)
            .accessibilityLabel("Back")
            Spacer()
            // Progress: one pill per step, filled up to this one.
            HStack(spacing: 6) {
                ForEach(0..<Self.stepCount, id: \.self) { index in
                    Capsule()
                        .fill(index <= step ? Color.dwTeal : Color.dwTextSecondary.opacity(0.2))
                        .frame(width: index == step ? 28 : 14, height: 6)
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Step \(step + 1) of \(Self.stepCount)")
            Spacer()
            Text("\(step + 1) of \(Self.stepCount)")
                .font(DWFont.caption.weight(.medium))
                .foregroundStyle(Color.dwTextSecondary)
                .frame(width: 44)
        }
        .padding(.horizontal, 12)
        .padding(.top, 4)
    }

    private var bottomBar: some View {
        VStack(spacing: 8) {
            Button(step < Self.stepCount - 1 ? "Continue" : "Finish setup") {
                if step < Self.stepCount - 1 { step += 1 } else { finish() }
            }
            .buttonStyle(.dwPrimary)
            .disabled(trimmedName.isEmpty)
            .opacity(trimmedName.isEmpty ? 0.5 : 1)
            Text(footer)
                .font(DWFont.caption)
                .foregroundStyle(Color.dwTextSecondary)
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(Color.dwOffWhite)
    }

    private var footer: String {
        switch step {
        case 0: return "You can change any of this later in Profile."
        case 1: return "Pick as many as you like, or none."
        default: return places.isEmpty ? "No places yet? You can skip this." : "Routes will steer around these right away."
        }
    }

    // MARK: Step 1: name and photo

    private var nameStep: some View {
        VStack(alignment: .leading, spacing: 20) {
            SetupHeader(eyebrow: "LET'S GET STARTED", title: "Who are we walking?",
                        subtitle: "A few details help DogWalker plan calmer walks.")
            PhotosPicker(selection: $photoItem, matching: .images) {
                VStack(spacing: 10) {
                    ZStack(alignment: .bottomTrailing) {
                        photo
                            .frame(width: 128, height: 128)
                            .clipShape(Circle())
                            .overlay(Circle().stroke(.white, lineWidth: 3))
                            .shadow(color: .black.opacity(0.1), radius: 6, y: 2)
                        Image(systemName: "camera.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 36, height: 36)
                            .background(Color.dwTeal, in: Circle())
                            .overlay(Circle().stroke(.white, lineWidth: 2))
                    }
                    Text(photoData == nil ? "Add a photo" : "Change photo")
                        .font(DWFont.body.weight(.semibold))
                        .foregroundStyle(Color.dwTeal)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 8) {
                Text("NAME")
                    .font(DWFont.eyebrow)
                    .foregroundStyle(Color.dwTextSecondary)
                TextField("Your dog's name", text: $name)
                    .font(.system(.title3, weight: .semibold))
                    .foregroundStyle(Color.dwTextPrimary)
                    .textInputAutocapitalization(.words)
                    .submitLabel(.done)
            }
            .dwCard()
        }
    }

    @ViewBuilder private var photo: some View {
        if let photoData, let image = UIImage(data: photoData) {
            Image(uiImage: image).resizable().scaledToFill()
        } else {
            Image(systemName: "dog.fill")
                .font(.system(size: 52))
                .foregroundStyle(Color.dwTeal)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.dwTealLight)
                .background(Color.white)
        }
    }

    // MARK: Step 2: triggers

    private var triggerStep: some View {
        VStack(alignment: .leading, spacing: 20) {
            SetupHeader(eyebrow: "TRIGGERS", title: "What bothers \(dogName)?",
                        subtitle: "Suggested walks steer around streets where these usually show up.")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(Trigger.choices, id: \.self) { trigger in
                    TriggerTile(trigger: trigger, isSelected: triggers.contains(trigger)) {
                        if triggers.contains(trigger) { triggers.remove(trigger) } else { triggers.insert(trigger) }
                    }
                }
            }
            customTriggerCard
        }
    }

    private var customTriggerCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Something else?")
                .font(DWFont.headline)
                .foregroundStyle(Color.dwTextPrimary)
            HStack(spacing: 10) {
                TextField("e.g. Skateboards", text: $newTrigger)
                    .font(DWFont.body)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .background(Color.dwOffWhite, in: Capsule())
                    .overlay(Capsule().stroke(Color.black.opacity(0.08)))
                    .submitLabel(.done)
                    .onSubmit(addCustomTrigger)
                Button(action: addCustomTrigger) {
                    Image(systemName: "plus")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 42, height: 42)
                        .background(Color.dwTeal, in: Circle())
                }
                .buttonStyle(.plain)
                .disabled(newTrigger.trimmingCharacters(in: .whitespaces).isEmpty)
                .accessibilityLabel("Add trigger")
            }
            if !customTriggers.isEmpty {
                FlowLayout(spacing: 8) {
                    ForEach(customTriggers, id: \.self) { trigger in
                        HStack(spacing: 6) {
                            Text(trigger)
                                .font(DWFont.caption.weight(.semibold))
                            Button {
                                customTriggers.removeAll { $0 == trigger }
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 10, weight: .bold))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Remove \(trigger)")
                        }
                        .foregroundStyle(Color(hex: 0x1E6F65))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Color.dwTealLight, in: Capsule())
                    }
                }
            }
        }
        .dwCard()
    }

    private func addCustomTrigger() {
        let trigger = newTrigger.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trigger.isEmpty, !customTriggers.contains(where: { $0.caseInsensitiveCompare(trigger) == .orderedSame }) else { return }
        customTriggers.append(trigger)
        newTrigger = ""
    }

    // MARK: Loading and saving

    private func load() {
        guard !loaded else { return }
        loaded = true
        let profile = profiles.first
        name = profile?.name ?? ""
        photoData = profile?.photoData
        triggers = Set(profile?.knownTriggers ?? [])
        customTriggers = profile?.customTriggers ?? []
        let disliked = Set(profile?.dislikedPlaces ?? [])
        places = hotspots.filter { $0.fromSetup || disliked.contains($0.name) }
            .sorted { $0.name < $1.name }
            .map { DraftPlace(name: $0.name, location: $0.location, status: $0.status, existing: $0) }
    }

    private func loadPhoto(_ item: PhotosPickerItem?) {
        guard let item else { return }
        Task {
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data) else { return }
            photoData = image.smallJPEG(maxSide: 600)
        }
    }

    private func finish() {
        guard !trimmedName.isEmpty else { return }
        let profile = profiles.first ?? {
            let new = DogProfile(name: trimmedName, knownTriggers: [], dislikedPlaces: [])
            context.insert(new)
            return new
        }()
        profile.name = trimmedName
        profile.photoData = photoData
        profile.knownTriggers = Trigger.choices.filter(triggers.contains)
        profile.customTriggers = customTriggers
        profile.dislikedPlaces = places.map(\.name)

        // Places taken off the list: forget ones that only came from setup.
        for spot in removed where !places.contains(where: { $0.existing === spot }) {
            if spot.fromSetup && spot.reactionCount == 0 {
                context.delete(spot)
            } else {
                spot.fromSetup = false
            }
        }
        // Places on the list become hotspots right away.
        let saved = (try? context.fetch(FetchDescriptor<Hotspot>())) ?? []
        for place in places {
            if let spot = place.existing ?? HotspotRules.hotspot(at: place.location, in: saved) {
                if spot.status != place.status || place.existing == nil { spot.markedAt = .now }
                spot.status = place.status
                spot.name = place.name
                spot.fromSetup = true
            } else {
                context.insert(Hotspot(name: place.name, location: place.location, reactionCount: 0,
                                       status: place.status, markedAt: .now, fromSetup: true))
            }
        }
        try? context.save()
        onFinish()
    }
}

// MARK: - Header

struct SetupHeader: View {
    let eyebrow: String
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(eyebrow)
                .font(DWFont.eyebrow)
                .foregroundStyle(Color(hex: 0x1E6F65))
            Text(title)
                .font(DWFont.largeTitle)
                .foregroundStyle(Color.dwTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Text(subtitle)
                .font(DWFont.body)
                .foregroundStyle(Color.dwTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Trigger tile

private struct TriggerTile: View {
    let trigger: Trigger
    let isSelected: Bool
    let onTap: () -> Void

    private var icon: String {
        switch trigger {
        case .dog: return "dog.fill"
        case .bikeCar: return "bicycle"
        case .kid: return "figure.and.child.holdinghands"
        case .other, .notSet: return "ellipsis"
        }
    }

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    Image(systemName: icon)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(isSelected ? .white : Color.dwTeal)
                        .frame(width: 44, height: 44)
                        .background(isSelected ? Color.dwTeal : Color.dwTealLight, in: RoundedRectangle(cornerRadius: 12))
                    Spacer()
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 20))
                        .foregroundStyle(isSelected ? Color.dwTeal : Color.dwTextSecondary.opacity(0.4))
                }
                Text(trigger.rawValue)
                    .font(DWFont.headline)
                    .foregroundStyle(Color.dwTextPrimary)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(isSelected ? Color(hex: 0xE6F4F2) : Color.dwCard)
                    .shadow(color: .black.opacity(0.05), radius: 8, y: 2)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(isSelected ? Color.dwTeal : .clear, lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Step 3: places she dislikes

struct SetupPlacesStep: View {
    let dogName: String
    @Binding var places: [SetupView.DraftPlace]
    @Binding var removed: [Hotspot]

    @State private var query = ""
    @State private var results: [MKMapItem] = []
    @State private var searching = false
    @State private var noResults = false
    /// A place picked on the map or from search, waiting for "Add place".
    @State private var pending: SetupView.DraftPlace?
    @State private var position: MapCameraPosition = .region(MKCoordinateRegion(
        center: SampleData.home.coordinate.clCoordinate, latitudinalMeters: 1300, longitudinalMeters: 1300))
    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SetupHeader(eyebrow: "PLACES", title: "Where does \(dogName) struggle?",
                        subtitle: "Tap the map or search an address. These count as hotspots right away.")
            searchField
            if !results.isEmpty || noResults { resultsList }
            map
            if pending != nil { pendingCard }
            if !places.isEmpty { placesList }
        }
    }

    // MARK: Search

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Color.dwTextSecondary)
            TextField("Search an address or place", text: $query)
                .font(DWFont.body)
                .focused($searchFocused)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .onSubmit { Task { await search() } }
            if searching {
                ProgressView()
            } else if !query.isEmpty {
                Button {
                    query = ""
                    results = []
                    noResults = false
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Color.dwTextSecondary.opacity(0.6))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(Color.dwCard)
                .shadow(color: .black.opacity(0.05), radius: 8, y: 2)
        )
    }

    private var resultsList: some View {
        VStack(alignment: .leading, spacing: 0) {
            if noResults {
                Text("No matches near home. Try a street name, or tap the map.")
                    .font(DWFont.caption)
                    .foregroundStyle(Color.dwTextSecondary)
                    .padding(.vertical, 6)
            }
            ForEach(Array(results.enumerated()), id: \.offset) { index, item in
                Button {
                    pick(item)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "mappin.circle.fill")
                            .font(.system(size: 22))
                            .foregroundStyle(Color.dwTeal)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name ?? "Place")
                                .font(DWFont.body.weight(.semibold))
                                .foregroundStyle(Color.dwTextPrimary)
                                .lineLimit(1)
                            if let address = item.address?.shortAddress {
                                Text(address)
                                    .font(DWFont.caption)
                                    .foregroundStyle(Color.dwTextSecondary)
                                    .lineLimit(1)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if index < results.count - 1 { Divider() }
            }
        }
        .dwCard()
    }

    private func search() async {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        searching = true
        defer { searching = false }
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = text
        request.region = MKCoordinateRegion(center: SampleData.home.coordinate.clCoordinate,
                                            latitudinalMeters: 6000, longitudinalMeters: 6000)
        request.resultTypes = [.address, .pointOfInterest]
        let response = try? await MKLocalSearch(request: request).start()
        results = Array(response?.mapItems.prefix(5) ?? [])
        noResults = results.isEmpty
    }

    private func pick(_ item: MKMapItem) {
        let coordinate = item.location.coordinate
        select(Coordinate(latitude: coordinate.latitude, longitude: coordinate.longitude), name: item.name)
        results = []
        noResults = false
        query = ""
        searchFocused = false
    }

    // MARK: Map

    private var map: some View {
        MapReader { proxy in
            Map(position: $position) {
                Annotation("Home", coordinate: SampleData.home.coordinate.clCoordinate) {
                    Image(systemName: "house.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 26, height: 26)
                        .background(Color.dwTeal, in: Circle())
                        .overlay(Circle().stroke(.white, lineWidth: 2))
                }
                .annotationTitles(.hidden)

                ForEach(places) { place in
                    Annotation(place.name, coordinate: place.location.clCoordinate) {
                        ZStack {
                            Circle().fill(Color.dwOrange.opacity(0.25)).frame(width: 34, height: 34)
                            Circle().fill(Color.dwOrange).frame(width: 10, height: 10)
                        }
                    }
                    .annotationTitles(.hidden)
                }

                if let pending {
                    Marker(pending.name, systemImage: "mappin", coordinate: pending.location.clCoordinate)
                        .tint(Color.dwTeal)
                }
            }
            .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll, showsTraffic: false))
            .mapControls { }
            .onTapGesture { point in
                guard let coordinate = proxy.convert(point, from: .local) else { return }
                searchFocused = false
                select(Coordinate(latitude: coordinate.latitude, longitude: coordinate.longitude), name: nil)
            }
        }
        .frame(height: 260)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(alignment: .bottomLeading) {
            Label("Tap to drop a pin", systemImage: "hand.tap")
                .font(DWFont.caption.weight(.medium))
                .foregroundStyle(Color.dwTextPrimary)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(.white.opacity(0.9), in: Capsule())
                .padding(10)
                .allowsHitTesting(false)
        }
    }

    private func select(_ location: Coordinate, name: String?) {
        let nearby = SampleData.placeName(near: location)
        let label = name ?? (nearby == "On the walk" ? "Dropped pin" : nearby)
        pending = SetupView.DraftPlace(name: label, location: location, status: .temporarilyStressful)
        withAnimation(.easeInOut(duration: 0.4)) {
            position = .region(MKCoordinateRegion(center: location.clCoordinate,
                                                  latitudinalMeters: 900, longitudinalMeters: 900))
        }
    }

    // MARK: The place being added

    private var pendingCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("NEW PLACE")
                .font(DWFont.eyebrow)
                .foregroundStyle(Color(hex: 0x1E6F65))
            TextField("Name this place", text: Binding(get: { pending?.name ?? "" }, set: { pending?.name = $0 }))
                .font(DWFont.headline)
                .foregroundStyle(Color.dwTextPrimary)
            Text("How should routes treat it?")
                .font(DWFont.caption)
                .foregroundStyle(Color.dwTextSecondary)
            ForEach(HotspotStatus.allCases, id: \.self) { status in
                StatusOption(status: status, isSelected: pending?.status == status) {
                    pending?.status = status
                }
            }
            HStack(spacing: 10) {
                Button("Cancel") { pending = nil }
                    .font(DWFont.headline)
                    .foregroundStyle(Color.dwTextSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(Color(hex: 0xEFF1F4), in: Capsule())
                Button("Add place") {
                    if let pending { places.append(pending) }
                    pending = nil
                }
                .font(DWFont.headline)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(Color.dwTeal, in: Capsule())
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
        }
        .dwCard()
    }

    // MARK: Places added so far

    private var placesList: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("\(dogName)'s places (\(places.count))")
                .font(DWFont.headline)
                .foregroundStyle(Color.dwTextPrimary)
            VStack(spacing: 0) {
                ForEach($places) { $place in
                    HStack(spacing: 12) {
                        Circle().fill(Color.dwOrange).frame(width: 10, height: 10)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(place.name)
                                .font(DWFont.body.weight(.semibold))
                                .foregroundStyle(Color.dwTextPrimary)
                                .lineLimit(2)
                            // Tap to switch between the two.
                            Button {
                                place.status = place.status == .consistentlyDifficult ? .temporarilyStressful
                                                                                       : .consistentlyDifficult
                            } label: {
                                DWChip(text: place.status.rawValue,
                                       color: place.status == .consistentlyDifficult ? .dwReacted : .dwCloseCall)
                            }
                            .buttonStyle(.plain)
                            .accessibilityHint("Switches between temporarily stressful and consistently difficult")
                        }
                        Spacer(minLength: 8)
                        Button {
                            if let existing = place.existing { removed.append(existing) }
                            places.removeAll { $0.id == place.id }
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 15))
                                .foregroundStyle(Color.dwTextSecondary)
                                .frame(width: 36, height: 36)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Remove \(place.name)")
                    }
                    .padding(.vertical, 10)
                    if place.id != places.last?.id { Divider() }
                }
            }
            .dwCard()
        }
    }
}

/// One of the two choices for a place, styled like the Walk complete spot card.
private struct StatusOption: View {
    let status: HotspotStatus
    let isSelected: Bool
    let onTap: () -> Void

    private var detail: String {
        status == .consistentlyDifficult ? "Avoid this area on future walks" : "Avoid it for the next couple of weeks"
    }

    var body: some View {
        Button(action: onTap) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(status.rawValue)
                        .font(DWFont.body.weight(.semibold))
                        .foregroundStyle(Color.dwTextPrimary)
                    Text(detail)
                        .font(DWFont.caption)
                        .foregroundStyle(Color.dwTextSecondary)
                }
                Spacer(minLength: 8)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20))
                    .foregroundStyle(isSelected ? Color.dwTeal : Color.dwTextSecondary.opacity(0.4))
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 12).fill(isSelected ? Color.dwTealLight : Color(hex: 0xF7F8FA)))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(isSelected ? Color.dwTeal : Color.black.opacity(0.08), lineWidth: isSelected ? 1.5 : 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Helpers

/// Lays out chips left to right, wrapping onto new lines.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let widest: CGFloat = rows.map(\.width).max() ?? 0
        let rowHeights: CGFloat = rows.map(\.height).reduce(0, +)
        let gaps: CGFloat = spacing * CGFloat(max(0, rows.count - 1))
        return CGSize(width: proposal.width ?? widest, height: rowHeights + gaps)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> [(indices: [Int], width: CGFloat, height: CGFloat)] {
        var rows: [(indices: [Int], width: CGFloat, height: CGFloat)] = []
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            if let last = rows.last, last.width + spacing + size.width <= width {
                rows[rows.count - 1].indices.append(index)
                rows[rows.count - 1].width += spacing + size.width
                rows[rows.count - 1].height = max(last.height, size.height)
            } else {
                rows.append(([index], size.width, size.height))
            }
        }
        return rows
    }
}

extension UIImage {
    /// A JPEG no bigger than `maxSide` points on its longest side (keeps the saved profile small).
    func smallJPEG(maxSide: CGFloat) -> Data? {
        let scale = min(1, maxSide / max(size.width, size.height))
        let newSize = CGSize(width: size.width * scale, height: size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: newSize, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: newSize))
        }
        return resized.jpegData(compressionQuality: 0.8)
    }
}

#Preview {
    SetupView { }
        .modelContainer(SampleData.previewContainer)
}
