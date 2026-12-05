import SwiftUI
import MapKit
import SwiftData

@Observable @MainActor
final class StartingLocation: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var live = false
    var coordinate: Coordinate?
    var label = "Finding your location…"
    var blocked = false

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
    }

    func refresh(demo: Bool) {
        live = !demo
        blocked = false
        coordinate = nil
        label = demo ? "West Philadelphia" : "Finding your location…"
        if demo { coordinate = SampleData.home.coordinate }
        else { requestFix() }
    }

    private func requestFix() {
        guard live else { return }
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedAlways, .authorizedWhenInUse: manager.requestLocation()
        default:
            coordinate = nil
            blocked = true
            label = "Location access is off"
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in self.requestFix() }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let fix = locations.last(where: { $0.horizontalAccuracy >= 0 && abs($0.timestamp.timeIntervalSinceNow) < 60 }) else {
            Task { @MainActor in if self.live { self.label = "Location unavailable" } }
            return
        }
        Task { @MainActor in
            guard live else { return }
            let point = Coordinate(latitude: fix.coordinate.latitude, longitude: fix.coordinate.longitude)
            coordinate = point
            blocked = false
            label = "Current location"
            let places = try? await MKReverseGeocodingRequest(location: fix)?.mapItems
            if live, coordinate == point, let city = places?.first?.addressRepresentations?.cityName { label = city }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in if live && !blocked && coordinate == nil { label = "Location unavailable" } }
    }
}

