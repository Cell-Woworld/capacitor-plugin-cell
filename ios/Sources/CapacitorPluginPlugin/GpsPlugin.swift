import Foundation
import Capacitor
import CoreLocation
import CKernel

// iOS counterpart of Android GpsPlugin.java + P2PGpsManager.kt.
// Same JS interface (start/stop); location fixes are forwarded to the kernel
// as Ride.Internal.UpdateSleepProfile with hand-built protobuf bytes
// (mode=1 string, latitude=2 double, longitude=3 double, accuracy=11 double),
// mirroring P2PGpsManager.buildSleepProfileBytes.
@objc(GpsPlugin)
public class GpsPlugin: CAPPlugin, CAPBridgedPlugin, CLLocationManagerDelegate {
    public let identifier = "GpsPlugin"
    public let jsName = "GpsPlugin"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "start", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "stop",  returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "getAuthorizationStatus", returnType: CAPPluginReturnPromise),
    ]

    private var locationManager: CLLocationManager?
    private var requesters = Set<String>()
    private var isAppForeground = true
    private var lastLatitude = 0.0
    private var lastLongitude = 0.0
    private var pendingCalls: [CAPPluginCall] = []

    public override func load() {
        NotificationCenter.default.addObserver(
            self, selector: #selector(didEnterBackground),
            name: UIApplication.didEnterBackgroundNotification, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(willEnterForeground),
            name: UIApplication.willEnterForegroundNotification, object: nil)
    }

    @objc func start(_ call: CAPPluginCall) {
        // Capacitor may invoke plugins off the main thread, but
        // CLLocationManager requires a thread with a runloop.
        DispatchQueue.main.async {
            self.startOnMain(call)
        }
    }

    @objc func stop(_ call: CAPPluginCall) {
        DispatchQueue.main.async {
            self.requesters.remove("gps")
            self.lastLatitude = 0.0
            self.lastLongitude = 0.0
            if self.requesters.isEmpty {
                self.locationManager?.stopUpdatingLocation()
                self.locationManager?.delegate = nil
                self.locationManager = nil
                print("[GpsPlugin] GPS tracking stopped (no requesters)")
            }
            call.resolve()
        }
    }

    @objc func getAuthorizationStatus(_ call: CAPPluginCall) {
        let status: String
        switch CLLocationManager.authorizationStatus() {
        case .notDetermined: status = "notDetermined"
        case .restricted: status = "restricted"
        case .denied: status = "denied"
        case .authorizedWhenInUse: status = "whenInUse"
        case .authorizedAlways: status = "always"
        @unknown default: status = "unknown"
        }
        print("[GpsPlugin] getAuthorizationStatus -> \(status)")
        call.resolve(["status": status])
    }

    private func startOnMain(_ call: CAPPluginCall) {
        let status = locationManager?.authorizationStatus ?? CLLocationManager.authorizationStatus()
        switch status {
        case .authorizedAlways, .authorizedWhenInUse:
            if CLLocationManager.authorizationStatus() == .authorizedWhenInUse {
                // Ask to upgrade to Always so background updates work (Android parity).
                ensureManager().requestAlwaysAuthorization()
            }
            enableGps([call])
        case .notDetermined:
            // Ask once; every waiting call resolves in locationManagerDidChangeAuthorization.
            // Always is requested up front: iOS requires it to keep delivering
            // background updates (Android parity: ACCESS_BACKGROUND_LOCATION).
            pendingCalls.append(call)
            ensureManager().requestAlwaysAuthorization()
        default:
            call.reject("Location permission was denied by user")
        }
    }

    // MARK: - CLLocationManagerDelegate

    public func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard !pendingCalls.isEmpty else { return }
        let calls = pendingCalls
        pendingCalls.removeAll()
        switch manager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse:
            enableGps(calls)
        default:
            for call in calls {
                call.reject("Location permission was denied by user")
            }
        }
    }

    public func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        handleNewLocation(location)
    }

    public func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        print("[GpsPlugin] location error: \(error.localizedDescription)")
    }

    // MARK: - Private

    @objc private func didEnterBackground() {
        isAppForeground = false
    }

    @objc private func willEnterForeground() {
        isAppForeground = true
    }

    private func ensureManager() -> CLLocationManager {
        // Reuse the live manager; stop() nils it out so a stop/start cycle
        // still gets a fresh instance. Rebuilding here drops the delegate.
        if let existing = locationManager { return existing }
        let manager = CLLocationManager()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        // Android parity (P2PGpsManager): deliver in the background and Smart Sync
        // (>20m movement) via iOSPlugin_SendEvent straight into the kernel.
        manager.distanceFilter = 20
        manager.allowsBackgroundLocationUpdates = true
        locationManager = manager
        return manager
    }

    private func enableGps(_ calls: [CAPPluginCall]) {
        requesters.insert("gps")
        // Reset last known coordinates so restart/hot-reload always triggers initial fix
        lastLatitude = 0.0
        lastLongitude = 0.0
        let manager = ensureManager()
        print("[GpsPlugin] servicesEnabled=\(CLLocationManager.locationServicesEnabled()) status=\(manager.authorizationStatus.rawValue)")
        if let last = manager.location {
            print("[GpsPlugin] lastKnown: \(last.coordinate.latitude),\(last.coordinate.longitude) acc=\(last.horizontalAccuracy)")
            if last.coordinate.latitude != 0.0 && last.coordinate.longitude != 0.0 {
                handleNewLocation(last)
            }
        } else {
            print("[GpsPlugin] lastKnown: nil")
        }
        manager.startUpdatingLocation()
        print("[GpsPlugin] GPS tracking started")
        for call in calls { call.resolve() }
    }

    private func handleNewLocation(_ location: CLLocation) {
        let latitude = location.coordinate.latitude
        let longitude = location.coordinate.longitude

        // Defensive check: avoid sending 0.0, 0.0 (Null Island).
        if latitude == 0.0 && longitude == 0.0 { return }

        // Smart sync: only send when movement > 20m or on initial fix.
        let isInitialFix = (lastLatitude == 0.0 && lastLongitude == 0.0)
        if !isInitialFix {
            let last = CLLocation(latitude: lastLatitude, longitude: lastLongitude)
            if location.distance(from: last) <= 20.0 { return }
        }

        let payload = buildSleepProfileBytes(
            latitude: latitude, longitude: longitude, accuracy: location.horizontalAccuracy)
        payload.withUnsafeBytes { ptr in
            iOSPlugin_SendEvent(
                "Ride.Internal.UpdateSleepProfile",
                ptr.baseAddress,
                Int32(payload.count)
            )
        }
        print("[GpsPlugin] sent UpdateSleepProfile lat=\(latitude) lon=\(longitude)")
        lastLatitude = latitude
        lastLongitude = longitude
    }

    // Hand-built Ride.Internal.UpdateSleepProfile protobuf bytes (no runtime dependency).
    private func buildSleepProfileBytes(latitude: Double, longitude: Double, accuracy: Double) -> Data {
        var data = Data()

        func writeVarint(_ value: UInt64) {
            var v = value
            while true {
                if v < 0x80 {
                    data.append(UInt8(v))
                    return
                }
                data.append(UInt8(v & 0x7F | 0x80))
                v >>= 7
            }
        }

        func writeString(field: Int, _ s: String) {
            let bytes = Array(s.utf8)
            writeVarint(UInt64((field << 3) | 2))
            writeVarint(UInt64(bytes.count))
            data.append(contentsOf: bytes)
        }

        func writeDouble(field: Int, _ d: Double) {
            writeVarint(UInt64((field << 3) | 1))
            var v = d
            // iOS arm64 is little-endian, matching protobuf fixed64 layout.
            withUnsafeBytes(of: &v) { data.append(contentsOf: $0) }
        }

        writeString(field: 1, isAppForeground ? "foreground" : "hybrid")
        writeDouble(field: 2, latitude)
        writeDouble(field: 3, longitude)
        writeDouble(field: 11, accuracy)
        return data
    }
}
