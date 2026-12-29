import SwiftUI
import MapKit

// MARK: - Pin styling

/// How one pin is drawn. Trip items colour by status; Around Town rides on this
/// same map and colours by how much Elisa liked the place, so the rule is a
/// closure the caller supplies rather than a branch inside the map.
struct MapPinStyle {
    let color: Color
    let glyph: String
    /// Been-there places read as done without going invisible.
    var alpha: CGFloat = 1.0
    /// Drawn over the pins that are not raised, where they overlap.
    var raised = false
    /// Set for a pin that stands for nothing saved: a bordered disc above every
    /// other pin, never in a bubble, with no callout buttons.
    var outline: Color?

    var zPriority: MKAnnotationViewZPriority {
        raised ? MKAnnotationViewZPriority(rawValue: 600) : .defaultUnselected
    }
}

// MARK: - Bridge (SwiftUI -> UIKit imperative calls)

final class TripMapBridge {
    weak var mapView: MKMapView?
    /// The map's `topCover`, kept here so `focus` knows what is hidden.
    var topCover: CGFloat = 0
    var bottomCover: CGFloat = 110

    /// Default: fit only item annotations, ignoring the user-location dot.
    /// Pass includeUser=true (Near Me active) to keep the user dot in frame.
    func fitAll(animated: Bool = true, includeUser: Bool = false) {
        guard let mv = mapView else { return }
        let anns: [MKAnnotation] = includeUser
            ? mv.annotations
            : mv.annotations.filter { !($0 is MKUserLocation) }
        let withoutUser = anns.filter { !($0 is MKUserLocation) }
        guard !withoutUser.isEmpty else { return }
        mv.showAnnotations(anns, animated: animated)
    }

    func panTo(_ coord: CLLocationCoordinate2D, zoom: CLLocationDistance = 2000) {
        guard let mv = mapView else { return }
        mv.setRegion(
            MKCoordinateRegion(center: coord, latitudinalMeters: zoom, longitudinalMeters: zoom),
            animated: true
        )
    }

    /// Points the map at one place someone tapped in a list, keeping her zoom.
    /// It went to street level on every tap and she had to zoom back out to see
    /// the rest. Elisa, 2026-10-21: "when i click on an entry it zooms very
    /// close and i dont always want that". Same rule as the website's map: pan
    /// only if the place is off screen; zoom in only from far out, and only to
    /// city level. Zoom levels are the website's (Google) numbers.
    ///
    /// "On screen" is the part of the map she can see: below whatever the caller
    /// lays over its top (`topCover`) and above the tab bar. A pin under Around
    /// Town's results list is not on screen, and a moved map puts the pin in the
    /// middle of the open part, not behind the list.
    func focus(on coord: CLLocationCoordinate2D) {
        guard let mv = mapView, mv.bounds.width > 0, mv.bounds.height > 0 else { return }
        let b = mv.bounds
        let open = openArea(of: mv)
        let farOut = Self.googleZoom(of: mv) < 11
        guard farOut || !open.contains(mv.convert(coord, toPointTo: mv)) else { return }
        show(coord, width: farOut
            ? MKMapSize.world.width / pow(2, 12) * Double(b.width) / 256
            : mv.visibleMapRect.width)
    }

    /// The part of the map not under the caller's controls or the tab bar.
    private func openArea(of mv: MKMapView) -> CGRect {
        let b = mv.bounds
        return CGRect(
            x: b.minX + 20,
            y: b.minY + topCover + 20,
            width: b.width - 40,
            height: max(b.height - topCover - 20 - bottomCover, 1)
        )
    }

    /// Moves the map to `width` map points across with `coord` in the middle
    /// of the open area.
    private func show(_ coord: CLLocationCoordinate2D, width: Double) {
        guard let mv = mapView, mv.bounds.width > 0 else { return }
        let b = mv.bounds
        let open = openArea(of: mv)
        let height = width * Double(b.height / b.width)
        let perPoint = width / Double(b.width)
        let point = MKMapPoint(coord)
        // Shift the whole view so the pin lands in the middle of the open part.
        let centerY = point.y + Double(b.midY - open.midY) * perPoint
        // A place already in view glides there; a far one jumps, as the
        // website's map does. A long glide (LA to SF) was still flying when the
        // pin was selected, and selecting it stopped the map halfway out.
        mv.setVisibleMapRect(
            MKMapRect(x: point.x - width / 2, y: centerY - height / 2, width: width, height: height),
            animated: mv.visibleMapRect.contains(point)
        )
    }

    /// The website's zoom number for what this map shows: 256 points span the
    /// whole world at zoom 0, and each level doubles that.
    private static func googleZoom(of mv: MKMapView) -> Double {
        let lonDelta = max(mv.region.span.longitudeDelta, 1e-9)
        return log2(360 * Double(mv.bounds.width) / (256 * lonDelta))
    }

