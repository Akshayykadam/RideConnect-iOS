import Foundation
import CoreLocation

@main
struct TestRunner {
    static func main() async {
        print("==================================================")
        print("STARTING GOOGLE MAPS URL PARSER TEST SUITE (iOS)")
        print("==================================================")
        
        let testCases: [(url: String, desc: String)] = [
            ("https://maps.app.goo.gl/Bmj8D5uPus7mrArc7?g_st=ic", "The Sky Kitchen - Short Link (Address + Proximity Bias)"),
            ("https://maps.app.goo.gl/HzXGCzfjrV5RDSFP9?g_st=ic", "Katakirr Misal - Short Link (Address + Proximity Bias)"),
            ("https://maps.app.goo.gl/CY72PLVUB4u7xtEK9?g_st=ic", "Sinhagad Fort - Short Link (Address + Proximity Bias)"),
            ("https://maps.app.goo.gl/z5wVEYwkgPU1fE1g6", "Wildernest HillTop Resort - Direct Pin Coordinate"),
            ("https://maps.app.goo.gl/3oYpGRVkoZpk8q4MA?g_st=ic", "Wildernest - Survey No Address Cleaner"),
            ("https://maps.app.goo.gl/8ih4MvASAX2fPKKh9?g_st=ic", "One 8 Lodge - Short Plus Code Recovery"),
            ("https://maps.app.goo.gl/d7b2Br2zwawrfDrC7?g_st=ic", "Sinhagad Bliss Resort - Gat No Address Cleaner"),
            ("https://maps.app.goo.gl/U5fzMU7rBb8c4ojP7?g_st=ic", "Teak Trail Farmhouse - Milkat No Address Cleaner"),
            ("18°31'13.5\"N 73°51'24.3\"E", "Offline DMS (Degrees Minutes Seconds)"),
            ("8FW4V75V+85", "Offline Global Full Plus Code"),
            ("geo:18.5204,73.8567?q=18.5204,73.8567(Pune)", "Offline Geo URI Direct Pin"),
            ("18.52043, 73.85674", "Offline Raw Decimal Degrees")
        ]
        
        var passed = 0
        let total = testCases.count
        
        for (index, test) in testCases.enumerated() {
            print("\n[\(index + 1)/\(total)] Testing: \(test.desc)")
            print("  Input: \(test.url)")
            let result = await GoogleMapsUrlParser.parseSharedText(test.url)
            switch result {
            case .location(let lat, let lon, let title):
                print("  SUCCESS: Resolved to Exact Location -> \(lat), \(lon)")
                print("  Title: \"\(title)\"")
                passed += 1
            case .searchQuery(let query, let biasLocation):
                print("  SUCCESS: Resolved to Search Query -> \"\(query)\"")
                if let bias = biasLocation {
                    print("  Proximity Bias: \(bias.latitude), \(bias.longitude)")
                }
                passed += 1
            case .notFound:
                print("  FAILED: Returned .notFound")
            }
        }
        
        print("\n==================================================")
        print("RESULTS: \(passed)/\(total) TESTS PASSED (\(Int(Double(passed)/Double(total)*100))%)")
        print("==================================================")
    }
}
