// NavigationTests.swift
// KTMNavigationAppTests
//
// Unit + integration tests for the Navigation screen only.
// Covers: PlaceInfo model, PlaceReview, PlaceEnrichmentService helpers,
//         NavigationViewModel state machine, search/map-tap flow.
// Scope: Navigation screen only. No Bluetooth, Fuel, Rides, Squad, Settings, Dashboard.

import XCTest
import CoreLocation
import MapKit
@testable import KTMNavigationApp

// MARK: - PlaceInfo Model Tests

final class PlaceInfoModelTests: XCTestCase {

    // MARK: Helpers

    private func makePlace(
        distanceMeters: CLLocationDistance? = nil,
        travelTimeSeconds: TimeInterval? = nil,
        phoneNumber: String? = nil
    ) -> PlaceInfo {
        PlaceInfo(
            id: "test-place-1",
            name: "Test Cafe",
            coordinate: CLLocationCoordinate2D(latitude: 18.5204, longitude: 73.8567),
            category: nil,
            categoryName: "Cafe",
            categoryIcon: "cup.and.saucer.fill",
            address: "MG Road, Pune",
            phoneNumber: phoneNumber,
            distanceMeters: distanceMeters,
            travelTimeSeconds: travelTimeSeconds
        )
    }

    // MARK: formattedDistance

    func testFormattedDistance_nil_whenNoDistance() {
        let place = makePlace(distanceMeters: nil)
        XCTAssertNil(place.formattedDistance, "Should be nil when distance is not set")
    }

    func testFormattedDistance_meters_forDistanceLessThan1km() {
        let place = makePlace(distanceMeters: 850)
        XCTAssertEqual(place.formattedDistance, "850 m")
    }

    func testFormattedDistance_km_forDistanceAtLeast1km() {
        let place = makePlace(distanceMeters: 1500)
        XCTAssertEqual(place.formattedDistance, "1.5 km")
    }

    func testFormattedDistance_exactlyBoundary_1000m_showsKm() {
        let place = makePlace(distanceMeters: 1000)
        XCTAssertEqual(place.formattedDistance, "1.0 km")
    }

    func testFormattedDistance_largeValue() {
        let place = makePlace(distanceMeters: 13400)
        XCTAssertEqual(place.formattedDistance, "13.4 km")
    }

    // MARK: formattedTravelTime

    func testFormattedTravelTime_nil_whenNoTime() {
        let place = makePlace(travelTimeSeconds: nil)
        XCTAssertNil(place.formattedTravelTime, "Should be nil when travelTimeSeconds is not set")
    }

    func testFormattedTravelTime_minutesOnly() {
        let place = makePlace(travelTimeSeconds: 28 * 60)
        XCTAssertEqual(place.formattedTravelTime, "28 min")
    }

    func testFormattedTravelTime_hoursAndMinutes() {
        let place = makePlace(travelTimeSeconds: 90 * 60)
        XCTAssertEqual(place.formattedTravelTime, "1 hr 30 min")
    }

    func testFormattedTravelTime_exactlyHours_noMinuteSuffix() {
        let place = makePlace(travelTimeSeconds: 2 * 3600)
        XCTAssertEqual(place.formattedTravelTime, "2 hr")
    }

    func testFormattedTravelTime_veryShort_minIsOne() {
        // Less than 1 min rounds up to 1 min
        let place = makePlace(travelTimeSeconds: 30)
        XCTAssertEqual(place.formattedTravelTime, "1 min")
    }

    // MARK: phoneCallUrl

    func testPhoneCallUrl_nil_whenNoPhone() {
        let place = makePlace(phoneNumber: nil)
        XCTAssertNil(place.phoneCallUrl)
    }

    func testPhoneCallUrl_validNumber() {
        let place = makePlace(phoneNumber: "+91 82374 00300")
        let url = place.phoneCallUrl
        XCTAssertNotNil(url)
        XCTAssertEqual(url?.scheme, "tel")
        XCTAssertTrue(url!.absoluteString.contains("918237400300"),
                      "URL should strip spaces and dashes. Got: \(url!.absoluteString)")
    }

    func testPhoneCallUrl_onlySymbols_returnsNil() {
        let place = makePlace(phoneNumber: "--- ---")
        XCTAssertNil(place.phoneCallUrl, "Phone with no digits should return nil URL")
    }

    // MARK: Equatable