    func centerOnUser() {
        guard let mv = mapView, let loc = mv.userLocation.location else { return }
        panTo(loc.coordinate, zoom: 4000)
    }

    /// Fits the map to the annotations whose item IDs are in `ids`.
    /// Falls back to fitAll if no matching annotations are found.
    func fitToIDs(_ ids: Set<String>, in items: [TripItem]) {
        guard let mv = mapView else { return }
        let coords = items
            .filter { ids.contains($0.id) }
            .compactMap { item -> CLLocationCoordinate2D? in
                guard let lat = item.latitude, let lon = item.longitude else { return nil }
                return CLLocationCoordinate2D(latitude: lat, longitude: lon)
            }
        guard !coords.isEmpty else {
            fitAll()
            return
        }
        if coords.count == 1 {
            panTo(coords[0], zoom: 2000)
            return
        }
        var rect = MKMapRect.null
        for c in coords {
            let p = MKMapPoint(c)
            rect = rect.union(MKMapRect(x: p.x, y: p.y, width: 0, height: 0))
        }
        let dx = max(rect.size.width * 0.4, 500)
        let dy = max(rect.size.height * 0.4, 500)
        mv.setVisibleMapRect(rect.insetBy(dx: -dx, dy: -dy), animated: true)
    }

    /// Selects the pin with the given item ID once the pan from `focus` has
    /// finished. Call after panTo / focus. A pin inside a bubble is lifted out
    /// of it where it stands, at her zoom, so its callout can open.
    func selectPin(id: String) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self] in
            guard let mv = self?.mapView,
                  let ann = mv.annotations.first(where: { ($0 as? TripItemAnnotation)?.item.id == id })
            else { return }
            let bubbled = mv.annotations.contains { a in
                (a as? MKClusterAnnotation)?.memberAnnotations.contains { $0 === ann } ?? false
            }
            guard bubbled, let coordinator = mv.delegate as? TripMKMap.Coordinator else {
                mv.selectAnnotation(ann, animated: true)
                return
            }
            coordinator.burst(id: id, in: mv)
            // MapKit regroups on its next pass; select once the lone pin is drawn.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak mv] in
                guard let mv, let ann = mv.annotations.first(where: { ($0 as? TripItemAnnotation)?.item.id == id })
                else { return }
                mv.selectAnnotation(ann, animated: true)
            }
        }
    }
}

// MARK: - UIViewRepresentable

struct TripMKMap: UIViewRepresentable {
    let annotations: [TripItemAnnotation]
    let filterKey: String
    @Binding var selectedID: String?
    let bridge: TripMapBridge

    var interactive: Bool = true

    // When true, auto-fits include the user-location annotation so the user
    // dot stays in frame. Used when Near Me is active on the parent view.
    var fitIncludesUser: Bool = false

    // Fired when the callout's (i) info accessory is tapped. Parent uses this
    // to open ItemDetailSheet, mirroring the second-tap behavior on rows.
    var onOpenDetail: ((TripItem) -> Void)?

    // Fired when a tapped cluster CANNOT be split by zooming, because its
    // members sit on the same coordinate. Parent shows a picker instead.
    var onOpenCluster: (([TripItem]) -> Void)?

    // Item IDs returned by the AI assistant — rendered in a distinct blue tint.
    var highlightedItemIds: Set<String> = []

    // Overrides pin colour and glyph. Nil keeps the trip rule: colour by status,
    // glyph by type. Around Town passes its preference tiers through here.
    var styleFor: ((TripItem) -> MapPinStyle)?

    // Where the map sits before any pin has loaded. A trip can be anywhere, so
    // it starts on the world and fits as pins arrive; Around Town is always LA
    // or the Bay and should not flash Europe on the way there.
    var initialRegion: MKCoordinateRegion?

    // Limits every AUTO-fit to these annotation ids. Nil fits everything, which
    // is right for a trip: its items are all in one place by definition.
    //
    // Around Town is not one place. Elisa, 2026-09-14: "id never want to fit all
    // between sf and la. id fit all within one area but not all areas." Fitting
    // both metros frames 400 miles of California and every pin is a speck, so
    // Around Town passes the ids of one region.
    var fitScopeIDs: Set<String>?

    // How much of the top of the map the caller has covered with its own
    // controls. A fit keeps the pins below it. Zero for a trip, whose map has
    // nothing on top; Around Town's search bar and results list sit over the
    // map and grow, so it passes their height.
    var topCover: CGFloat = 0

    // How much of the bottom of the map is hidden. The default is the tab bar
    // over a full-screen map; a map that ends above the tab bar passes less.
    var bottomCover: CGFloat = 110

