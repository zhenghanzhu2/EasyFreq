import Foundation
import CoreLocation
import MapKit
import SwiftUI

// MARK: - 天气快照

struct WeatherSnapshot: Equatable, Codable {
    var city: String
    var temperature: Double
    var feelsLike: Double
    var humidity: Int
    var code: Int          // WMO weather code
    var isDay: Bool
    var fetchedAt: Date? = nil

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
        if let fetchedAt, abs(Date().timeIntervalSince(fetchedAt)) < 7200 {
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

    private let manager = CLLocationManager()
    private var didRequest = false
    private var isLocating = false
    private var locateTimeoutTask: Task<Void, Never>?
    private let cacheKey = "context.weather.cache"

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyThreeKilometers
        if let data = UserDefaults.standard.data(forKey: cacheKey),
           let snap = try? JSONDecoder().decode(WeatherSnapshot.self, from: data) {
            let hour = Calendar.current.component(.hour, from: Date())
            let suggestion = ContextAdvisor.suggest(weather: snap, hour: hour)
            state = .loaded(snap, suggestion)
        }
    }

    var ticketSummary: String? {
        guard manager.authorizationStatus == .authorizedWhenInUse || manager.authorizationStatus == .authorizedAlways,
              case .loaded(let snapshot, _) = state, let date = snapshot.fetchedAt,
              (0..<3600).contains(Date().timeIntervalSince(date)) else { return nil }
        return [snapshot.city, "\(Int(snapshot.temperature.rounded()))°", snapshot.description]
            .filter { !$0.isEmpty }.joined(separator: " ")
    }

    func refreshIfNeeded() {
        if ticketSummary == nil { refresh() }
    }

    private func cache(_ snap: WeatherSnapshot, _ suggestion: ContextSuggestion) {
        if let data = try? JSONEncoder().encode(snap) {
            UserDefaults.standard.set(data, forKey: cacheKey)
        }
        if let data = try? JSONEncoder().encode(suggestion) {
            UserDefaults.standard.set(data, forKey: "\(cacheKey).suggestion")
        }
    }

    func refresh() {
        guard !isLocating else { return }
        let status = manager.authorizationStatus
        switch status {
        case .authorizedWhenInUse, .authorizedAlways:
            if case .loaded = state {} else { state = .locating }
            startLocationRequest()
        case .notDetermined:
            didRequest = true
            state = .locating
            manager.requestWhenInUseAuthorization()
        case .denied, .restricted:
            isLocating = false
            locateTimeoutTask?.cancel()
            locateTimeoutTask = nil
            state = .denied
        @unknown default:
            isLocating = false
            if case .loaded = state {} else { state = .failed }
        }
    }

