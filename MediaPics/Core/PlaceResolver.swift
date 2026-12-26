import Foundation
import CoreLocation

/// A place name resolved from photo GPS coordinates on the device.
struct ResolvedPlace: Codable, Hashable, Sendable {
    var name: String
    var country: String
    var countryCode: String
    /// County, district or neighbourhood, when the geocoder knows one.
    var area: String? = nil
    /// State, province or region, when the geocoder knows one.
    var region: String? = nil
}

/// On-device place names: Apple's reverse geocoder plus the bundled offline gazetteer.
/// The result is cached on the device by rounded coordinate so the same area is never
/// looked up twice. No server of ours is called.
enum PlaceResolver {
    private static let cache = PlaceNameCache()

    static func cacheKey(latitude: Double, longitude: Double) -> String {
        String(format: "%.3f,%.3f", latitude, longitude)
    }

    /// Resolves a real place name for the coordinates. The offline gazetteer answers
    /// immediately when the photo is close to a known city; otherwise the system
    /// reverse geocoder runs and its answer is cached on the device.
    static func resolve(latitude: Double, longitude: Double, cacheDirectory: URL? = nil) async -> ResolvedPlace? {
        let key = cacheKey(latitude: latitude, longitude: longitude)
        if let cached = await cache.value(for: key, directory: cacheDirectory) { return cached }
        var resolved: ResolvedPlace? = nil
        if let near = Gazetteer.nearest(latitude: latitude, longitude: longitude, maxDistanceKm: 18) {
            resolved = ResolvedPlace(name: near.name, country: near.country, countryCode: near.countryCode, area: near.area.isEmpty ? nil : near.area, region: near.region.isEmpty ? nil : near.region)
        }
        if resolved == nil {
            resolved = await reverseGeocode(latitude: latitude, longitude: longitude)
        }
        if resolved == nil, let far = Gazetteer.nearest(latitude: latitude, longitude: longitude, maxDistanceKm: 600) {
            resolved = ResolvedPlace(name: far.name, country: far.country, countryCode: far.countryCode, area: far.area.isEmpty ? nil : far.area, region: far.region.isEmpty ? nil : far.region)
        }
        if let resolved {
            await cache.set(resolved, for: key, directory: cacheDirectory)
        }
        return resolved
    }

    private static func reverseGeocode(latitude: Double, longitude: Double) async -> ResolvedPlace? {
        let location = CLLocation(latitude: latitude, longitude: longitude)
        let placemarks: [CLPlacemark] = await withCheckedContinuation { continuation in
            let geocoder = CLGeocoder()
            geocoder.reverseGeocodeLocation(location) { placemarks, _ in
                continuation.resume(returning: placemarks ?? [])
            }
        }
        guard let mark = placemarks.first else { return nil }
        let city = mark.locality ?? mark.subAdministrativeArea ?? mark.administrativeArea ?? mark.name ?? ""
        let country = mark.country ?? ""
        guard !city.isEmpty || !country.isEmpty else { return nil }
        let area = (mark.subAdministrativeArea ?? mark.subLocality ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let region = (mark.administrativeArea ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return ResolvedPlace(name: city.isEmpty ? country : city,
                             country: country,
                             countryCode: mark.isoCountryCode ?? "",
                             area: area.isEmpty ? nil : area,
                             region: region.isEmpty ? nil : region)
    }

    /// True when the photo matches a typed place name. It checks the stored place and
    /// country, a resolved place name, and the GPS coordinates against the gazetteer,
    /// so a typed place matches even when no Vision label names it.
    static func matches(record: AssetRecord, place: String?) -> Bool {
        guard let place = place?.trimmingCharacters(in: .whitespacesAndNewlines), !place.isEmpty else { return true }
        let needle = Gazetteer.canonical(place)
        guard !needle.isEmpty else { return true }
        var candidates = [record.placeName, record.area, record.region, record.country, record.countryCode,
                          record.tags?.placeName, record.tags?.area, record.tags?.region, record.tags?.country]
            .compactMap { $0?.lowercased() }
        if candidates.isEmpty, let coordinate = record.coordinate,
           let nearest = Gazetteer.nearest(latitude: coordinate.latitude, longitude: coordinate.longitude, maxDistanceKm: 500) {
            candidates.append(nearest.name.lowercased())
            candidates.append(nearest.area.lowercased())
            candidates.append(nearest.region.lowercased())
            candidates.append(nearest.country.lowercased())
        }
        for candidate in candidates where !candidate.isEmpty {
            let value = Gazetteer.canonical(candidate)
            if value == needle || value.contains(needle) { return true }
            if value.count >= 4 && needle.contains(value) { return true }
        }
        if let coordinate = record.coordinate {
            if let nearest = Gazetteer.nearest(latitude: coordinate.latitude, longitude: coordinate.longitude, maxDistanceKm: 120) {
                let name = Gazetteer.canonical(nearest.name)
                let area = Gazetteer.canonical(nearest.area)
                let region = Gazetteer.canonical(nearest.region)
                let country = Gazetteer.canonical(nearest.country)
                let known = [name, area, region, country].filter { !$0.isEmpty }
                if known.contains(needle) || needle.contains(name) { return true }
                if area.count >= 4 && needle.contains(area) { return true }
                if region.count >= 4 && needle.contains(region) { return true }
                if country.count >= 4 && needle.contains(country) { return true }
            }
            if let target = Gazetteer.place(matching: place) {
                let distance = Gazetteer.distanceKm(lat1: coordinate.latitude, lon1: coordinate.longitude, lat2: target.latitude, lon2: target.longitude)
                if distance <= 120 { return true }
            }
        }
        return false
    }
}

/// Cached reverse-geocoded place names, kept in the app's index folder on this iPhone.
actor PlaceNameCache {
    private var values: [String: ResolvedPlace] = [:]
    private var loaded = false
    private var savedDirectory: URL? = nil

    private func fileURL(directory: URL?) -> URL {
        let base = directory ?? (FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory)
            .appendingPathComponent("MediaPics", isDirectory: true)
            .appendingPathComponent("index", isDirectory: true)
        return base.appendingPathComponent("place-cache.json")
    }

    private func loadIfNeeded(directory: URL?) {
        guard !loaded else { return }
        loaded = true
        savedDirectory = directory
        let url = fileURL(directory: directory)
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([String: ResolvedPlace].self, from: data) else { return }
        values = decoded
    }

    func value(for key: String, directory: URL?) -> ResolvedPlace? {
        loadIfNeeded(directory: directory)
        return values[key]
    }

    func set(_ place: ResolvedPlace, for key: String, directory: URL?) {
        loadIfNeeded(directory: directory)
        values[key] = place
        let url = fileURL(directory: directory)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(values) {
            try? data.write(to: url, options: [.atomic])
        }
    }
}
