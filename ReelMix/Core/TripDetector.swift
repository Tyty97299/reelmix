import Foundation

/// Groups photos taken away from home into automatic trips, using only photo metadata
/// and the bundled offline gazetteer.
enum TripDetector {
    static let awayDistanceKm = 150.0
    static let maxTripGapDays = 3.0
    static let maxTripRadiusKm = 350.0
    static let minimumPhotosPerTrip = 2

    struct Located {
        let record: AssetRecord
        let date: Date
        let latitude: Double
        let longitude: Double
        let place: Place?
    }

    /// Finds the place for a located record with the offline gazetteer.
    static func nearestPlace(for record: AssetRecord) -> Place? {
        guard let latitude = record.latitude, let longitude = record.longitude else { return nil }
        return Gazetteer.nearest(latitude: latitude, longitude: longitude, maxDistanceKm: 500)
    }

    static func homeBase(from located: [Located]) -> (latitude: Double, longitude: Double, key: String)? {
        var counts: [String: Int] = [:]
        var latest: [String: Date] = [:]
        for item in located {
            let place = item.place
            let key = place.map { "\($0.countryCode)|\($0.name)" } ?? "unknown"
            guard key != "unknown" else { continue }
            counts[key, default: 0] += 1
            if let existing = latest[key] {
                if item.date > existing { latest[key] = item.date }
            } else {
                latest[key] = item.date
            }
        }
        guard let bestKey = counts.keys.max(by: { lhs, rhs in
            let lc = counts[lhs] ?? 0, rc = counts[rhs] ?? 0
            if lc != rc { return lc < rc }
            return (latest[lhs] ?? .distantPast) < (latest[rhs] ?? .distantPast)
        }) else { return nil }
        var latSum = 0.0, lonSum = 0.0, count = 0.0
        for item in located {
            let place = item.place
            let key = place.map { "\($0.countryCode)|\($0.name)" } ?? "unknown"
            if key == bestKey {
                latSum += item.latitude
                lonSum += item.longitude
                count += 1
            }
        }
        guard count > 0 else { return nil }
        return (latSum / count, lonSum / count, bestKey)
    }

    static func homeCountryCode(records: [AssetRecord]) -> String? {
        var counts: [String: Int] = [:]
        for record in records {
            guard let place = nearestPlace(for: record) else { continue }
            counts[place.countryCode, default: 0] += 1
        }
        return counts.max { $0.value < $1.value }?.key
    }

    /// Detects automatic trips. Same area within a few consecutive days is one trip.
    static func detectTrips(records: [AssetRecord], calendar: Calendar = .current) -> [Trip] {
        var located: [Located] = []
        for record in records {
            guard let date = record.creationDate,
                  let latitude = record.latitude,
                  let longitude = record.longitude else { continue }
            located.append(Located(record: record, date: date, latitude: latitude, longitude: longitude, place: nearestPlace(for: record)))
        }
        guard located.count >= 2, let home = homeBase(from: located) else { return [] }

        let away = located.filter { item in
            Gazetteer.distanceKm(lat1: item.latitude, lon1: item.longitude, lat2: home.latitude, lon2: home.longitude) > awayDistanceKm
        }.sorted { $0.date < $1.date }
        guard !away.isEmpty else { return [] }

        var clusters: [[Located]] = []
        var current: [Located] = []
        var centroidLat = 0.0, centroidLon = 0.0

        for item in away {
            if let last = current.last {
                let gap = item.date.timeIntervalSince(last.date) / 86_400.0
                let distance = Gazetteer.distanceKm(lat1: item.latitude, lon1: item.longitude, lat2: centroidLat, lon2: centroidLon)
                if gap > maxTripGapDays || distance > maxTripRadiusKm {
                    clusters.append(current)
                    current = []
                }
            }
            current.append(item)
            let count = Double(current.count)
            centroidLat = current.reduce(0) { $0 + $1.latitude } / count
            centroidLon = current.reduce(0) { $0 + $1.longitude } / count
        }
        if !current.isEmpty { clusters.append(current) }

        var trips: [Trip] = []
        for cluster in clusters where cluster.count >= minimumPhotosPerTrip {
            let centroidLat = cluster.reduce(0) { $0 + $1.latitude } / Double(cluster.count)
            let centroidLon = cluster.reduce(0) { $0 + $1.longitude } / Double(cluster.count)
            // Pick the place nearest the trip centre, falling back to the most common place.
            let place = Gazetteer.nearest(latitude: centroidLat, longitude: centroidLon, maxDistanceKm: 600)
                ?? cluster.compactMap { $0.place }.mostCommon
            guard let place else { continue }
            let start = cluster.first?.date ?? Date()
            let end = cluster.last?.date ?? start
            let assetIDs = cluster.map { $0.record.id }
            let cover = cluster.max { $0.record.aestheticsScore < $1.record.aestheticsScore }?.record.id
            let placeSlug = place.name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
                .replacingOccurrences(of: " ", with: "-").lowercased()
            let id = "\(place.countryCode)-\(placeSlug)-\(Int(start.timeIntervalSince1970))"
            trips.append(Trip(id: id,
                              placeName: place.name,
                              country: place.country,
                              countryCode: place.countryCode,
                              region: nil,
                              startDate: start,
                              endDate: end,
                              assetIDs: assetIDs,
                              latitude: centroidLat,
                              longitude: centroidLon,
                              coverAssetID: cover))
        }
        return trips.sorted { $0.startDate > $1.startDate }
    }
}

private extension Array where Element == Place? {
    var mostCommon: Place? {
        var counts: [String: (Place, Int)] = [:]
        for case let place? in self {
            let key = "\(place.countryCode)|\(place.name)"
            counts[key] = (place, (counts[key]?.1 ?? 0) + 1)
        }
        return counts.values.max { $0.1 < $1.1 }?.0
    }
}