    func testPlaceInfoEquatable_sameId_sameFields_isEqual() {
        let a = makePlace(distanceMeters: 500, travelTimeSeconds: 300)
        var b = makePlace(distanceMeters: 500, travelTimeSeconds: 300)
        b.isLoadingDetails = false
        XCTAssertEqual(a, b)
    }

    func testPlaceInfoEquatable_differentId_notEqual() {
        let a = makePlace()
        var b = makePlace()
        b.id = "different-id"
        XCTAssertNotEqual(a, b)
    }

    // MARK: categoryDetails – OSM values

    func testCategoryDetails_osmFuel() {
        let (icon, name) = PlaceInfo.categoryDetails(forOsmValue: "fuel", osmKey: "amenity")
        XCTAssertEqual(icon, "fuelpump.fill")
        XCTAssertEqual(name, "Petrol Station")
    }

    func testCategoryDetails_osmCafe() {
        let (icon, name) = PlaceInfo.categoryDetails(forOsmValue: "cafe", osmKey: "amenity")
        XCTAssertEqual(icon, "cup.and.saucer.fill")
        XCTAssertEqual(name, "Cafe")
    }

    func testCategoryDetails_osmRestaurant() {
        let (icon, name) = PlaceInfo.categoryDetails(forOsmValue: "restaurant", osmKey: "amenity")
        XCTAssertEqual(icon, "fork.knife")
        XCTAssertEqual(name, "Restaurant")
    }

    func testCategoryDetails_osmHotel() {
        let (icon, _) = PlaceInfo.categoryDetails(forOsmValue: "hotel", osmKey: "tourism")
        XCTAssertEqual(icon, "bed.double.fill")
    }

    func testCategoryDetails_osmUnknown_fallbackLocation() {
        let (icon, name) = PlaceInfo.categoryDetails(forOsmValue: "some_unknown_value", osmKey: nil)
        XCTAssertEqual(icon, "mappin.and.ellipse")
        XCTAssertEqual(name, "Location")
    }

    func testCategoryDetails_osmNil_fallbackLocation() {
        let (icon, name) = PlaceInfo.categoryDetails(forOsmValue: nil, osmKey: nil)
        XCTAssertEqual(icon, "mappin.and.ellipse")
        XCTAssertEqual(name, "Location")
    }

    // MARK: categoryDetails – MKPointOfInterestCategory

    func testCategoryDetails_mkGasStation() {
        let (icon, name) = PlaceInfo.categoryDetails(for: .gasStation)
        XCTAssertEqual(icon, "fuelpump.fill")
        XCTAssertEqual(name, "Petrol Station")
    }

    func testCategoryDetails_mkCafe() {
        let (icon, name) = PlaceInfo.categoryDetails(for: .cafe)
        XCTAssertEqual(icon, "cup.and.saucer.fill")
        XCTAssertEqual(name, "Cafe")
    }

    func testCategoryDetails_mkHospital() {
        let (icon, name) = PlaceInfo.categoryDetails(for: .hospital)
        XCTAssertEqual(icon, "cross.case.fill")
        XCTAssertEqual(name, "Hospital")
    }

    func testCategoryDetails_mkNil_fallbackLocation() {
        let (icon, name) = PlaceInfo.categoryDetails(for: nil)
        XCTAssertEqual(icon, "mappin.and.ellipse")
        XCTAssertEqual(name, "Location")
    }

    // MARK: PlaceInfo.from(photonResult:)

    func testFromPhotonResult_setsFields() {
        let photon = PhotonSearchResult(
            id: "ph-1",
            title: "Shaniwar Wada",
            subtitle: "Pune, Maharashtra",
            coordinate: CLLocationCoordinate2D(latitude: 18.5195, longitude: 73.8553),
            osmValue: "castle",
            osmKey: "historic",
            phone: "+91 20 1234 5678",
            website: "https://example.com",
            openingHours: "9:00 AM – 6:00 PM",
            rating: 4.5,
            reviewCount: 200
        )
        let place = PlaceInfo.from(photonResult: photon)
        XCTAssertEqual(place.id, "ph-1")
        XCTAssertEqual(place.name, "Shaniwar Wada")
        XCTAssertEqual(place.address, "Pune, Maharashtra")
        XCTAssertNotNil(place.url)
        XCTAssertTrue(place.isLoadingETA)
    }
}

// MARK: - PlaceReview Tests

