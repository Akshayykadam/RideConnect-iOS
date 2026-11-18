import SwiftUI
import WidgetKit

struct BikeStatusEntry: TimelineEntry {
    let date: Date
    let bikeName: String
    let parkedDistanceText: String
    let parkedAddress: String
    let isConnected: Bool
}

struct BikeStatusProvider: TimelineProvider {
    func placeholder(in context: Context) -> BikeStatusEntry {
        BikeStatusEntry(
            date: Date(),
            bikeName: "KTM DUKE 390",
            parkedDistanceText: "350 m away",
            parkedAddress: "Main Street, Corner",
            isConnected: true
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (BikeStatusEntry) -> Void) {
        let entry = currentEntry()
        completion(entry)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<BikeStatusEntry>) -> Void) {
        let entry = currentEntry()
        let nextUpdate = Calendar.current.date(byAdding: .minute, value: 15, to: Date()) ?? Date()
        let timeline = Timeline(entries: [entry], policy: .after(nextUpdate))
        completion(timeline)
    }
    
    private func currentEntry() -> BikeStatusEntry {
        let bike = UserDefaults.standard.string(forKey: "ktm_selected_bike") ?? "KTM DUKE 390"
        let address = UserDefaults.standard.string(forKey: "parked_address") ?? "Ready to Ride"
        let dist = UserDefaults.standard.string(forKey: "parked_distance_str") ?? "Parked nearby"
        let connected = UserDefaults.standard.bool(forKey: "bike_is_connected")
        
        return BikeStatusEntry(
            date: Date(),
            bikeName: bike.replacingOccurrences(of: "_", with: " "),
            parkedDistanceText: dist,
            parkedAddress: address,
            isConnected: connected
        )
    }
}

/// Home Screen & Lock Screen widget displaying motorcycle status and parked location.
struct KTMBikeStatusWidget: Widget {
    let kind: String = "KTMBikeStatusWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: BikeStatusProvider()) { entry in
            BikeStatusWidgetView(entry: entry)
                .containerBackground(Color(red: 0.08, green: 0.09, blue: 0.11), for: .widget)
        }
        .configurationDisplayName("KTM Bike Status")
        .description("Quick glance at your motorcycle's status, connection, and parked location.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}

struct BikeStatusWidgetView: View {
    @Environment(\.widgetFamily) var family
    let entry: BikeStatusEntry

    var body: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 1) {
                    Image(systemName: "motorcycle.fill")
                        .font(.system(size: 14, weight: .bold))
                    Text("KTM")
                        .font(.system(size: 9, weight: .black))
                }
            }
            
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Image(systemName: "motorcycle.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(Color(red: 1.0, green: 0.4, blue: 0.0))
                    Text(entry.bikeName)
                        .font(.system(size: 11, weight: .bold))
                        .lineLimit(1)
                }
                Text(entry.parkedAddress)
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                Text(entry.parkedDistanceText)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundColor(Color(red: 1.0, green: 0.4, blue: 0.0))
            }
            
        case .systemSmall:
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    ZStack {
                        Circle()
                            .fill(Color(red: 1.0, green: 0.4, blue: 0.0))
                            .frame(width: 28, height: 28)
                        Image(systemName: "motorcycle.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.black)
                    }
                    Spacer()
                    Circle()
                        .fill(entry.isConnected ? Color.green : Color.orange)
                        .frame(width: 8, height: 8)
                }
                
                Spacer()
                
                Text(entry.bikeName)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text("PARKED LOCATION")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundColor(Color(red: 1.0, green: 0.4, blue: 0.0))
                    Text(entry.parkedDistanceText)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.white.opacity(0.8))
                }
            }
            .padding(4)
            
        case .systemMedium:
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Image(systemName: "motorcycle.fill")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(Color(red: 1.0, green: 0.4, blue: 0.0))
                        Text(entry.bikeName)
                            .font(.system(size: 15, weight: .black))
                            .foregroundColor(.white)
                    }
                    
                    Text("READY TO RACE")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(Color(red: 1.0, green: 0.4, blue: 0.0))
                        .tracking(1.0)
                    
                    Spacer()
                    
                    VStack(alignment: .leading, spacing: 2) {
                        Text("LAST PARKED")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(.white.opacity(0.5))
                        Text(entry.parkedAddress)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.white.opacity(0.9))
                            .lineLimit(1)
                        Text(entry.parkedDistanceText)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(Color(red: 1.0, green: 0.4, blue: 0.0))
                    }
                }
                
                Spacer()
                
                VStack(spacing: 8) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10)
                            .fill(Color(red: 1.0, green: 0.4, blue: 0.0).opacity(0.15))
                            .frame(width: 52, height: 52)
                        Image(systemName: entry.isConnected ? "link" : "location.fill")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundColor(Color(red: 1.0, green: 0.4, blue: 0.0))
                    }
                    Text(entry.isConnected ? "Connected" : "Parked")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.white.opacity(0.8))
                }
            }
            .padding(4)
            
        default:
            EmptyView()
        }
    }
}
