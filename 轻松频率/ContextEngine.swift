import Foundation
import CoreLocation
import MapKit
import Combine

// MARK: - 天气快照

struct WeatherSnapshot: Equatable, Codable {
    var city: String
    var temperature: Double
    var feelsLike: Double
    var humidity: Int
    var code: Int          // WMO weather code
    var isDay: Bool
    var fetchedAt: Date? = nil
    var windSpeed: Double? = nil

    /// 晴 / 多云 / 阴 / 雾 / 毛毛雨 / 雨 / 雪 / 雷暴
    var description: String {
        switch code {
        case 0: return "晴天"
        case 1: return "大部晴朗"
        case 2: return "多云"
        case 3: return "阴天"
        case 45, 48: return "雾"
        case 51...55: return "毛毛雨"
        case 56, 57: return "冻毛毛雨"
        case 61...67: return "雨天"
        case 71...77, 85, 86: return "雪天"
        case 80...82: return "阵雨"
        case 95: return "雷暴"
        case 96, 99: return "雷暴冰雹"
        default: return "多云"
        }
    }

    /// 结合本机昼夜校准图标（避免隔夜缓存或跨时区定位导致白天出现月亮）
    var effectiveIsDay: Bool {
        let hour = Calendar.current.component(.hour, from: Date())
        let localDay = (6..<19).contains(hour)
        if let fetchedAt, (0..<7200).contains(Date().timeIntervalSince(fetchedAt)) {
            if (8...17).contains(hour) { return true }
            if hour >= 22 || hour <= 4 { return false }
            return isDay
        }
        return localDay
    }

    var symbol: String {
        switch code {
        case 0: return effectiveIsDay ? "sun.max.fill" : "moon.stars.fill"
        case 1: return effectiveIsDay ? "cloud.sun.fill" : "cloud.moon.fill"
        case 2: return effectiveIsDay ? "cloud.sun.fill" : "cloud.moon.fill"
        case 3: return "cloud.fill"
        case 45, 48: return "cloud.fog.fill"
        case 51...57: return "cloud.drizzle.fill"
        case 61...67: return "cloud.rain.fill"
        case 71...77, 85, 86: return "snowflake"
        case 80...82: return "cloud.heavyrain.fill"
        case 95...99: return "cloud.bolt.rain.fill"
        default: return "cloud.fill"
        }
    }

    var isRainy: Bool { (51...67).contains(code) || (80...82).contains(code) || (95...99).contains(code) }
    var isSnowy: Bool { (71...77).contains(code) || (85...86).contains(code) }
}

// MARK: - 此刻建议

struct ContextSuggestion: Equatable, Codable {
    var phase: String        // 清晨 / 上午 / 午后 / 傍晚 / 夜晚
    var headline: String     // 一句话，例如「窗外在下雨」
    var detail: String       // 推荐理由
    var primary: String      // 主推荐板块 id，例如 "04 雨声"
    var alternates: [String] // 备选板块 id
}