final class PlaceReviewTests: XCTestCase {

    func testPlaceReview_equatable() {
        let r1 = PlaceReview(id: "r1", author: "Alice", rating: 5, relativeTime: "2 days ago", text: "Great!")
        let r2 = PlaceReview(id: "r1", author: "Alice", rating: 5, relativeTime: "2 days ago", text: "Great!")
        XCTAssertEqual(r1, r2)
    }

    func testPlaceReview_notEqual_differentId() {
        let r1 = PlaceReview(id: "r1", author: "Alice", rating: 5, relativeTime: nil, text: nil)
        let r2 = PlaceReview(id: "r2", author: "Alice", rating: 5, relativeTime: nil, text: nil)
        XCTAssertNotEqual(r1, r2)
    }

    func testPlaceReview_ratingClampCheck() {
        // We allow any Int rating; validate our test data parses correctly
        let r = PlaceReview(id: "r3", author: "Bob", rating: 3, relativeTime: "1 week ago", text: "Average")
        XCTAssertEqual(r.rating, 3)
    }
}

// MARK: - PlaceEnrichmentService Helper Tests

final class PlaceEnrichmentServiceHelperTests: XCTestCase {

    // MARK: parseOpenNowStatus

    func testParseOpenNowStatus_openVariant() {
        XCTAssertEqual(PlaceEnrichmentService.parseOpenNowStatus("Open · Closes 11 PM"), true)
    }

    func testParseOpenNowStatus_openNow() {
        XCTAssertEqual(PlaceEnrichmentService.parseOpenNowStatus("Open now"), true)
    }

    func testParseOpenNowStatus_closedVariant() {
        XCTAssertEqual(PlaceEnrichmentService.parseOpenNowStatus("Closed · Opens 7 AM"), false)
    }

    func testParseOpenNowStatus_closedNow() {
        XCTAssertEqual(PlaceEnrichmentService.parseOpenNowStatus("Closed"), false)
    }

    func testParseOpenNowStatus_nil_returnsNil() {
        XCTAssertNil(PlaceEnrichmentService.parseOpenNowStatus(nil))
    }

    func testParseOpenNowStatus_emptyString_returnsNil() {
        XCTAssertNil(PlaceEnrichmentService.parseOpenNowStatus(""))
    }

    func testParseOpenNowStatus_unknownString_returnsNil() {
        XCTAssertNil(PlaceEnrichmentService.parseOpenNowStatus("Hours not available"))
    }

    // MARK: evaluateOpeningHours

    func testEvaluateOpeningHours_24_7() {
        let (isOpen, detail) = PlaceEnrichmentService.evaluateOpeningHours("24/7")
        XCTAssertEqual(isOpen, true)
        XCTAssertFalse(detail.isEmpty)
    }

    func testEvaluateOpeningHours_insideRange() {
        // 00:00-23:59 (ASCII hyphen) covers all minutes – always open
        var comps = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        comps.hour = 10; comps.minute = 0; comps.second = 0
        let tenAM = Calendar.current.date(from: comps)!
        let (isOpen, _) = PlaceEnrichmentService.evaluateOpeningHours("00:00-23:59", now: tenAM)
        XCTAssertEqual(isOpen, true)
    }

    func testEvaluateOpeningHours_outsideRange() {
        // 03:00-03:01 – inject noon so we know it's outside the window
        var comps = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        comps.hour = 12; comps.minute = 0; comps.second = 0
        let noon = Calendar.current.date(from: comps)!
        let (isOpen, _) = PlaceEnrichmentService.evaluateOpeningHours("03:00-03:01", now: noon)
        XCTAssertEqual(isOpen, false)
    }

    func testEvaluateOpeningHours_returnsTimes_whenOpen() {
        // 09:00-18:00, inject 10 AM → open with detail containing "Closes"
        var comps = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        comps.hour = 10; comps.minute = 0; comps.second = 0
        let tenAM = Calendar.current.date(from: comps)!
        let (isOpen, detail) = PlaceEnrichmentService.evaluateOpeningHours("09:00-18:00", now: tenAM)
        XCTAssertEqual(isOpen, true)
        XCTAssertTrue(detail.contains("Closes"), "Open detail should say when it closes. Got: \(detail)")
    }

    func testEvaluateOpeningHours_unknownFormat_returnsNilIsOpen() {
        let (isOpen, _) = PlaceEnrichmentService.evaluateOpeningHours("By appointment only")
        XCTAssertNil(isOpen)
    }
}