    private func startLocationRequest() {
        isLocating = true
        locateTimeoutTask?.cancel()
        locateTimeoutTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(12))
            guard let self, !Task.isCancelled, self.isLocating else { return }
            self.isLocating = false
            if case .loaded = self.state {} else {
                self.state = .failed
            }
        }
        manager.requestLocation()
    }

    private func fetchWeather(at location: CLLocation, requestID: UUID) {
        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        components.queryItems = [
            URLQueryItem(name: "latitude", value: String(location.coordinate.latitude)),
            URLQueryItem(name: "longitude", value: String(location.coordinate.longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,is_day"),
            URLQueryItem(name: "timezone", value: "auto")
        ]
        guard let url = components.url else {
            if case .loaded = state {} else { state = .failed }
            return
        }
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
                    if case .loaded = self.state {} else { self.state = .failed }
                }
                return
            }
            let hour = Calendar.current.component(.hour, from: Date())
            Task { @MainActor in
                guard let self, self.locationRequestID == requestID else { return }
                self.loadedRequestID = requestID
                let snap = WeatherSnapshot(
                    city: self.cityName,
                    temperature: temp,
                    feelsLike: feels,
                    humidity: humidity,
                    code: code,
                    isDay: isDay == 1,
                    fetchedAt: Date()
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

    private func resolveCityAndFetchWeather(_ location: CLLocation) {
        let requestID = UUID()
        locationRequestID = requestID
        cityName = ""
        fetchWeather(at: location, requestID: requestID)
        guard #available(iOS 26.0, *) else { return }

        Task { [weak self] in
            guard let self else { return }
            guard let request = MKReverseGeocodingRequest(location: location),
                  let mapItems = try? await request.mapItems,
                  let resolved = mapItems.first?.addressRepresentations?.cityName,
                  self.locationRequestID == requestID, !resolved.isEmpty else { return }
            self.cityName = resolved
            if self.loadedRequestID == requestID, case .loaded(var snap, let suggestion) = self.state, snap.city.isEmpty {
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
            self.isLocating = false
            self.locateTimeoutTask?.cancel()
            self.locateTimeoutTask = nil
            self.resolveCityAndFetchWeather(location)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            self.isLocating = false
            self.locateTimeoutTask?.cancel()
            self.locateTimeoutTask = nil
            if case .loaded = self.state {
                return
            }
            self.state = .failed
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            switch manager.authorizationStatus {
            case .authorizedWhenInUse, .authorizedAlways:
                if self.didRequest || self.state == .locating || self.state == .idle {
                    self.didRequest = true
                    if case .loaded = self.state {} else { self.state = .locating }
                    if !self.isLocating {
                        self.startLocationRequest()
                    }
                }
            case .denied, .restricted:
                self.isLocating = false
                self.locateTimeoutTask?.cancel()
                self.locateTimeoutTask = nil
                self.locationRequestID = UUID()
                self.state = .denied
            case .notDetermined:
                break
            @unknown default:
                break
            }
        }
    }
}

// MARK: - 此刻环境卡片（首页）

struct ContextCardView: View {
    @ObservedObject var service: WeatherService
    var onPlayCategory: (String) -> Void

    var body: some View {
        switch service.state {
        case .idle:
            cardShell {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("正在感知你所在的城市与天气…")
                        .font(.bodyFont(12))
                        .foregroundStyle(Palette.muted)
                    Spacer()
                    Button("刷新") { service.refresh() }
                        .font(.bodyFont(12, weight: .semibold))
                        .foregroundStyle(Palette.sage)
                        .buttonStyle(.plain)
                }
                .padding(.vertical, 6)
            }
        case .locating:
            cardShell {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("正在感知你所在的城市…")
                        .font(.bodyFont(12))
                        .foregroundStyle(Palette.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 6)
            }
        case .denied:
            cardShell {
                HStack(alignment: .center, spacing: 12) {
                    Image(systemName: "location.slash")
                        .font(.system(size: 20))
                        .foregroundStyle(Palette.muted)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("开启定位，让橘子感知天气")
                            .font(.bodyFont(13.5, weight: .medium))
                            .foregroundStyle(Palette.text)
                        Text("根据城市、天气和温度，为你挑刚刚好的声音。位置只在本地使用。")
                            .font(.bodyFont(11.5))
                            .lineSpacing(3)
                            .foregroundStyle(Palette.muted)
                    }
                    Spacer()
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    } label: {
                        Text("去开启")
                            .font(.bodyFont(12, weight: .semibold))
                            .foregroundStyle(Palette.background)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Palette.sage, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        case .failed:
            cardShell {
                HStack(spacing: 10) {
                    Image(systemName: "wifi.exclamationmark")
                        .foregroundStyle(Palette.muted)
                    Text("天气暂时取不到，先看看今日推荐吧")
                        .font(.bodyFont(12))
                        .foregroundStyle(Palette.muted)
                    Spacer()
                    Button("重试") { service.refresh() }
                        .font(.bodyFont(12, weight: .semibold))
                        .foregroundStyle(Palette.sage)
                        .buttonStyle(.plain)
                }
            }
        case .loaded(let weather, let suggestion):
            cardShell {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .center, spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 15, style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [Palette.peach.opacity(0.16), Palette.sage.opacity(0.10)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                            RoundedRectangle(cornerRadius: 15, style: .continuous)
                                .stroke(Palette.border, lineWidth: 0.6)
                            Image(systemName: weather.symbol)
                                .font(.system(size: 24, weight: .medium))
                                .foregroundStyle(Palette.sage)
                        }
                        .frame(width: 48, height: 48)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(weather.city.isEmpty ? "你所在的城市" : weather.city)
                                .font(.bodyFont(14, weight: .semibold))
                                .foregroundStyle(Palette.text)
                            Text("\(weather.description) · 体感 \(Int(weather.feelsLike.rounded()))°")
                                .font(.bodyFont(12))
                                .foregroundStyle(Palette.muted)
                        }
                        Spacer()
                        Text("\(Int(weather.temperature.rounded()))°")
                            .font(.display(34, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(Palette.text)
                    }

                    Rectangle().fill(Palette.border).frame(height: 1)

                    VStack(alignment: .leading, spacing: 5) {
                        Text(suggestion.headline)
                            .font(.bodyFont(14, weight: .semibold))
                            .foregroundStyle(Palette.text)
                        Text(suggestion.detail)
                            .font(.bodyFont(12))
                            .lineSpacing(3.5)
                            .foregroundStyle(Palette.text.opacity(0.72))
                    }

                    HStack(spacing: 8) {
                        Text(suggestion.phase)
                            .font(.bodyFont(11.5, weight: .medium))
                            .foregroundStyle(Palette.muted)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6.5)
                            .background(Palette.surfaceLight, in: Capsule())
                        ForEach([suggestion.primary] + suggestion.alternates, id: \.self) { cat in
                            Button {
                                onPlayCategory(cat)
                            } label: {
                                Text(ContextAdvisor.categoryTitle(cat))
                                    .font(.bodyFont(11.5, weight: cat == suggestion.primary ? .semibold : .medium))
                                    .foregroundStyle(cat == suggestion.primary ? Color.white : Palette.text.opacity(0.82))
                                    .padding(.horizontal, 12.5)
                                    .padding(.vertical, 6.5)
                                    .background(cat == suggestion.primary ? Palette.sage : Color.clear, in: Capsule())
                                    .overlay(Capsule().stroke(cat == suggestion.primary ? Color.clear : Palette.border, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                        Spacer()
                    }
                }
            }
        }
    }

    private func cardShell<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(16)
            .frame(maxWidth: .infinity)
            .paperCard(cornerRadius: 20, shadowRadius: 8)
            .padding(.top, 12)
    }
}