enum ContextAdvisor {
    static func suggest(weather: WeatherSnapshot, hour: Int) -> ContextSuggestion {
        let phase: String
        switch hour {
        case 6..<10: phase = "清晨"
        case 10..<14: phase = "上午"
        case 14..<18: phase = "午后"
        case 18..<23: phase = "傍晚"
        default: phase = "夜晚"
        }

        if weather.isRainy {
            return ContextSuggestion(
                phase: phase,
                headline: "窗外在下雨",
                detail: "雨声是最温柔的遮盖，盖住城市的噪音，适合专注，也适合慢慢入睡。",
                primary: "04 雨声",
                alternates: hour >= 21 || hour < 6 ? ["01 睡眠", "03 深度放松"] : ["02 专注", "03 深度放松"]
            )
        }
        if weather.isSnowy {
            return ContextSuggestion(
                phase: phase,
                headline: "下雪了，世界安静了一点",
                detail: "雪天适合把节奏放慢，裹一条看不见的毯子。",
                primary: "03 深度放松",
                alternates: ["04 雨声", "01 睡眠"]
            )
        }
        if weather.code == 45 || weather.code == 48 {
            return ContextSuggestion(
                phase: phase,
                headline: "雾蒙蒙的一天",
                detail: "视线放短一点，呼吸放长一点，雾天适合轻轻地专注。",
                primary: "02 专注",
                alternates: ["03 深度放松", "04 雨声"]
            )
        }
        if weather.code == 3 {
            return ContextSuggestion(
                phase: phase,
                headline: "云层很厚，光很软",
                detail: "没有刺眼的阳光，正是沉下心来做点事的好时候。",
                primary: hour >= 21 || hour < 6 ? "01 睡眠" : "02 专注",
                alternates: ["03 深度放松", "04 雨声"]
            )
        }
        switch phase {
        case "清晨":
            return ContextSuggestion(
                phase: phase,
                headline: "清晨的空气很轻",
                detail: weather.temperature <= 8 ? "有点凉，用温和的声音把身体叫醒。" : "用一段清醒的声音，轻轻启动这一天。",
                primary: "02 专注",
                alternates: ["03 深度放松", "04 雨声"]
            )
        case "上午":
            return ContextSuggestion(
                phase: phase,
                headline: weather.temperature >= 30 ? "日头开始变烈" : "天清气朗",
                detail: weather.temperature >= 30 ? "躲进一段清凉的声音里，别和太阳硬碰硬。" : "头脑最清醒的时段，适合完成最难的那件事。",
                primary: "02 专注",
                alternates: ["03 深度放松", "04 雨声"]
            )
        case "午后":
            if weather.temperature >= 32 {
                return ContextSuggestion(
                    phase: phase,
                    headline: "酷热午后，人容易蔫",
                    detail: "午后能量在走低，让清凉的声音帮你稳住节奏。",
                    primary: "03 深度放松",
                    alternates: ["04 雨声", "02 专注"]
                )
            }
            return ContextSuggestion(
                phase: phase,
                headline: "下午的能量峰值",
                detail: "趁清醒还在，配一段能提高生产力的声景。",
                primary: "02 专注",
                alternates: ["03 深度放松", "04 雨声"]
            )
        case "傍晚":
            return ContextSuggestion(
                phase: phase,
                headline: "日落时分，松一松",
                detail: "白天的事可以放下了，用声音给夜晚一个缓冲。",
                primary: "03 深度放松",
                alternates: ["01 睡眠", "04 雨声"]
            )
        default:
            return ContextSuggestion(
                phase: phase,
                headline: "夜深了，该慢慢放下了",
                detail: "不必马上睡着，先让呼吸跟着声音慢下来。",
                primary: "01 睡眠",
                alternates: ["04 雨声", "03 深度放松"]
            )
        }
    }

    static func categoryTitle(_ id: String) -> String {
        switch id {
        case "01 睡眠": return "睡眠"
        case "02 专注": return "专注"
        case "03 深度放松": return "放松"
        case "04 雨声": return "自然声音"
        default: return "更多声音"
        }
    }
}

// MARK: - 天气服务（定位 + Open-Meteo，无需密钥）

@MainActor
final class WeatherService: NSObject, ObservableObject {
    enum State: Equatable {
        case idle
        case locating
        case loaded(WeatherSnapshot, ContextSuggestion)
        case denied
        case failed
    }

    @Published private(set) var state: State = .idle
    @Published private(set) var isRefreshing = false

    private let manager = CLLocationManager()
    private var didRequest = false
    private var isLocating = false
    private var locateTimeoutTask: Task<Void, Never>?
    private var lastFailureAt: Date?
    private let failureCooldown: TimeInterval = 300
    private let cacheKey = "context.weather.cache"