// MARK: - NavigationViewModel State Machine Tests

@MainActor
final class NavigationViewModelTests: XCTestCase {

    var vm: NavigationViewModel!

    override func setUp() async throws {
        try await super.setUp()
        NavigationEngine.shared.stopNavigationSync()
        NavigationEngine.shared.activeDestinationCoordinate = nil
        NavigationEngine.shared.activeDestinationTitle = nil
        vm = NavigationViewModel()
    }

    override func tearDown() async throws {
        vm?.stopNavigation()
        NavigationEngine.shared.stopNavigationSync()
        NavigationEngine.shared.activeDestinationCoordinate = nil
        NavigationEngine.shared.activeDestinationTitle = nil
        vm = nil
        try await super.tearDown()
    }

    // MARK: Helper

    private func makePhoton(
        id: String = "loc-1",
        title: String = "Pune Airport",
        lat: Double = 18.5804,
        lon: Double = 73.9197
    ) -> PhotonSearchResult {
        PhotonSearchResult(
            id: id,
            title: title,
            subtitle: "Pune, Maharashtra, India",
            coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon),
            osmValue: "aerodrome",
            osmKey: "aeroway"
        )
    }

    // MARK: selectPhotonPlace

    func testSelectPhotonPlace_setsSelectedPlaceInfo() async throws {
        let result = makePhoton()
        vm.selectPhotonPlace(result)

        // Check synchronous state changes
        XCTAssertNotNil(vm.selectedPlaceInfo, "selectedPlaceInfo should be set immediately")
        XCTAssertEqual(vm.selectedPlaceInfo?.name, "Pune Airport")
        XCTAssertEqual(vm.selectedPlaceInfo?.id, "loc-1")
        XCTAssertTrue(vm.selectedPlaceInfo?.isLoadingDetails == true,
                      "Should start loading details immediately")
    }

    func testSelectPhotonPlace_clearsSearchResults() {
        vm.searchResults = [makePhoton(id: "r1"), makePhoton(id: "r2")]
        vm.selectPhotonPlace(makePhoton())
        XCTAssertTrue(vm.searchResults.isEmpty, "Search results should be cleared on place selection")
    }

    func testSelectPhotonPlace_clearsRoutingError() {
        vm.routingErrorMessage = "Some old error"
        vm.selectPhotonPlace(makePhoton())
        XCTAssertNil(vm.routingErrorMessage, "Routing error should be cleared when selecting a place")
    }

    func testSelectPhotonPlace_doesNOT_immediatelySetDestination() {
        // Selecting a photon place should show the details card, NOT immediately route
        vm.selectPhotonPlace(makePhoton())
        // Destination is NOT set until user explicitly taps "Ride Here" / "Directions"
        XCTAssertNil(vm.selectedDestination,
                     "Destination should NOT be set by selectPhotonPlace – only shown in card")
    }

    // MARK: inspectTappedMapCoordinate

    func testInspectTappedMapCoordinate_setsDroppedPin() {
        let coord = CLLocationCoordinate2D(latitude: 18.47248, longitude: 73.82254)
        vm.inspectTappedMapCoordinate(coord)

        XCTAssertNotNil(vm.selectedPlaceInfo)
        XCTAssertEqual(vm.selectedPlaceInfo?.name, "Dropped Pin")
        XCTAssertEqual(vm.selectedPlaceInfo?.categoryName, "Pinned Location")
        XCTAssertTrue(vm.selectedPlaceInfo?.isLoadingDetails == true)
        XCTAssertTrue(vm.selectedPlaceInfo?.isLoadingETA == true)
    }

    func testInspectTappedMapCoordinate_idContainsCoordinate() {
        let coord = CLLocationCoordinate2D(latitude: 18.5, longitude: 73.9)
        vm.inspectTappedMapCoordinate(coord)
        XCTAssertTrue(vm.selectedPlaceInfo?.id.contains("tap_") == true,
                      "Dropped pin id should start with 'tap_'")
    }

    func testInspectTappedMapCoordinate_clearsRoutingError() {
        vm.routingErrorMessage = "Route not found"
        vm.inspectTappedMapCoordinate(CLLocationCoordinate2D(latitude: 18.5, longitude: 73.9))
        XCTAssertNil(vm.routingErrorMessage)
    }

    func testInspectTappedMapCoordinate_doesNOT_immediatelyRoute() {
        vm.inspectTappedMapCoordinate(CLLocationCoordinate2D(latitude: 18.5, longitude: 73.9))
        XCTAssertNil(vm.selectedDestination,
                     "Tapping map shows card, not route preview immediately")
    }

    // MARK: previewDirectionsToPlace

    func testPreviewDirectionsToPlace_clearsSelectedPlaceInfo() {
        let photon = makePhoton()
        vm.selectPhotonPlace(photon)
        XCTAssertNotNil(vm.selectedPlaceInfo)

        let place = vm.selectedPlaceInfo!
        vm.previewDirectionsToPlace(place)
        XCTAssertNil(vm.selectedPlaceInfo,
                     "selectedPlaceInfo should be nil after previewing directions")
    }

    func testPreviewDirectionsToPlace_setsDestination_whenTargetIsDestination() {
        vm.activeSearchTarget = .destination
        let photon = makePhoton(lat: 18.5804, lon: 73.9197)
        vm.selectPhotonPlace(photon)
        let place = vm.selectedPlaceInfo!
        vm.previewDirectionsToPlace(place)
        XCTAssertNotNil(vm.selectedDestination)
        XCTAssertEqual(vm.selectedDestination?.latitude ?? 0, 18.5804, accuracy: 0.0001)
    }

    // MARK: dismissPlaceInfo

    func testDismissPlaceInfo_clearsInfo() {
        vm.selectPhotonPlace(makePhoton())
        XCTAssertNotNil(vm.selectedPlaceInfo)
        vm.dismissPlaceInfo()
        XCTAssertNil(vm.selectedPlaceInfo)
    }

    // MARK: startNavigationToPlace

    func testStartNavigationToPlace_setsDestinationAndClearsCard() {
        let photon = makePhoton(lat: 18.5804, lon: 73.9197)
        vm.selectPhotonPlace(photon)
        let place = vm.selectedPlaceInfo!

        vm.startNavigationToPlace(place)
        XCTAssertNil(vm.selectedPlaceInfo, "Card should be dismissed when navigation starts")
        XCTAssertNotNil(vm.selectedDestination)
        XCTAssertEqual(vm.selectedDestinationTitle, "Pune Airport")
    }

    // MARK: addPlaceAsWaypoint

    func testAddPlaceAsWaypoint_appendsWaypoint() {
        let photon = makePhoton(lat: 18.5804, lon: 73.9197)
        vm.selectPhotonPlace(photon)
        let place = vm.selectedPlaceInfo!

        let initialCount = vm.waypoints.count
        vm.addPlaceAsWaypoint(place)
        XCTAssertEqual(vm.waypoints.count, initialCount + 1)
    }

    func testAddPlaceAsWaypoint_clearsCard() {
        let photon = makePhoton()
        vm.selectPhotonPlace(photon)
        let place = vm.selectedPlaceInfo!
        vm.addPlaceAsWaypoint(place)
        XCTAssertNil(vm.selectedPlaceInfo)
    }

    func testWaypointLimit_maxFive() {
        // Fill up 5 waypoints first
        for i in 0..<5 {
            let wp = WaypointItem(coordinate: CLLocationCoordinate2D(latitude: 18.5 + Double(i) * 0.01, longitude: 73.9), title: "WP\(i)")
            vm.waypoints.append(wp)
        }
        XCTAssertEqual(vm.waypoints.count, 5)

        // Trying to add one more via addPlaceAsWaypoint should be ignored
        let photon = makePhoton(id: "overflow")
        vm.selectedPlaceInfo = PlaceInfo(
            id: photon.id,
            name: photon.title,
            coordinate: photon.coordinate,
            category: nil,
            categoryName: "Location",
            categoryIcon: "mappin",
            address: photon.subtitle
        )
        let place = vm.selectedPlaceInfo!
        vm.addPlaceAsWaypoint(place)
        XCTAssertEqual(vm.waypoints.count, 5, "Should NOT add waypoint when limit is 5")
    }

    // MARK: selectSearchResult

    func testSelectSearchResult_destination_callsSelectPhotonPlace_notImmediateRoute() {
        vm.activeSearchTarget = .destination
        let result = makePhoton()
        vm.selectSearchResult(result)

        // Should show place card, not jump straight to route preview
        XCTAssertNotNil(vm.selectedPlaceInfo,
                        "selectSearchResult(destination) should open the place details card")
        XCTAssertNil(vm.selectedDestination,
                     "Destination should NOT be set without explicit user tap on Ride Here / Directions")
    }

    func testSelectSearchResult_clearsRoutingError() {
        vm.routingErrorMessage = "Cannot calculate route"
        vm.activeSearchTarget = .destination
        vm.selectSearchResult(makePhoton())
        XCTAssertNil(vm.routingErrorMessage)
    }

    func testSelectSearchResult_clearsSearchResults() {
        vm.searchResults = [makePhoton(id: "s1"), makePhoton(id: "s2")]
        vm.selectSearchResult(makePhoton())
        XCTAssertTrue(vm.searchResults.isEmpty)
    }

    // MARK: Routing error cleared on inspect

    func testRoutingErrorClearedOnInspectCoordinate() {
        vm.routingErrorMessage = "Failed to calculate route"
        vm.inspectTappedMapCoordinate(CLLocationCoordinate2D(latitude: 18.5, longitude: 73.9))
        XCTAssertNil(vm.routingErrorMessage)
    }

    func testCancelSearch_clearsQueryAndResults() {
        vm.searchQuery = "ace"
        vm.destSearchText = "ace"
        vm.originSearchText = "pune"
        vm.searchResults = [makePhoton(id: "s1")]
        vm.cancelSearch()
        XCTAssertTrue(vm.searchQuery.isEmpty)
        XCTAssertTrue(vm.destSearchText.isEmpty)
        XCTAssertTrue(vm.originSearchText.isEmpty)
        XCTAssertTrue(vm.searchResults.isEmpty)
    }

    func testCancelActiveNavigation_clearsNavigationAndShowsDestinationCard() {
        let photon = makePhoton(id: "dest-1", title: "Pune Airport", lat: 18.5804, lon: 73.9197)
        vm.selectPhotonPlace(photon)
        let place = vm.selectedPlaceInfo!
        vm.startNavigationToPlace(place)
        vm.isRoutePlannerExpanded = true

        vm.cancelActiveNavigation()

        XCTAssertNil(vm.selectedDestination)
        XCTAssertNil(vm.selectedDestinationTitle)
        XCTAssertTrue(vm.destSearchText.isEmpty)
        XCTAssertFalse(vm.isRoutePlannerExpanded)
        XCTAssertTrue(vm.remainingRouteCoordinates.isEmpty)
        XCTAssertTrue(vm.availableRoutes.isEmpty)
        XCTAssertNotNil(vm.selectedPlaceInfo)
        XCTAssertEqual(vm.selectedPlaceInfo?.name, "Pune Airport")
    }
}

