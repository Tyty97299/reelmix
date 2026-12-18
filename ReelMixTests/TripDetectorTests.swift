import XCTest
import Foundation
@testable import ReelMix

final class TripDetectorTests: XCTestCase {
    private func paris(_ id: String, day: Int, offset: Double = 0) -> AssetRecord {
        TestFixtures.record(id: id, labels: ["landscape"], date: TestCalendar.date(2026, 3, day, hour: 10),
                            latitude: 48.8566 + offset, longitude: 2.3522 + offset)
    }

    private func martinique(_ id: String, day: Int) -> AssetRecord {
        TestFixtures.record(id: id, labels: ["beach"], date: TestCalendar.date(2026, 4, day, hour: 10),
                            latitude: 14.6415, longitude: -61.0242)
    }

    func testOfflineGazetteerFindsMartiniqueWithoutNetwork() {
        let place = Gazetteer.nearest(latitude: 14.6415, longitude: -61.0242, maxDistanceKm: 200)
        XCTAssertNotNil(place)
        let record = martinique("m1", day: 10)
        XCTAssertNotNil(TripDetector.nearestPlace(for: record))
    }

    func testPhotosAwayFromHomeBecomeOneTrip() {
        let records = [
            paris("p1", day: 1), paris("p2", day: 2), paris("p3", day: 3), paris("p4", day: 4),
            martinique("m1", day: 10), martinique("m2", day: 11), martinique("m3", day: 12)
        ]
        let trips = TripDetector.detectTrips(records: records, calendar: TestCalendar.utc())
        XCTAssertEqual(trips.count, 1)
        guard let trip = trips.first else { return }
        XCTAssertEqual(Set(trip.assetIDs), Set(["m1", "m2", "m3"]))
        XCTAssertEqual(trip.startDate, TestCalendar.date(2026, 4, 10, hour: 10))
        XCTAssertEqual(trip.endDate, TestCalendar.date(2026, 4, 12, hour: 10))
        XCTAssertFalse(trip.placeName.isEmpty)
        XCTAssertEqual(trip.coverAssetID != nil, true)
    }

    func testHomePhotosOnlyProduceNoTrip() {
        let records = [paris("p1", day: 1), paris("p2", day: 2), paris("p3", day: 3)]
        let trips = TripDetector.detectTrips(records: records, calendar: TestCalendar.utc())
        XCTAssertTrue(trips.isEmpty)
    }

    func testSingleAwayPhotoIsNotATrip() {
        let records = [
            paris("p1", day: 1), paris("p2", day: 2), paris("p3", day: 3),
            martinique("m1", day: 10)
        ]
        let trips = TripDetector.detectTrips(records: records, calendar: TestCalendar.utc())
        XCTAssertTrue(trips.isEmpty)
    }
}