    // How far the map sits in from the screen's sides. MapKit keeps a callout
    // inside the screen, not inside the map, so an inset map says how much.
    var sideInset: CGFloat = 0

    // A bubble takes the colour most of its pins have, instead of amber. Around
    // Town asks for it so its colour legend means something on a bubble too;
    // a trip keeps amber.
    var bubblesTakePinColor = false

    // Where the map came to rest after she panned or zoomed. Elisa's Map uses
    // it for "Show places here"; a trip passes nothing.
    var onRegionSettled: ((CLLocationCoordinate2D) -> Void)?

    func makeCoordinator() -> Coordinator {
        Coordinator(selectedID: $selectedID, onOpenDetail: onOpenDetail, onOpenCluster: onOpenCluster)
    }

    static func dismantleUIView(_ uiView: MKMapView, coordinator: Coordinator) {
        coordinator.stopHeading()
    }

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.delegate = context.coordinator
        map.showsUserLocation = interactive
        map.mapType = .standard
        map.overrideUserInterfaceStyle = .dark
        map.isZoomEnabled = interactive
        map.isScrollEnabled = interactive
        map.isPitchEnabled = interactive
        map.isRotateEnabled = interactive
        map.isUserInteractionEnabled = interactive
        // Default to world view, will fit to pins when they load
        map.setRegion(
            initialRegion ?? MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: 40, longitude: 10),
                latitudinalMeters: 5_000_000, longitudinalMeters: 5_000_000
            ),
            animated: false
        )
        if sideInset > 0 {
            map.insetsLayoutMarginsFromSafeArea = false
            map.layoutMargins = UIEdgeInsets(top: 8, left: 8 + sideInset, bottom: 8, right: 8 + sideInset)
        }
        map.register(MKMarkerAnnotationView.self, forAnnotationViewWithReuseIdentifier: "tripItem")
        map.register(
            MKMarkerAnnotationView.self,
            forAnnotationViewWithReuseIdentifier: MKMapViewDefaultClusterAnnotationViewReuseIdentifier
        )
        bridge.mapView = map
        context.coordinator.mapView = map
        if interactive { context.coordinator.startHeading() }
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        let coordinator = context.coordinator
        coordinator.isUpdating = true
        defer { coordinator.isUpdating = false }
        coordinator.onRegionSettled = onRegionSettled

        // Refresh callout-accessory callback so it always points to the
        // latest closure captured by the SwiftUI body.
        coordinator.onOpenDetail = onOpenDetail
        coordinator.styleFor = styleFor
        coordinator.bubblesTakePinColor = bubblesTakePinColor
        bridge.topCover = topCover
        bridge.bottomCover = bottomCover

        // Sync annotations
        let existing = Set(map.annotations.compactMap { ($0 as? TripItemAnnotation)?.item.id })
        let desired = Set(annotations.map(\.item.id))

        let toRemove = map.annotations.filter {
            guard let ta = $0 as? TripItemAnnotation else { return false }
            return !desired.contains(ta.item.id)
        }
        if !toRemove.isEmpty { map.removeAnnotations(toRemove) }

        // Before any pin is added: a new pin's view asks which spot it shares.
        coordinator.noteSharedSpots(annotations)

        let toAdd = annotations.filter { !existing.contains($0.item.id) }
        if !toAdd.isEmpty {
            map.addAnnotations(toAdd)
        }
        // A filter can thin the pins out without moving the map, so the map
        // moving is not the only moment to ask whether bubbles are still needed.
        if !toAdd.isEmpty || !toRemove.isEmpty {
            DispatchQueue.main.async { coordinator.refreshBubbling(map) }
        }

        // Re-fit when filter changes, on first load, OR when annotations grow
        // AND the user hasn't manually panned/zoomed yet. The user-interaction
        // flag is set in regionWillChangeAnimated when animated=false (gesture-
        // driven). Programmatic showAnnotations(animated: true) doesn't trip it.
        // This handles the cached-hotel-only -> background-geocoded-rest case
        // for ANY initial cached count, without yanking the user's manual zoom.
        let filterChanged = filterKey != coordinator.lastFilterKey
        let firstLoad = !coordinator.hasFittedInitially && !annotations.isEmpty
        let annotationsGrew = annotations.count > coordinator.lastAnnotationCount

        // Pins fitted under the caller's controls are pins she cannot see, so
        // a cover that has grown or shrunk by a real amount (a results list
        // opening, not a one-line note) fits again.
        let coverChanged = abs(coordinator.lastTopCover - topCover) > 40
        if coverChanged { coordinator.lastTopCover = topCover }
        let cover = topCover
        if firstLoad || filterChanged || coverChanged || (annotationsGrew && !coordinator.userHasInteracted) {
            coordinator.lastFilterKey = filterKey
            let includeUser = fitIncludesUser

            // The fit has to wait for the map to have a size. showAnnotations on
            // a zero-bounds view computes nothing usable, and the map is then
            // stuck on the world region seeded in makeUIView with no second
            // chance: `hasFittedInitially` would already be true and, when every
            // pin came from the geocode cache, no later growth ever triggers a
            // refit. Vienna 2026 opened that way - 99 Austrian pins, one cluster,
            // zoomed to all of Europe. So the flag is only set once a fit has
            // actually run, and until then we retry.
            let scope = fitScopeIDs
            func fit(_ attempt: Int) {
                var itemAnns = map.annotations.filter { !($0 is MKUserLocation) }
                // Scope the fit, but never to nothing: if the scope matches no
                // pin yet (geocoding still running) fall back to all of them
                // rather than leaving the map parked on its seed region.
                if let scope {
                    let scoped = itemAnns.filter { ann in
                        guard let ta = ann as? TripItemAnnotation else { return false }
                        return scope.contains(ta.item.id)
                    }
                    if !scoped.isEmpty { itemAnns = scoped }
                }
                guard !itemAnns.isEmpty else { return }
                guard map.bounds.width > 1, map.bounds.height > 1 else {
                    guard attempt < 20 else { return }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { fit(attempt + 1) }
                    return
                }
                coordinator.hasFittedInitially = true
                let anns: [MKAnnotation] = includeUser ? map.annotations : itemAnns
                guard cover > 0 else {
                    map.showAnnotations(anns, animated: true)
                    return
                }
                // The caller covers the top of the map: frame the pins in what
                // is left. A lone pin gets about a mile around it, not the
                // closest zoom the map has.
                var rect = anns.reduce(MKMapRect.null) {
                    $0.union(MKMapRect(origin: MKMapPoint($1.coordinate), size: MKMapSize(width: 0, height: 0)))
                }
                let mile = 1_600 * MKMapPointsPerMeterAtLatitude(rect.origin.coordinate.latitude)
                rect = rect.insetBy(
                    dx: -max(0, mile - rect.size.width) / 2,
                    dy: -max(0, mile - rect.size.height) / 2
                )
                map.setVisibleMapRect(
                    rect,
                    // On top of the safe area, which MapKit already keeps clear.
                    edgePadding: UIEdgeInsets(top: cover + 64, left: 36, bottom: 90, right: 36),
                    animated: true
                )
            }
            DispatchQueue.main.async { fit(0) }
        }
        coordinator.lastAnnotationCount = annotations.count

        // Sync highlight and selection state on visible annotation views.
        coordinator.highlightedItemIds = highlightedItemIds
        for ann in map.annotations {
            guard let ta = ann as? TripItemAnnotation,
                  let view = map.view(for: ann) as? MKMarkerAnnotationView else {
                continue
            }
            let isSelected = ta.item.id == selectedID
            view.displayPriority = isSelected || !coordinator.bubbling ? .required : .defaultHigh
            if highlightedItemIds.contains(ta.item.id) {
                view.markerTintColor = UIColor(red: 0.231, green: 0.510, blue: 0.965, alpha: 1)
                view.alpha = 1
            } else if let style = styleFor?(ta.item) {
                view.markerTintColor = UIColor(style.color)
                // The callout is drawn inside the pin and would fade with it.
                view.alpha = isSelected ? 1 : style.alpha
                view.glyphImage = UIImage(systemName: style.glyph)
                view.zPriority = style.zPriority
            } else {
                view.markerTintColor = UIColor(ta.item.status == nil ? Color(hex: TripItem.ItemStatus.researching.colorHex) : ta.item.listColor)
            }
        }

        if let id = selectedID {
            let alreadySelected = map.selectedAnnotations.contains {
                ($0 as? TripItemAnnotation)?.item.id == id
            }
            if !alreadySelected,
               let ann = map.annotations.first(where: { ($0 as? TripItemAnnotation)?.item.id == id }) {
                map.selectAnnotation(ann, animated: true)
            }
        } else {
            map.selectedAnnotations.forEach { map.deselectAnnotation($0, animated: false) }
        }
        // Only the selected pin stands outside its bubble.
        if let burst = coordinator.burstID, burst != selectedID {
            coordinator.burst(id: nil, in: map)
        }
    }

    // MARK: - Coordinator

    final class Coordinator: NSObject, MKMapViewDelegate, CLLocationManagerDelegate {
        @Binding var selectedID: String?
        var onOpenDetail: ((TripItem) -> Void)?
        var onRegionSettled: ((CLLocationCoordinate2D) -> Void)?
        var onOpenCluster: (([TripItem]) -> Void)?
        var styleFor: ((TripItem) -> MapPinStyle)?
        var isUpdating = false
        var hasFittedInitially = false
        var lastFilterKey: String = ""
        var lastAnnotationCount = 0
        var lastTopCover: CGFloat = 0
        var userHasInteracted = false
        var highlightedItemIds: Set<String> = []
        var bubblesTakePinColor = false

        /// The colour most of a bubble's pins have. Nil when the caller did not
        /// ask for it, or has no colour rule.
        private func commonColor(of cluster: MKClusterAnnotation) -> UIColor? {
            guard bubblesTakePinColor, let styleFor else { return nil }
            var tally: [UIColor: Int] = [:]
            for case let member as TripItemAnnotation in cluster.memberAnnotations {
                tally[UIColor(styleFor(member.item).color), default: 0] += 1
            }
            return tally.max { $0.value < $1.value }?.key
        }

        // MARK: Bubbles only when crowded
        //
        // Elisa, 2026-10-05: "the bubbles are over-clustering. i want to see
        // individual entries where I can, but now I just see bubbles. Bubble
        // should only be used in the case where there are too many bubbles to
        // display."
        //
        // MapKit merges two pins the moment they touch, which on a phone is
        // almost always. So bubbling is off unless the map is crowded: with this
        // many pins or fewer in view, each one is drawn on its own, even if two
        // overlap. This is the app's one map, so trips and Around Town both get it.
        static let maxSinglePins = 40
        /// Bubbles come back a little above the limit, so a pan that hovers
        /// around it does not flip the whole map back and forth.
        static let bubblesReturnAbove = 48
        private(set) var bubbling = true
        /// Pins that share a spot, by item id. They can never be told apart at
        /// any zoom, so they stay one bubble (a tap lists them) even when
        /// bubbling is off.
        private var sharedSpot: [String: String] = [:]

        func noteSharedSpots(_ annotations: [TripItemAnnotation]) {
            var bySpot: [String: [String]] = [:]
            for ann in annotations {
                // Four decimals is about 11 metres.
                let key = String(format: "spot:%.4f,%.4f", ann.coordinate.latitude, ann.coordinate.longitude)
                bySpot[key, default: []].append(ann.item.id)
            }
            var shared: [String: String] = [:]
            for (key, ids) in bySpot where ids.count > 1 {
                for id in ids { shared[id] = key }
            }
            sharedSpot = shared
        }

        /// Which bubble group a pin may join: every pin's when the map is
        /// crowded, otherwise only the pins at its own spot, if any. The burst
        /// pin joins none.
        func clusteringIdentifier(for item: TripItem) -> String? {
            if item.id == burstID { return nil }
            return bubbling ? "tripItem" : sharedSpot[item.id]
        }

        private(set) var burstID: String?

        /// Lifts one pin out of its bubble and returns the previous one to its
        /// own. MapKit only regroups a pin when it is added, so each is taken
        /// off and put back.
        func burst(id: String?, in mapView: MKMapView) {
            guard id != burstID else { return }
            let affected = Set([burstID, id].compactMap { $0 })
            burstID = id
            let pins = mapView.annotations.compactMap { $0 as? TripItemAnnotation }
                .filter { affected.contains($0.item.id) }
            guard !pins.isEmpty else { return }
            // Taking a selected pin off deselects it; that is not her letting go of it.
            let wasUpdating = isUpdating
            isUpdating = true
            mapView.removeAnnotations(pins)
            mapView.addAnnotations(pins)
            isUpdating = wasUpdating
        }

        /// Counts the pins in view and switches bubbling on or off to match.
        func refreshBubbling(_ mapView: MKMapView) {
            let pins = mapView.annotations.compactMap { $0 as? TripItemAnnotation }
            let visible = mapView.visibleMapRect
            let inView = pins.reduce(0) { $0 + (visible.contains(MKMapPoint($1.coordinate)) ? 1 : 0) }
            let crowded = bubbling ? inView > Self.maxSinglePins : inView > Self.bubblesReturnAbove
            guard crowded != bubbling else { return }
            bubbling = crowded

            // MapKit only regroups pins when they are added, so changing the
            // setting on the views already drawn does nothing. Take them off
            // and put them back; `viewFor` gives each its new group.
            let wasUpdating = isUpdating
            isUpdating = true
            let selected = selectedID
            mapView.removeAnnotations(pins)
            mapView.addAnnotations(pins)
            if let selected, let ann = pins.first(where: { $0.item.id == selected }) {
                mapView.selectAnnotation(ann, animated: false)
            }
            isUpdating = wasUpdating
        }

        private var headingManager: CLLocationManager?
        weak var userLocView: UserLocationAnnotationView?
        weak var mapView: MKMapView?
        private var lastDeviceHeading: CLLocationDirection = 0
        private var lastHeadingAccuracy: CLLocationDirection = 27.5

        init(
            selectedID: Binding<String?>,
            onOpenDetail: ((TripItem) -> Void)? = nil,
            onOpenCluster: (([TripItem]) -> Void)? = nil
        ) {
            _selectedID = selectedID
            self.onOpenDetail = onOpenDetail
            self.onOpenCluster = onOpenCluster
        }

        /// Members closer together than this can never be visually separated,
        /// so MapKit re-clusters them at every zoom level.
        private static let coincidentThresholdMeters: CLLocationDistance = 30

        func startHeading() {
            guard CLLocationManager.headingAvailable() else { return }
            let mgr = CLLocationManager()
            mgr.delegate = self
            mgr.headingFilter = 3
            mgr.startUpdatingHeading()
            headingManager = mgr
        }

        func stopHeading() {
            headingManager?.stopUpdatingHeading()
            headingManager = nil
        }

        // Cone angle = device heading corrected for map rotation.
        // Without this, manually rotating the map makes the cone point
        // in the wrong screen direction relative to map features.
        private func updateCone() {
            let mapRotation = mapView?.camera.heading ?? 0
            userLocView?.setHeading(lastDeviceHeading - mapRotation, accuracy: lastHeadingAccuracy)
        }

        func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
            guard newHeading.headingAccuracy >= 0 else { return }
            lastDeviceHeading = newHeading.trueHeading >= 0 ? newHeading.trueHeading : newHeading.magneticHeading
            lastHeadingAccuracy = newHeading.headingAccuracy
            updateCone()
        }

        func locationManagerShouldDisplayHeadingCalibration(_ manager: CLLocationManager) -> Bool {
            return true
        }

        func mapView(_ mapView: MKMapView,
                     annotationView view: MKAnnotationView,
                     calloutAccessoryControlTapped control: UIControl) {
            guard let ta = view.annotation as? TripItemAnnotation else { return }
            if control === view.leftCalloutAccessoryView {
                let place = MKMapItem(placemark: MKPlacemark(coordinate: ta.coordinate))
                place.name = ta.item.name
                place.openInMaps()
            } else {
                onOpenDetail?(ta.item)
            }
        }

        // animated=false typically means a user gesture; programmatic
        // setRegion / showAnnotations call with animated=true. The initial
        // setRegion(animated: false) in makeUIView also fires this delegate
        // before any user input, so we gate on hasFittedInitially: we only
        // treat a region change as user interaction AFTER we've completed at
        // least one programmatic auto-fit. Otherwise the first setRegion
        // would lock out subsequent fits as background-geocoded pins arrive.
        func mapView(_ mapView: MKMapView, regionWillChangeAnimated animated: Bool) {
            if !animated && hasFittedInitially { userHasInteracted = true }
        }

        func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {
            updateCone()
            refreshBubbling(mapView)
            onRegionSettled?(mapView.region.center)
        }

        func mapViewDidChangeVisibleRegion(_ mapView: MKMapView) {
            updateCone()
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            if annotation is MKUserLocation {
                let v = UserLocationAnnotationView(
                    annotation: annotation,
                    reuseIdentifier: UserLocationAnnotationView.reuseID
                )
                userLocView = v
                return v
            }

            if let cluster = annotation as? MKClusterAnnotation {
                let v = mapView.dequeueReusableAnnotationView(
                    withIdentifier: MKMapViewDefaultClusterAnnotationViewReuseIdentifier,
                    for: cluster
                ) as? MKMarkerAnnotationView ?? MKMarkerAnnotationView(annotation: annotation, reuseIdentifier: MKMapViewDefaultClusterAnnotationViewReuseIdentifier)
                let common = commonColor(of: cluster)
                v.markerTintColor = common ?? UIColor(red: 0.984, green: 0.749, blue: 0.141, alpha: 1) // sunAccent
                // The count has to read on a pale bubble as well as a dark one.
                var white: CGFloat = 0
                common?.getWhite(&white, alpha: nil)
                v.glyphTintColor = white > 0.7 ? .darkGray : .white
                v.glyphText = "\(cluster.memberAnnotations.count)"
                // A bubble stands for many places, so it is never the one
                // dropped when two markers touch.
                v.displayPriority = .required
                v.titleVisibility = .hidden
                v.subtitleVisibility = .hidden
                return v
            }

            guard let ta = annotation as? TripItemAnnotation else { return nil }
            let style = self.styleFor?(ta.item)
            if let style, let outline = style.outline { return outlinedView(for: ta, style: style, outline: outline) }
            let v = mapView.dequeueReusableAnnotationView(
                withIdentifier: "tripItem",
                for: annotation
            ) as? MKMarkerAnnotationView ?? MKMarkerAnnotationView(annotation: annotation, reuseIdentifier: "tripItem")
            v.clusteringIdentifier = clusteringIdentifier(for: ta.item)
            // Show MapKit's built-in callout bubble on tap, mirroring the web
            // app's InfoWindow. Title comes from annotation.title (item name);
            // subtitle is type + legCity + status. The right accessory is an
            // info button that the parent treats as a "open detail" intent.
            v.canShowCallout = true
            v.titleVisibility = .adaptive
            v.subtitleVisibility = .adaptive
            let info = UIButton(type: .detailDisclosure)
            info.tintColor = UIColor(Color.sunAccent)
            v.rightCalloutAccessoryView = info
            let maps = UIButton(type: .system)
            maps.setImage(UIImage(systemName: "map.fill"), for: .normal)
            maps.tintColor = UIColor(Color.sunAccent)
            maps.frame = CGRect(x: 0, y: 0, width: 36, height: 36)
            maps.accessibilityLabel = "Open in Maps"
            v.leftCalloutAccessoryView = maps
            // The second line as a width-capped label: MapKit sizes a callout to
            // its text, and a long note made it wider than an inset map.
            if let line = ta.subtitle {
                let detail = UILabel()
                detail.text = line
                detail.numberOfLines = 2
                detail.font = .preferredFont(forTextStyle: .footnote)
                detail.textColor = .secondaryLabel
                detail.widthAnchor.constraint(lessThanOrEqualToConstant: 210).isActive = true
                v.detailCalloutAccessoryView = detail
            } else {
                v.detailCalloutAccessoryView = nil
            }

            // Color = AI-highlighted (blue) > caller's style > STATUS color.
            // Glyph = caller's style, else TYPE.
            if self.highlightedItemIds.contains(ta.item.id) {
                v.markerTintColor = UIColor(red: 0.231, green: 0.510, blue: 0.965, alpha: 1)
                v.alpha = 1
            } else if let style {
                v.markerTintColor = UIColor(style.color)
                v.alpha = ta.item.id == selectedID ? 1 : style.alpha
                v.zPriority = style.zPriority
            } else {
                v.markerTintColor = UIColor(ta.item.status == nil ? Color(hex: TripItem.ItemStatus.researching.colorHex) : ta.item.listColor)
                v.alpha = 1
            }

            let type = ta.item.type ?? .other
            v.glyphImage = UIImage(systemName: style?.glyph ?? type.sfSymbol)

            // Selected state: larger display priority
            // With bubbling off nothing may be dropped for overlapping: MapKit
            // hides the lower of two touching pins unless both are required.
            let isSelected = ta.item.id == selectedID
            v.displayPriority = isSelected || !bubbling ? .required : .defaultHigh

            return v
        }

        /// Not a marker: MapKit's marker has no border to colour.
        private func outlinedView(for annotation: TripItemAnnotation, style: MapPinStyle, outline: Color) -> MKAnnotationView {
            let v = MKAnnotationView(annotation: annotation, reuseIdentifier: nil)
            let size = CGSize(width: 34, height: 34)
            v.image = UIGraphicsImageRenderer(size: size).image { _ in
                let disc = UIBezierPath(ovalIn: CGRect(origin: .zero, size: size).insetBy(dx: 2, dy: 2))
                UIColor(style.color).setFill()
                disc.fill()
                UIColor(outline).setStroke()
                disc.lineWidth = 3
                disc.stroke()
                let glyph = UIImage(systemName: style.glyph, withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .bold))?
                    .withTintColor(UIColor(outline), renderingMode: .alwaysOriginal)
                if let glyph {
                    glyph.draw(at: CGPoint(x: (size.width - glyph.size.width) / 2, y: (size.height - glyph.size.height) / 2))
                }
            }
            v.canShowCallout = true
            v.collisionMode = .circle
            v.displayPriority = .required
            v.zPriority = .max
            return v
        }

        /// Greatest distance between any two members, in meters.
        private func spreadMeters(_ coords: [CLLocationCoordinate2D]) -> CLLocationDistance {
            guard coords.count > 1 else { return 0 }
            var maxDistance: CLLocationDistance = 0
            for i in 0..<coords.count {
                for j in (i + 1)..<coords.count {
                    let a = CLLocation(latitude: coords[i].latitude, longitude: coords[i].longitude)
                    let b = CLLocation(latitude: coords[j].latitude, longitude: coords[j].longitude)
                    maxDistance = max(maxDistance, a.distance(from: b))
                }
            }
            return maxDistance
        }

        func mapView(_ mapView: MKMapView, didSelect view: MKAnnotationView) {
            // Cluster tap → zoom into the cluster's member bounds. MapKit's
            // default behavior on a cluster annotation tap is to do nothing,
            // which leaves the user stuck. Match elisa-travel-map's Google
            // MarkerClusterer behavior: tap = zoom in until cluster splits.
            if let cluster = view.annotation as? MKClusterAnnotation {
                let coords = cluster.memberAnnotations.map(\.coordinate)
                guard !coords.isEmpty else { return }

                // Coincident members can NEVER be split by zooming - MapKit
                // re-clusters them at every level, so the old zoom was a dead
                // end you could not escape. This is the common case, not an
                // edge case: six Park City items share the "Montage Deer
                // Valley" geocode and three share "Main Street". Hand them to
                // the parent as a list instead.
                if let onOpenCluster, spreadMeters(coords) < Self.coincidentThresholdMeters {
                    let items = cluster.memberAnnotations.compactMap { ($0 as? TripItemAnnotation)?.item }
                    if !items.isEmpty {
                        mapView.deselectAnnotation(cluster, animated: false)
                        onOpenCluster(items)
                        return
                    }
                }

                var rect = MKMapRect.null
                for c in coords {
                    let p = MKMapPoint(c)
                    rect = rect.union(MKMapRect(x: p.x, y: p.y, width: 0, height: 0))
                }
                let padded: MKMapRect
                if rect.size.width == 0 && rect.size.height == 0 {
                    // Single coordinate: zoom in directly.
                    let point = MKMapPoint(coords[0])
                    padded = MKMapRect(x: point.x - 500, y: point.y - 500, width: 1000, height: 1000)
                } else {
                    let dx = max(rect.size.width * 0.5, 200)
                    let dy = max(rect.size.height * 0.5, 200)
                    padded = rect.insetBy(dx: -dx, dy: -dy)
                }
                let memberIDs = Set(
                    cluster.memberAnnotations.compactMap { ($0 as? TripItemAnnotation)?.item.id }
                )
                mapView.setVisibleMapRect(padded, animated: true)
                mapView.deselectAnnotation(cluster, animated: false)

                // The zoom is not always enough. MapKit clusters on how much the
                // marker VIEWS overlap on screen, so members a little further
                // apart than the coincident threshold can still come back as one
                // bubble at the new zoom - and then tapping it zooms again and
                // nothing changes. If the same members are still grouped after
                // the animation settles, hand over the list instead of leaving a
                // bubble that does nothing.
                if let onOpenCluster, !memberIDs.isEmpty {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [weak mapView] in
                        guard let mv = mapView else { return }
                        let survivor = mv.annotations
                            .compactMap { $0 as? MKClusterAnnotation }
                            .first { c in
                                Set(c.memberAnnotations.compactMap {
                                    ($0 as? TripItemAnnotation)?.item.id
                                }) == memberIDs
                            }
                        guard let survivor else { return }
                        let items = survivor.memberAnnotations.compactMap {
                            ($0 as? TripItemAnnotation)?.item
                        }
                        if !items.isEmpty { onOpenCluster(items) }
                    }
                }
                return
            }

            // Visual halo: amber glow ring around selected marker. Mirrors web's
            // 3px blue halo on selected markers, recolored to fit the iOS palette.
            UIView.animate(withDuration: 0.18) {
                view.transform = CGAffineTransform(scaleX: 1.18, y: 1.18)
            }
            view.layer.shadowColor = UIColor(Color.sunAccent).cgColor
            view.layer.shadowRadius = 8
            view.layer.shadowOpacity = 0.7
            view.layer.shadowOffset = .zero
            view.alpha = 1

            guard !isUpdating else { return }
            if let ta = view.annotation as? TripItemAnnotation {
                selectedID = ta.item.id
            }
        }

        func mapView(_ mapView: MKMapView, didDeselect view: MKAnnotationView) {
            UIView.animate(withDuration: 0.18) {
                view.transform = .identity
            }
            view.layer.shadowOpacity = 0
            if let ta = view.annotation as? TripItemAnnotation, let style = styleFor?(ta.item),
               !highlightedItemIds.contains(ta.item.id) {
                view.alpha = style.alpha
            }

            guard !isUpdating else { return }
            selectedID = nil
            // Not inside this callback: MapKit is still changing the selection.
            if let ta = view.annotation as? TripItemAnnotation, ta.item.id == burstID {
                let id = ta.item.id
                DispatchQueue.main.async { [weak self, weak mapView] in
                    guard let self, let mapView, self.burstID == id,
                          !mapView.selectedAnnotations.contains(where: { ($0 as? TripItemAnnotation)?.item.id == id })
                    else { return }
                    self.burst(id: nil, in: mapView)
                }
            }
        }
    }
}