    private var isInFailureCooldown: Bool {
        lastFailureAt.map { Date().timeIntervalSince($0) < failureCooldown } ?? false
    }

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyThreeKilometers
        let status = manager.authorizationStatus
        if status == .denied || status == .restricted {
            clearCachedWeather()
            state = .denied
            return
        }
        if let data = UserDefaults.standard.data(forKey: cacheKey),
           let snap = try? JSONDecoder().decode(WeatherSnapshot.self, from: data),
           isSnapshotValid(snap) {
            let hour = Calendar.current.component(.hour, from: Date())
            let suggestion = ContextAdvisor.suggest(weather: snap, hour: hour)
            state = .loaded(snap, suggestion)
        }
    }

    private func isSnapshotValid(_ snap: WeatherSnapshot) -> Bool {
        guard let fetchedAt = snap.fetchedAt else { return false }
        return (0..<(3 * 3600)).contains(Date().timeIntervalSince(fetchedAt))
    }

    private func clearCachedWeather() {
        UserDefaults.standard.removeObject(forKey: cacheKey)
        UserDefaults.standard.removeObject(forKey: "\(cacheKey).suggestion")
    }

    var isCacheStale: Bool {
        guard case .loaded(let snapshot, _) = state, let date = snapshot.fetchedAt else {
            return true
        }
        return Date().timeIntervalSince(date) >= 1800
    }

    var ticketSummary: String? {
        guard manager.authorizationStatus == .authorizedWhenInUse || manager.authorizationStatus == .authorizedAlways,
              case .loaded(let snapshot, _) = state, let date = snapshot.fetchedAt,
              (0..<3600).contains(Date().timeIntervalSince(date)) else { return nil }
        return [snapshot.city, "\(Int(snapshot.temperature.rounded()))°", snapshot.description]
            .filter { !$0.isEmpty }.joined(separator: " ")
    }

    func refreshIfNeeded() {
        refresh(userInitiated: false)
    }

    private func cache(_ snap: WeatherSnapshot, _ suggestion: ContextSuggestion) {
        if let data = try? JSONEncoder().encode(snap) {
            UserDefaults.standard.set(data, forKey: cacheKey)
        }
        if let data = try? JSONEncoder().encode(suggestion) {
            UserDefaults.standard.set(data, forKey: "\(cacheKey).suggestion")
        }
    }

    func refresh(userInitiated: Bool = false) {
        guard !isLocating && !isRefreshing else { return }
        if !userInitiated {
            if case .loaded(let snap, _) = state, isSnapshotValid(snap), !isCacheStale {
                return
            }
            if isInFailureCooldown {
                return
            }
        } else {
            lastFailureAt = nil
        }
        let status = manager.authorizationStatus
        switch status {
        case .authorizedWhenInUse, .authorizedAlways:
            if case .loaded(let snap, _) = state, isSnapshotValid(snap) {} else { state = .locating }
            startLocationRequest()
        case .notDetermined:
            guard userInitiated else { return }
            didRequest = true
            isRefreshing = true
            if case .loaded(let snap, _) = state, isSnapshotValid(snap) {} else { state = .locating }
            locateTimeoutTask?.cancel()
            locateTimeoutTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(15))
                guard let self, !Task.isCancelled else { return }
                if self.manager.authorizationStatus == .notDetermined && !self.isLocating {
                    self.isRefreshing = false
                    self.lastFailureAt = Date()
                    if case .loaded(let snap, _) = self.state, self.isSnapshotValid(snap) {} else {
                        self.state = .failed
                    }
                }
            }
            manager.requestWhenInUseAuthorization()
        case .denied, .restricted:
            isLocating = false
            isRefreshing = false
            locateTimeoutTask?.cancel()
            locateTimeoutTask = nil
            lastFailureAt = nil
            clearCachedWeather()
            state = .denied
        @unknown default:
            isLocating = false
            isRefreshing = false
            if case .loaded(let snap, _) = state, isSnapshotValid(snap) {} else { state = .failed }
        }
    }

    private func startLocationRequest() {
        locationRequestID = UUID()
        isLocating = true
        isRefreshing = true
        locateTimeoutTask?.cancel()
        locateTimeoutTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(12))
            guard let self, !Task.isCancelled, self.isLocating else { return }
            self.isLocating = false
            self.isRefreshing = false
            self.lastFailureAt = Date()
            if case .loaded(let snap, _) = self.state, self.isSnapshotValid(snap) {} else {
                self.state = .failed
            }
        }
        manager.requestLocation()
    }

    private func fetchWeather(at location: CLLocation, requestID: UUID, fallbackCity: String) {
        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        components.queryItems = [
            URLQueryItem(name: "latitude", value: String(location.coordinate.latitude)),
            URLQueryItem(name: "longitude", value: String(location.coordinate.longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,is_day,wind_speed_10m"),
            URLQueryItem(name: "timezone", value: "auto")
        ]
        guard let url = components.url else {
            isRefreshing = false
            lastFailureAt = Date()
            if case .loaded(let snap, _) = state, isSnapshotValid(snap) {} else { state = .failed }
            return
        }
        isRefreshing = true
        URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            guard let data, let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let current = json["current"] as? [String: Any],
                  let temp = current["temperature_2m"] as? Double,
                  let feels = current["apparent_temperature"] as? Double,
                  let humidity = current["relative_humidity_2m"] as? Int,
                  let code = current["weather_code"] as? Int,
                  let isDay = current["is_day"] as? Int else {
                Task { @MainActor in
                    guard let self, self.locationRequestID == requestID else { return }
                    self.isRefreshing = false
                    self.lastFailureAt = Date()
                    if case .loaded(let snap, _) = self.state, self.isSnapshotValid(snap) {} else { self.state = .failed }
                }
                return
            }
            let hour = Calendar.current.component(.hour, from: Date())
            Task { @MainActor in
                guard let self, self.locationRequestID == requestID else { return }
                self.loadedRequestID = requestID
                self.isRefreshing = false
                self.lastFailureAt = nil
                let city = !self.cityName.isEmpty && self.cityResolvedRequestID == requestID
                    ? self.cityName
                    : fallbackCity
                let snap = WeatherSnapshot(
                    city: city,
                    temperature: temp,
                    feelsLike: feels,
                    humidity: humidity,
                    code: code,
                    isDay: isDay == 1,
                    fetchedAt: Date(),
                    windSpeed: current["wind_speed_10m"] as? Double
                )
                let suggestion = ContextAdvisor.suggest(weather: snap, hour: hour)
                self.cache(snap, suggestion)
                self.state = .loaded(snap, suggestion)
            }
        }.resume()
    }

    private var cityName = ""
    private var locationRequestID = UUID()
    private var loadedRequestID: UUID?
    private var cityResolvedRequestID: UUID?

    private func resolveCityAndFetchWeather(_ location: CLLocation) {
        let requestID = UUID()
        locationRequestID = requestID
        let fallbackCity: String = {
            if !cityName.isEmpty { return cityName }
            if case .loaded(let snap, _) = state { return snap.city }
            return ""
        }()
        fetchWeather(at: location, requestID: requestID, fallbackCity: fallbackCity)
        guard #available(iOS 26.0, *) else { return }

        Task { [weak self] in
            guard let self else { return }
            guard let request = MKReverseGeocodingRequest(location: location),
                  let mapItems = try? await request.mapItems,
                  let resolved = mapItems.first?.addressRepresentations?.cityName,
                  self.locationRequestID == requestID, !resolved.isEmpty else { return }
            self.cityName = resolved
            self.cityResolvedRequestID = requestID
            if self.loadedRequestID == requestID, case .loaded(var snap, let suggestion) = self.state, snap.city != resolved {
                snap.city = resolved
                self.cache(snap, suggestion)
                self.state = .loaded(snap, suggestion)
            }
        }
    }
}

