import Foundation
import Combine
import CoreLocation
import os.log

// ─── Weather Codable Models ──────────────────────────────────────────

struct WeatherResponse: Codable {
    let weather: [WeatherDescription]
    let main: MainWeather
    let wind: Wind
}

struct WeatherDescription: Codable {
    let id: Int
    let main: String
    let description: String
    let icon: String
}

struct MainWeather: Codable {
    let temp: Double
    let feelsLike: Double
    let tempMin: Double
    let tempMax: Double
    let pressure: Int
    let humidity: Int
    
    enum CodingKeys: String, CodingKey {
        case temp
        case feelsLike = "feels_like"
        case tempMin = "temp_min"
        case tempMax = "temp_max"
        case pressure
        case humidity
    }
}

struct Wind: Codable {
    let speed: Double
    let deg: Int
}

// ─── Weather Engine ──────────────────────────────────────────────────

final class WeatherEngine: ObservableObject {
    static let shared = WeatherEngine()
    
    @Published var currentWeatherTemp: Int?
    
    private let apiKey = "62113fc44c153dda17030dc59f832bd5" // Same key as Android app
    private let pollInterval: TimeInterval = 30 * 60 // 30 minutes
    
    private var timer: Timer?
    private var cancellables = Set<AnyCancellable>()
    private let logger = Logger(subsystem: "com.ktmnav.ios", category: "WeatherEngine")
    
    private init() {
        // Poll weather when location changes significantly
        DeviceSensorProvider.shared.$location
            .compactMap { $0 }
            .throttle(for: .seconds(pollInterval), scheduler: RunLoop.main, latest: true)
            .sink { [weak self] location in
                self?.fetchWeather(lat: location.coordinate.latitude, lon: location.coordinate.longitude)
            }
            .store(in: &cancellables)
    }
    
    private func fetchWeather(lat: Double, lon: Double) {
        let urlStr = "https://api.openweathermap.org/data/2.5/weather?lat=\(lat)&lon=\(lon)&appid=\(apiKey)&units=metric"
        guard let url = URL(string: urlStr) else { return }
        
        logger.info("Fetching weather for lat=\(lat), lon=\(lon)")
        
        URLSession.shared.dataTaskPublisher(for: url)
            .map { $0.data }
            .decode(type: WeatherResponse.self, decoder: JSONDecoder())
            .receive(on: RunLoop.main)
            .sink(receiveCompletion: { [weak self] completion in
                if case .failure(let error) = completion {
                    self?.logger.error("Failed to fetch weather: \(error.localizedDescription)")
                }
            }, receiveValue: { [weak self] response in
                self?.processWeatherResponse(response)
            })
            .store(in: &cancellables)
    }
    
    private func processWeatherResponse(_ response: WeatherResponse) {
        guard let weather = response.weather.first else { return }
        let temp = Int(round(response.main.temp))
        
        currentWeatherTemp = temp
        
        let weatherLabel: String
        switch weather.id {
        case 200...232: weatherLabel = "Thunderstorm"
        case 300...321: weatherLabel = "Drizzle"
        case 500...531: weatherLabel = "Rain"
        case 600...622: weatherLabel = "Snow"
        case 701...781: weatherLabel = "Fog"
        case 800: weatherLabel = "Clear"
        case 801...804: weatherLabel = "Clouds"
        default: weatherLabel = "Weather"
        }
        
        let capitalizedDesc = weather.description.prefix(1).uppercased() + weather.description.dropFirst()
        let alertString = "\(weatherLabel) \(temp)C - \(capitalizedDesc)"
        
        logger.info("Weather update: \(alertString)")
        
        // Flash weather warning on the TFT turn-extra-info characteristic
        NavigationEngine.shared.flashTurnExtraInfo(alertString)
    }
}
