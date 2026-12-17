@preconcurrency import CoreLocation
import Foundation

/// PlacesCoordinate 是一个 WGS-84 坐标（度），「我的位置」就用它。
public struct PlacesCoordinate: Hashable, Sendable {
    public let latitude: Double
    public let longitude: Double

    public init(latitude: Double, longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }
}

/// PlacesLocationError 说明定位为什么没成：用户没允许（或被家长控制限制），或系统暂时定不出来。
public enum PlacesLocationError: Error, Equatable, Sendable {
    case denied
    case unavailable
}

/// PlacesLocator 取「我现在在哪」：真机上是系统定位（`SystemPlacesLocator`），夹具模式与单元测试里是写死的值。
/// 做成一个带闭包的值，而不是协议，是因为它要经环境传进页面，闭包最省事。
public struct PlacesLocator: Sendable {
    public let locate: @MainActor @Sendable () async throws -> PlacesCoordinate

    public init(locate: @escaping @MainActor @Sendable () async throws -> PlacesCoordinate) {
        self.locate = locate
    }

    /// system 是真机上用的系统定位。定位器要一直活着（它在等系统的回调），所以由持有这个值的页面保管。
    @MainActor
    static func system() -> PlacesLocator {
        let locator = SystemPlacesLocator()
        return PlacesLocator { try await locator.locate() }
    }

    /// fixed 永远回同一个位置。
    public static func fixed(_ coordinate: PlacesCoordinate) -> PlacesLocator {
        PlacesLocator { coordinate }
    }

    /// failing 永远定位失败。
    public static func failing(_ error: PlacesLocationError) -> PlacesLocator {
        PlacesLocator { throw error }
    }
}

/// SystemPlacesLocator 用 CoreLocation 取一次位置：第一次会弹系统的定位授权，之后直接取。
/// 只在用户点「定位」的那一刻用，用「使用期间」的权限，不后台定位。
@MainActor
final class SystemPlacesLocator: NSObject {
    private let manager = CLLocationManager()
    private var waiter: CheckedContinuation<PlacesCoordinate, any Error>?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    /// locate 取一次位置；用户拒绝了定位抛 `denied`，系统定不出来抛 `unavailable`。
    /// 同一时刻只有一次在等：调用方（`PlacesModel.locate`）按「正在定位」挡住了重复的点击。
    func locate() async throws -> PlacesCoordinate {
        switch manager.authorizationStatus {
        case .denied, .restricted: throw PlacesLocationError.denied
        default: break
        }
        return try await withCheckedThrowingContinuation { continuation in
            waiter = continuation
            if manager.authorizationStatus == .notDetermined {
                manager.requestWhenInUseAuthorization()
            } else {
                manager.requestLocation()
            }
        }
    }

    /// finish 把结果交给正在等的那一次；没有人在等（授权状态的回调在设置代理时也会来一次）就什么也不做。
    private func finish(_ result: Result<PlacesCoordinate, any Error>) {
        guard let waiter else { return }
        self.waiter = nil
        waiter.resume(with: result)
    }
}

extension SystemPlacesLocator: @preconcurrency CLLocationManagerDelegate {
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard waiter != nil else { return }
        switch manager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse: manager.requestLocation()
        case .denied, .restricted: finish(.failure(PlacesLocationError.denied))
        case .notDetermined: break
        @unknown default: break
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let last = locations.last else { return }
        finish(.success(PlacesCoordinate(latitude: last.coordinate.latitude, longitude: last.coordinate.longitude)))
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {
        finish(.failure(PlacesLocationError.unavailable))
    }
}