extension WeatherService: CLLocationManagerDelegate {
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        Task { @MainActor in
            guard self.isLocating else { return }
            self.isLocating = false
            self.locateTimeoutTask?.cancel()
            self.locateTimeoutTask = nil
            self.resolveCityAndFetchWeather(location)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            self.isLocating = false
            self.isRefreshing = false
            self.lastFailureAt = Date()
            self.locateTimeoutTask?.cancel()
            self.locateTimeoutTask = nil
            if case .loaded(let snap, _) = self.state, self.isSnapshotValid(snap) {
                return
            }
            self.state = .failed
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            switch manager.authorizationStatus {
            case .authorizedWhenInUse, .authorizedAlways:
                guard !self.isLocating, !self.isRefreshing, !self.isInFailureCooldown else { return }
                if self.didRequest || self.state == .locating || self.state == .idle {
                    self.didRequest = true
                    if case .loaded(let snap, _) = self.state, self.isSnapshotValid(snap) {} else { self.state = .locating }
                    self.startLocationRequest()
                }
            case .denied, .restricted:
                self.isLocating = false
                self.isRefreshing = false
                self.locateTimeoutTask?.cancel()
                self.locateTimeoutTask = nil
                self.lastFailureAt = nil
                self.locationRequestID = UUID()
                self.clearCachedWeather()
                self.state = .denied
            case .notDetermined:
                break
            @unknown default:
                break
            }
        }
    }
}
