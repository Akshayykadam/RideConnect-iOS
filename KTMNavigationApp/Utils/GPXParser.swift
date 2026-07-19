import Foundation

struct GPXPoint {
    let latitude: Double
    let longitude: Double
    let altitude: Double
    let speed: Float
    let heading: Float
    let timestamp: Date
}

class GPXParser: NSObject, XMLParserDelegate {
    private let parser: XMLParser
    private var points: [GPXPoint] = []
    
    // State variables
    private var currentElement = ""
    private var currentLat: Double?
    private var currentLon: Double?
    private var currentEle: Double = 0.0
    private var currentSpeed: Float = 0.0
    private var currentHeading: Float = 0.0
    private var currentTimeString = ""
    private var insideTrkpt = false
    
    private let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        // Support common GPX ISO8601 formatting variants
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss'Z'"
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter
    }()
    
    private let dateFormatterFallback: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSS'Z'"
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter
    }()
    
    init(data: Data) {
        self.parser = XMLParser(data: data)
        super.init()
        self.parser.delegate = self
    }
    
    func parse() -> [GPXPoint] {
        parser.parse()
        return points
    }
    
    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String : String] = [:]) {
        currentElement = elementName
        if elementName.lowercased() == "trkpt" || elementName.lowercased() == "rtept" {
            insideTrkpt = true
            if let latStr = attributeDict["lat"], let lat = Double(latStr),
               let lonStr = attributeDict["lon"], let lon = Double(lonStr) {
                currentLat = lat
                currentLon = lon
            }
            currentEle = 0.0
            currentSpeed = 0.0
            currentHeading = 0.0
            currentTimeString = ""
        }
    }
    
    func parser(_ parser: XMLParser, foundCharacters string: String) {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        
        switch currentElement.lowercased() {
        case "ele":
            if insideTrkpt, let ele = Double(trimmed) {
                currentEle = ele
            }
        case "speed":
            if insideTrkpt, let speed = Float(trimmed) {
                currentSpeed = speed
            }
        case "heading", "course":
            if insideTrkpt, let heading = Float(trimmed) {
                currentHeading = heading
            }
        case "time":
            if insideTrkpt {
                currentTimeString += trimmed
            }
        default:
            break
        }
    }
    
    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        if elementName.lowercased() == "trkpt" || elementName.lowercased() == "rtept" {
            if let lat = currentLat, let lon = currentLon {
                var timestamp = dateFormatter.date(from: currentTimeString)
                if timestamp == nil {
                    timestamp = dateFormatterFallback.date(from: currentTimeString)
                }
                let point = GPXPoint(
                    latitude: lat,
                    longitude: lon,
                    altitude: currentEle,
                    speed: currentSpeed,
                    heading: currentHeading,
                    timestamp: timestamp ?? Date()
                )
                points.append(point)
            }
            currentLat = nil
            currentLon = nil
            insideTrkpt = false
        }
    }
}
