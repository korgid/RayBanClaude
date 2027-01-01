import CoreLocation
import Foundation
import UIKit

/// One-time location request for “Where am I?” and “Remember where I parked”.
/// On demand only – the app never tracks the location in the background.
@MainActor
final class LocationProvider: NSObject {
    private let manager = CLLocationManager()
    /// Everyone who waits for the running request: a second one must neither end the first nor be forgotten
    private var locationWaiters: [CheckedContinuation<CLLocation, Error>] = []
    private var requestCount = 0
    private var finished = 0
    private var authorizationWaiters: [CheckedContinuation<Void, Never>] = []
    private let timeout: UInt64 = 15_000_000_000 // 15 s

    /// - Parameter coarse: a hundred metres are enough (which area the user is in) – found faster
    init(coarse: Bool = false) {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = coarse ? kCLLocationAccuracyHundredMeters : kCLLocationAccuracyNearestTenMeters
    }

    var isAllowed: Bool { [.authorizedWhenInUse, .authorizedAlways].contains(manager.authorizationStatus) }
    var isDenied: Bool { [.denied, .restricted].contains(manager.authorizationStatus) }

    /// Readable address (“5 Main Street, 10115 Berlin”) – the coordinates if there is no address
    func currentAddress() async throws -> String {
        await Self.address(for: try await current())
    }

    /// One new fix; asks for permission the first time
    func current() async throws -> CLLocation {
        if manager.authorizationStatus == .notDetermined {
            // iOS shows the question only over the app itself – behind the lock screen the wait would never end
            guard UIApplication.shared.applicationState == .active else { throw LocationError.unavailable }
        }
        if manager.authorizationStatus == .notDetermined {
            await withCheckedContinuation { continuation in
                authorizationWaiters.append(continuation)
                manager.requestWhenInUseAuthorization()
            }
        }
        guard isAllowed else { throw LocationError.denied }
        return try await fix()
    }

    private func fix() async throws -> CLLocation {
        try await withCheckedThrowingContinuation { continuation in
            locationWaiters.append(continuation)
            guard locationWaiters.count == 1 else { return }
            requestCount += 1
            let request = requestCount
            manager.requestLocation()
            Task { [weak self, timeout] in
                try? await Task.sleep(nanoseconds: timeout)
                // Only its own request – a later one has its own time limit
                guard let self, self.requestCount == request else { return }
                self.finish(.failure(LocationError.unavailable))
            }
        }
    }

    /// A position from the last minutes is good enough as the start of a route – no waiting for a new fix
    private static let recentEnough: TimeInterval = 300
    /// An older one may be from another town: without a start KakaoMap takes the iPhone's own position
    private static let stillOfUse: TimeInterval = 1800
    /// The map must not wait for the satellites
    private static let startTries = 30
    private static let startStep: UInt64 = 100_000_000

    /// Where the route starts: the last known position when it is fresh, otherwise one new fix.
    /// nil when the location is not allowed or cannot be found – the caller then goes on without it.
    func startPoint() async -> CLLocationCoordinate2D? {
        guard isAllowed else { return nil }
        if let last = manager.location, abs(last.timestamp.timeIntervalSinceNow) < Self.recentEnough { return last.coordinate }
        let before = finished
        Task { _ = try? await fix() }
        var tries = 0
        while finished == before, tries < Self.startTries {
            try? await Task.sleep(nanoseconds: Self.startStep)
            tries += 1
        }
        return manager.location.flatMap { abs($0.timestamp.timeIntervalSinceNow) < Self.stillOfUse ? $0.coordinate : nil }
    }

    private func finish(_ result: Result<CLLocation, Error>) {
        finished += 1
        let waiters = locationWaiters
        locationWaiters = []
        waiters.forEach { $0.resume(with: result) }
    }

    private static func address(for location: CLLocation) async -> String {
        let fallback = String(format: "%.5f, %.5f", location.coordinate.latitude, location.coordinate.longitude)
        guard let mark = try? await CLGeocoder().reverseGeocodeLocation(location, preferredLocale: Locale(identifier: "en_US")).first else {
            return fallback
        }
        let street = [mark.thoroughfare, mark.subThoroughfare].compactMap { $0 }.joined(separator: " ")
        let city = [mark.postalCode, mark.locality].compactMap { $0 }.joined(separator: " ")
        // Name only if it says more than the street (e.g. “Market Square Parking Garage”)
        let name = mark.name.flatMap { $0 == street || $0.isEmpty ? nil : $0 }
        let parts = [name, street.isEmpty ? nil : street, city.isEmpty ? nil : city].compactMap { $0 }
        return parts.isEmpty ? fallback : parts.joined(separator: ", ")
    }
}

extension LocationProvider: CLLocationManagerDelegate {
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        Task { @MainActor in self.finish(.success(location)) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in self.finish(.failure(LocationError.unavailable)) }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard manager.authorizationStatus != .notDetermined else { return }
        Task { @MainActor in
            let waiters = self.authorizationWaiters
            self.authorizationWaiters = []
            waiters.forEach { $0.resume() }
        }
    }
}

enum LocationError: LocalizedError {
    case denied
    case unavailable

    var errorDescription: String? {
        switch self {
        case .denied: return tr("No access to location – allow it in iOS Settings for Minja", "위치 접근 권한이 없어요 – iOS 설정에서 민자에 허용해 주세요")
        case .unavailable: return tr("Location currently unavailable – briefly unlock the iPhone or try again later", "지금은 위치를 알 수 없어요 – 아이폰을 잠깐 잠금 해제하거나 잠시 뒤 다시 시도해 주세요")
        }
    }
}