// MARK: - EnrichedPlaceMetadata Tests

final class EnrichedPlaceMetadataTests: XCTestCase {

    func testEnrichedPlaceMetadata_defaultValues() {
        let meta = EnrichedPlaceMetadata()
        XCTAssertNil(meta.name)
        XCTAssertNil(meta.phoneNumber)
        XCTAssertNil(meta.websiteURL)
        XCTAssertNil(meta.rating)
        XCTAssertNil(meta.reviewCount)
        XCTAssertTrue(meta.photoUrls.isEmpty)
        XCTAssertTrue(meta.reviews.isEmpty)
        XCTAssertTrue(meta.weeklyHours.isEmpty)
        XCTAssertNil(meta.isOpenNow)
        XCTAssertNil(meta.featureId)
    }
}

// MARK: - WaypointItem Tests

final class WaypointItemTests: XCTestCase {

    func testWaypointItem_defaultsToNilCoordinate() {
        let wp = WaypointItem()
        XCTAssertNil(wp.coordinate)
        XCTAssertTrue(wp.title.isEmpty)
    }

    func testWaypointItem_withCoordinate() {
        let coord = CLLocationCoordinate2D(latitude: 18.52, longitude: 73.86)
        let wp = WaypointItem(coordinate: coord, title: "Lal Mahal")
        XCTAssertEqual(wp.coordinate?.latitude ?? 0, 18.52, accuracy: 0.0001)
        XCTAssertEqual(wp.title, "Lal Mahal")
    }

    func testWaypointItem_uniqueId() {
        let wp1 = WaypointItem()
        let wp2 = WaypointItem()
        XCTAssertNotEqual(wp1.id, wp2.id, "Each waypoint should have a unique UUID")
    }
}