struct WalkPlanner: View {
    @Environment(WalkController.self) private var controller
    @Environment(RouteSuggester.self) private var suggester
    @Query private var bookmarks: [SavedWalkRoute]
    @State private var saveFailed = false
    @Environment(\.modelContext) private var context
    @State private var manualSuggestions: RouteSuggester?
    @Environment(\.dismiss) private var dismiss
    let location: StartingLocation
    let hotspots: [Hotspot]
    var initialLoop: SampleData.RoutePlan? = nil
    @State private var manualStart: MKMapItem?
    private struct Stop: Identifiable { let id = UUID(); var item: MKMapItem }
    @State private var stops: [Stop] = []
    @State private var returnsToStart = false
    @State private var destinationStopID: UUID?
    @State private var destination: MKMapItem?
    @State private var loop: SampleData.RoutePlan?
    @State private var preview: SampleData.RoutePlan?
    @State private var message = ""
    @State private var search: SearchField?
    @State private var revision = 0
    @State private var retry = 0
    private enum SearchField: Hashable, Identifiable {
        case start, destination, addStop, editStop(UUID)
        var id: Self { self }
        var title: String {
            switch self {
            case .start: "Choose a starting point"
            case .destination: "Choose an endpoint"
            case .addStop, .editStop: "Choose a stop"
            }
        }
    }
    private var origin: Coordinate? { manualStart.map { Self.point($0) } ?? location.coordinate }
    private var nearby: RouteSuggester { manualStart == nil ? suggester : (manualSuggestions ?? suggester) }
    private static func point(_ item: MKMapItem) -> Coordinate {
        Coordinate(latitude: item.location.coordinate.latitude, longitude: item.location.coordinate.longitude)
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    placeRow("Start", manualStart?.name ?? (location.coordinate == nil ? location.label : "Current location"),
                             icon: "location.fill", field: .start)
                    if manualStart != nil { Button("Use current location") {
                            search = nil
                            manualStart = nil
                            invalidate()
                        } }
                    else if location.coordinate == nil {
                        if location.blocked { Link("Open Settings", destination: URL(string: UIApplication.openSettingsURLString)!) }
                        else { Button("Retry location") { location.refresh(demo: DemoWalker.isEnabled) } }
                        if let first = loop?.path.first {
                            Button("Use this loop’s starting point") {
                                let item = MKMapItem(location: first.clLocation, address: nil)
                                item.name = "Loop starting point"
                                search = nil
                                manualStart = item
                                preview = nil
                            }
                        }
                    }
                    ForEach(Array(stops.enumerated()), id: \.element.id) { index, stop in
                        Divider()
                        HStack {
                            placeRow("Stop \(index + 1)", stop.item.name ?? "Place", icon: "\(index + 1).circle", field: .editStop(stop.id))
                            Button {
                                if search == .editStop(stop.id) { search = nil }
                                stops.removeAll { $0.id == stop.id }
                                invalidate()
                            } label: {
                                Image(systemName: "minus.circle")
                            }.accessibilityLabel("Remove stop \(index + 1)")
                        }
                    }
                    if search == .addStop {
                        editor(.addStop)
                    } else {
                        Button { search = .addStop } label: { Label("Add a stop", systemImage: "plus.circle") }
                    }
                    Divider()
                    if returnsToStart {
                        Label("End at starting point", systemImage: "flag.fill")
                    } else {
                        placeRow("End", destination?.name ?? loop?.name ?? "Choose an endpoint", icon: "flag.fill", field: .destination)
                    }
                    Toggle("Make it a loop", isOn: Binding(get: { returnsToStart }, set: setRoundTrip))
                        .font(DWFont.headline)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.dwTeal)
                .dwCard()
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
            Section("Suggested loops nearby") {
                ForEach(origin == nil ? [] : nearby.suggestions) { suggestion in
                    Button {
                        search = nil
                        destination = nil
                        returnsToStart = false
                        destinationStopID = nil
                        loop = suggestion.plan
                        invalidate()
                    } label: { Label(suggestion.plan.name, systemImage: "arrow.trianglehead.2.clockwise.rotate.90") }
                }
                if origin == nil {
                    Text("Choose a start to see nearby loops.")
                } else if nearby.isFinding && nearby.suggestions.isEmpty {
                    ProgressView("Finding nearby loops…")
                } else if nearby.suggestions.isEmpty {
                    Text("No walking loops found near this start.")
                }
            }
            if let preview {
                Section("Route preview") {
                    RouteMap(route: preview.path, hotspots: hotspots, stops: stops.map { Self.point($0.item) }, showsEndpoint: true).id(PlanKey(origin: origin, revision: revision, retry: retry)).frame(height: 250)
                    Text("\(preview.miles, specifier: "%.1f") mi · about \(preview.minutes) min")
                    let saved = bookmarks.contains { $0.path == preview.path }
                        || SampleData.savedRoutes.contains { $0.path == preview.path }
                    Button {
                        let bookmark = SavedWalkRoute(plan: preview)
                        context.insert(bookmark)
                        do { try context.save() }
                        catch {
                            context.delete(bookmark)
                            saveFailed = true
                        }
                    } label: {
                        Label(saved ? "Route saved" : "Save route", systemImage: saved ? "bookmark.fill" : "bookmark")
                    }
                    .disabled(saved || search != nil)
                }
            } else if !message.isEmpty {
                Section { Text(message); if message.hasPrefix("Couldn't") { Button("Try again") { retry += 1 } } }
            }
        }
        .onAppear { if revision == 0, let initialLoop { loop = initialLoop; revision += 1 } }
        .scrollContentBackground(.hidden)
        .background(Color.dwOffWhite)
        .tint(Color.dwTeal)
        .alert("Couldn’t save this route", isPresented: $saveFailed) {
            Button("OK") {}
        } message: { Text("Try saving it again.") }
        .navigationTitle("Plan your walk")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            Button("Begin walk") {
                guard let preview else { return }
                dismiss()
                controller.start(route: preview)
            }.buttonStyle(.dwPrimary).disabled(preview == nil || search != nil).padding().background(.background)
        }
        .onChange(of: origin, initial: true) { _, point in
            guard manualStart != nil else { return }
            if manualSuggestions == nil { manualSuggestions = RouteSuggester(context: context) }
            manualSuggestions?.refresh(origin: point)
        }
        .task(id: PlanKey(origin: origin, revision: revision, retry: retry)) {
            preview = nil
            guard let origin else { message = "Choose a starting point or allow location access."; return }
            if returnsToStart && stops.isEmpty { message = "Add a stop to plan a loop."; return }
            guard returnsToStart || destination != nil || loop != nil else { message = ""; return }
            message = "Finding a walking route…"
            let target = returnsToStart ? origin : (destination.map { Self.point($0) } ?? loop?.path.first)
            guard let target else { return }
            var path: [Coordinate] = []
            var minutes = 0
            var previous = origin
            let points = stops.map { Self.point($0.item) } + [target]
            for (index, point) in points.enumerated() {
                let joinTolerance = index == points.count - 1 && loop != nil ? 25.0 : 1.0
                if Geo.meters(previous, point) > joinTolerance {
                    let route = await EscapePlanner.walkingRoute(from: previous, to: point)
                    guard !Task.isCancelled else { return }
                    guard let route else {
                        message = "Couldn't find a walking route to " + (index < stops.count ? "stop \(index + 1)." : "the endpoint.")
                        return
                    }
                    path += route.polyline.coordinates
                    minutes += max(1, Int((route.expectedTravelTime / 60).rounded()))
                }
                previous = point
            }
            if let loop { path += loop.path; minutes += loop.minutes }
            guard !Task.isCancelled else { return }
            guard path.count > 1 else { message = "Choose a different endpoint or add a stop."; return }
            preview = SampleData.RoutePlan(name: destination?.name ?? loop?.name ?? (returnsToStart ? "Loop via \(stops.last?.item.name ?? "stop")" : "Walk"), minutes: minutes, corners: [], streetPath: path)
            message = ""
        }
    }

    private func setRoundTrip(_ enabled: Bool) {
        returnsToStart = enabled
        search = nil
        if enabled {
            loop = nil
            if let destination {
                let stop = Stop(item: destination)
                stops.append(stop)
                destinationStopID = stop.id
                self.destination = nil
            }
        } else if let id = destinationStopID {
            if stops.last?.id == id { destination = stops.removeLast().item }
            destinationStopID = nil
        }
        invalidate()
    }

    private func invalidate() {
        preview = nil
        revision += 1
    }

    private func editor(_ field: SearchField) -> some View {
        PlaceSearch(title: field.title, origin: origin, cancel: { search = nil }) { place in
            switch field {
            case .start:
                manualStart = place
                if let first = loop?.path.first, Geo.meters(Self.point(place), first) > 800 { loop = nil }
            case .destination: destination = place; loop = nil
            case .addStop: stops.append(Stop(item: place))
            case .editStop(let id):
                if let index = stops.firstIndex(where: { $0.id == id }) { stops[index].item = place }
            }
            search = nil
            invalidate()
        }
        .id(field)
    }

    @ViewBuilder
    private func placeRow(_ label: String, _ name: String, icon: String, field: SearchField) -> some View {
        if search == field {
            editor(field)
        } else {
            Button { search = field } label: {
                HStack {
                    Image(systemName: icon).frame(width: 24)
                    VStack(alignment: .leading) {
                        Text(label).font(DWFont.caption).foregroundStyle(Color.dwTextSecondary)
                        Text(name).font(DWFont.headline).foregroundStyle(Color.dwTextPrimary)
                    }
                    Spacer()
                    Image(systemName: "magnifyingglass").font(.caption)
                }
                .contentShape(Rectangle())
            }
        }
    }

    private struct PlanKey: Hashable { let origin: Coordinate?; let revision: Int; let retry: Int }
}

