import Foundation
import MapLibre
import CoreLocation
import Combine

@MainActor
final class OfflineMapManager: ObservableObject {
    static let shared = OfflineMapManager()

    @Published var regions: [OfflineRegion] = []
    private var activePacks: [String: MLNOfflinePack] = [:]
    private let customRegionsKey = "saved_custom_offline_regions_v1"
    private var observers: [NSObjectProtocol] = []

    private init() {
        loadInitialRegions()
        setupOfflineNotifications()
        syncWithMapLibreStorage()
    }

    deinit {
        for obs in observers {
            NotificationCenter.default.removeObserver(obs)
        }
    }

    var totalDownloadedMb: Int {
        let totalBytes = regions.filter { $0.status == .downloaded }.reduce(Int64(0)) { acc, r in
            acc + (r.downloadedBytes > 0 ? r.downloadedBytes : Int64(r.sizeMb) * 1024 * 1024)
        }
        return Int(totalBytes / (1024 * 1024))
    }

    var downloadedCount: Int {
        regions.filter { $0.status == .downloaded }.count
    }

    private func loadInitialRegions() {
        var list = PreconfiguredOfflineRegions.getAll()
        if let data = UserDefaults.standard.data(forKey: customRegionsKey),
           let custom = try? JSONDecoder().decode([OfflineRegion].self, from: data) {
            list.append(contentsOf: custom)
        }
        self.regions = list
    }

    private func saveCustomRegions() {
        let custom = regions.filter { $0.isCustomArea }
        if let data = try? JSONEncoder().encode(custom) {
            UserDefaults.standard.set(data, forKey: customRegionsKey)
        }
    }

    private func setupOfflineNotifications() {
        let progressObs = NotificationCenter.default.addObserver(
            forName: .MLNOfflinePackProgressChanged,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let pack = notification.object as? MLNOfflinePack else { return }
            Task { @MainActor in
                self?.handlePackProgress(pack)
            }
        }
        let errorObs = NotificationCenter.default.addObserver(
            forName: .MLNOfflinePackError,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let pack = notification.object as? MLNOfflinePack else { return }
            Task { @MainActor in
                self?.handlePackError(pack)
            }
        }
        observers = [progressObs, errorObs]
    }

    func syncWithMapLibreStorage() {
        guard let packs = MLNOfflineStorage.shared.packs else { return }
        for pack in packs {
            if let info = try? JSONSerialization.jsonObject(with: pack.context) as? [String: String],
               let regionId = info["id"] {
                activePacks[regionId] = pack
                handlePackProgress(pack)
                if pack.state == .inactive {
                    pack.resume()
                }
            }
        }
    }

    func downloadRegion(_ region: OfflineRegion) {
        guard let styleUrl = Bundle.main.url(forResource: "ktm_style_night", withExtension: "json") else { return }

        // Allow higher tile count for regional motorcycle downloads
        MLNOfflineStorage.shared.setMaximumAllowedMapboxTiles(50_000)

        let bounds = MLNCoordinateBounds(
            sw: CLLocationCoordinate2D(latitude: region.minLat, longitude: region.minLon),
            ne: CLLocationCoordinate2D(latitude: region.maxLat, longitude: region.maxLon)
        )
        let tileRegion = MLNTilePyramidOfflineRegion(
            styleURL: styleUrl,
            bounds: bounds,
            fromZoomLevel: region.minZoom,
            toZoomLevel: region.maxZoom
        )

        let contextDict = ["id": region.id, "name": region.name]
        let contextData = (try? JSONSerialization.data(withJSONObject: contextDict)) ?? Data()

        if let idx = regions.firstIndex(where: { $0.id == region.id }) {
            regions[idx].status = .downloading
            regions[idx].progressPercent = 0
        }

        MLNOfflineStorage.shared.addPack(for: tileRegion, withContext: contextData) { [weak self] pack, error in
            Task { @MainActor in
                guard let self = self else { return }
                if let error = error {
                    KTMLogCollector.shared.add("[OFFLINE] Failed to add offline pack \(region.name): \(error.localizedDescription)")
                    if let idx = self.regions.firstIndex(where: { $0.id == region.id }) {
                        self.regions[idx].status = .failed
                    }
                    return
                }
                if let pack = pack {
                    self.activePacks[region.id] = pack
                    pack.resume()
                }
            }
        }
    }

    func downloadCustomArea(name: String, center: CLLocationCoordinate2D, radiusKm: Double = 35.0) {
        let latDelta = radiusKm / 111.0
        let lonDelta = radiusKm / (111.0 * max(0.2, cos(center.latitude * .pi / 180.0)))

        let id = "custom_\(Int(Date().timeIntervalSince1970))"
        let region = OfflineRegion(
            id: id,
            name: name.isEmpty ? "Current Map Area" : name,
            type: .customArea,
            sizeMb: 18,
            minLat: max(-85.0, center.latitude - latDelta),
            maxLat: min(85.0, center.latitude + latDelta),
            minLon: max(-180.0, center.longitude - lonDelta),
            maxLon: min(180.0, center.longitude + lonDelta),
            minZoom: 7.0,
            maxZoom: 13.0,
            status: .downloading,
            isCustomArea: true
        )
        regions.insert(region, at: 0)
        saveCustomRegions()
        downloadRegion(region)
    }

    func deleteRegion(_ region: OfflineRegion) {
        if let pack = activePacks[region.id] {
            MLNOfflineStorage.shared.removePack(pack) { [weak self] _ in
                Task { @MainActor in
                    self?.activePacks.removeValue(forKey: region.id)
                }
            }
        }
        if region.isCustomArea {
            regions.removeAll { $0.id == region.id }
            saveCustomRegions()
        } else if let idx = regions.firstIndex(where: { $0.id == region.id }) {
            regions[idx].status = .notDownloaded
            regions[idx].progressPercent = 0
            regions[idx].downloadedBytes = 0
            regions[idx].completedResourceCount = 0
            regions[idx].requiredResourceCount = 0
        }
    }

    private func handlePackProgress(_ pack: MLNOfflinePack) {
        guard let info = try? JSONSerialization.jsonObject(with: pack.context) as? [String: String],
              let regionId = info["id"],
              let idx = regions.firstIndex(where: { $0.id == regionId }) else { return }

        let progress = pack.progress
        let completed = progress.countOfResourcesCompleted
        let expected = progress.countOfResourcesExpected
        let pct = expected > 0 ? Int((Double(completed) / Double(expected)) * 100.0) : 0

        regions[idx].completedResourceCount = completed
        regions[idx].requiredResourceCount = expected
        regions[idx].downloadedBytes = Int64(progress.countOfBytesCompleted)
        regions[idx].progressPercent = min(100, max(0, pct))

        if pack.state == .complete {
            regions[idx].status = .downloaded
            regions[idx].progressPercent = 100
        } else if pack.state == .active {
            regions[idx].status = .downloading
        }
    }

    private func handlePackError(_ pack: MLNOfflinePack) {
        guard let info = try? JSONSerialization.jsonObject(with: pack.context) as? [String: String],
              let regionId = info["id"],
              let idx = regions.firstIndex(where: { $0.id == regionId }) else { return }
        regions[idx].status = .failed
    }
}
