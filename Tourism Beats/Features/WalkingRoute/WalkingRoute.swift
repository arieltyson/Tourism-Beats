import Foundation

// MARK: - GeoPoint

/// A position on the map, in degrees.
struct GeoPoint: Hashable, Sendable {
    let latitude: Double
    let longitude: Double
}

// MARK: - WalkingRoute

/// A short walk through a city's historic or commercial core: numbered stops
/// joined by real streets, in the order that walks the least and never
/// repeats a street.
///
/// Routes are bundled for cities with a Walk Score of 90 or more and are
/// built from OpenStreetMap by `Scripts/generate_walking_routes.py`.
struct WalkingRoute: Sendable, Equatable {
    struct Stop: Sendable, Equatable {
        let name: String
        let point: GeoPoint
    }

    /// A street the route follows, with the stretch it walks, so its name can
    /// be written along it.
    struct StreetName: Sendable, Equatable {
        let name: String
        let line: [GeoPoint]
    }

    /// A street drawn around the route for context.
    struct Street: Sendable, Equatable {
        enum Kind: String, Sendable {
            case major
            case minor
        }

        let kind: Kind
        let line: [GeoPoint]
    }

    /// The neighbourhood the route covers, such as "Westminster".
    let area: String
    let distanceMeters: Int
    /// Rounded to five minutes, because walking pace varies more than that.
    let minutes: Int
    /// The stops in walking order. There are always at least two.
    let stops: [Stop]
    /// The walk from the first stop to the last.
    let path: [GeoPoint]
    /// The streets the route follows, longest stretch first.
    let streetNames: [StreetName]
    let streets: [Street]
    /// Each body of water as its outline and any islands cut out of it.
    let water: [[[GeoPoint]]]
}

// MARK: - Decoding

extension WalkingRoute {
    /// One route as the bundled file stores it, with each line in Google's
    /// encoded polyline format to keep the file small.
    struct Record: Decodable, Sendable {
        struct Stop: Decodable, Sendable {
            let name: String
            let point: [Double]
        }

        struct NamedLine: Decodable, Sendable {
            let name: String
            let line: String
        }

        struct Street: Decodable, Sendable {
            let kind: String
            let line: String
        }

        let city: String
        let administrativeArea: String?
        let countryCode: String
        let area: String
        let distanceMeters: Int
        let minutes: Int
        let stops: [Stop]
        let path: String
        let streetNames: [NamedLine]
        let streets: [Street]
        let water: [[String]]
    }

    enum DecodingFailure: Error, Equatable {
        case malformedLine
        case tooFewStops
        case unknownStreetKind(String)
    }

    /// Checks a stored route as it enters the app, so a damaged file shows no
    /// route rather than a wrong one.
    init(record: Record) throws(DecodingFailure) {
        guard record.stops.count >= 2 else { throw .tooFewStops }

        var stops: [Stop] = []
        for stop in record.stops {
            guard stop.point.count == 2 else { throw .malformedLine }
            stops.append(Stop(name: stop.name, point: GeoPoint(latitude: stop.point[0], longitude: stop.point[1])))
        }

        guard let path = Polyline.decode(record.path), path.count >= 2 else { throw .malformedLine }

        var streetNames: [StreetName] = []
        for named in record.streetNames {
            guard let line = Polyline.decode(named.line) else { throw .malformedLine }
            streetNames.append(StreetName(name: named.name, line: line))
        }

        var streets: [Street] = []
        for street in record.streets {
            guard let kind = Street.Kind(rawValue: street.kind) else { throw .unknownStreetKind(street.kind) }
            guard let line = Polyline.decode(street.line) else { throw .malformedLine }
            streets.append(Street(kind: kind, line: line))
        }

        var water: [[[GeoPoint]]] = []
        for body in record.water {
            var rings: [[GeoPoint]] = []
            for encoded in body {
                guard let ring = Polyline.decode(encoded) else { throw .malformedLine }
                rings.append(ring)
            }
            water.append(rings)
        }

        self.init(
            area: record.area,
            distanceMeters: record.distanceMeters,
            minutes: record.minutes,
            stops: stops,
            path: path,
            streetNames: streetNames,
            streets: streets,
            water: water
        )
    }
}

// MARK: - Polyline

/// Google's encoded polyline format at five decimal places, about a metre.
/// https://developers.google.com/maps/documentation/utilities/polylinealgorithm
enum Polyline {
    /// The points in `encoded`, or nil if it ends partway through a number.
    static func decode(_ encoded: String) -> [GeoPoint]? {
        var points: [GeoPoint] = []
        var bytes = encoded.utf8.makeIterator()
        var latitude = 0
        var longitude = 0

        while let first = bytes.next() {
            guard let latitudeChange = Self.nextValue(startingWith: first, from: &bytes),
                  let next = bytes.next(),
                  let longitudeChange = Self.nextValue(startingWith: next, from: &bytes)
            else { return nil }
            latitude += latitudeChange
            longitude += longitudeChange
            points.append(GeoPoint(latitude: Double(latitude) / 1e5, longitude: Double(longitude) / 1e5))
        }
        return points
    }

    private static func nextValue(startingWith first: UInt8, from bytes: inout String.UTF8View.Iterator) -> Int? {
        var result = 0
        var shift = 0
        var byte = first
        while true {
            guard byte >= 63, shift < 32 else { return nil }
            let chunk = Int(byte) - 63
            result |= (chunk & 0x1F) << shift
            shift += 5
            if chunk < 0x20 { break }
            guard let next = bytes.next() else { return nil }
            byte = next
        }
        return (result & 1) != 0 ? ~(result >> 1) : result >> 1
    }
}