private struct PlaceSearch: View {
    @FocusState private var focused: Bool
    let title: String
    let origin: Coordinate?
    let cancel: () -> Void
    let select: (MKMapItem) -> Void
    @State private var query = ""
    @State private var results: [MKMapItem] = []
    @State private var status = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                TextField(title, text: $query)
                    .focused($focused)
                    .foregroundStyle(Color.dwTextPrimary)
                    .autocorrectionDisabled()
                Button(action: cancel) { Image(systemName: "xmark.circle") }.accessibilityLabel("Cancel search")
            }
            VStack(alignment: .leading, spacing: 8) {
                if !status.isEmpty { Text(status).foregroundStyle(.secondary) }
                ForEach(Array(results.prefix(5)), id: \.self) { item in
                    Button {
                        select(item)
                    } label: {
                        VStack(alignment: .leading) {
                            Text(item.name ?? "Place")
                            Text(item.address?.fullAddress ?? "").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .onAppear { focused = true }
            .task(id: query) {
                results = []
                let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !term.isEmpty else { status = ""; return }
                status = "Searching…"
                do {
                    try await Task.sleep(for: .milliseconds(300))
                    let request = MKLocalSearch.Request()
                    request.naturalLanguageQuery = term
                    if let origin { request.region = MKCoordinateRegion(center: origin.clCoordinate, latitudinalMeters: 8000, longitudinalMeters: 8000) }
                    let matches = try await MKLocalSearch(request: request).start().mapItems
                    try Task.checkCancellation()
                    results = matches
                    status = matches.isEmpty ? "No places found." : ""
                } catch { if !Task.isCancelled { status = "Search unavailable. Try another place or address." } }
            }
        }
    }
}
