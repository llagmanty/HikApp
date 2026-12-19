import Foundation
import HealthKit

@MainActor
final class HealthKitManager: NSObject, ObservableObject {
    private let store = HKHealthStore()
    private var heartRateQuery: HKAnchoredObjectQuery?
    private var energyQuery: HKAnchoredObjectQuery?

    @Published var currentHeartRate: Double?
    @Published var heartRateSamples: [(date: Date, bpm: Double)] = []
    @Published var activeCalories: Double = 0
    @Published var isAvailable: Bool = false
    @Published var isAuthorized: Bool = false

    private let heartRateType = HKQuantityType(.heartRate)
    private let activeEnergyType = HKQuantityType(.activeEnergyBurned)
    nonisolated private static let heartRateUnit = HKUnit.count().unitDivided(by: .minute())
    nonisolated private static let energyUnit = HKUnit.kilocalorie()

    override init() {
        super.init()
        isAvailable = HKHealthStore.isHealthDataAvailable()
    }

    var readTypes: Set<HKObjectType> {
        [heartRateType, activeEnergyType]
    }

    func requestAuthorization() async -> Bool {
        guard isAvailable else { return false }
        do {
            try await store.requestAuthorization(toShare: [], read: readTypes)
            isAuthorized = true
            return true
        } catch {
            return false
        }
    }

    func startObserving(from startDate: Date) {
        startHeartRateQuery(from: startDate)
        startEnergyQuery(from: startDate)
    }

    func stopObserving() {
        if let q = heartRateQuery { store.stop(q) }
        if let q = energyQuery { store.stop(q) }
        heartRateQuery = nil
        energyQuery = nil
    }

    func reset() {
        stopObserving()
        currentHeartRate = nil
        heartRateSamples = []
        activeCalories = 0
    }

    // MARK: - Heart Rate

    private func startHeartRateQuery(from startDate: Date) {
        let predicate = HKQuery.predicateForSamples(withStart: startDate, end: nil)
        let query = HKAnchoredObjectQuery(
            type: heartRateType,
            predicate: predicate,
            anchor: nil,
            limit: HKObjectQueryNoLimit
        ) { @Sendable [weak self] _, samples, _, _, _ in
            let entries = Self.heartRateEntries(from: samples)
            Task { @MainActor in self?.addHeartRate(entries) }
        }
        query.updateHandler = { @Sendable [weak self] _, samples, _, _, _ in
            let entries = Self.heartRateEntries(from: samples)
            Task { @MainActor in self?.addHeartRate(entries) }
        }
        store.execute(query)
        heartRateQuery = query
    }

    /// Runs on HealthKit's queue: turns samples into plain values that can cross to the main actor.
    nonisolated private static func heartRateEntries(from samples: [HKSample]?) -> [(date: Date, bpm: Double)] {
        (samples as? [HKQuantitySample] ?? []).map { sample in
            (date: sample.startDate, bpm: sample.quantity.doubleValue(for: heartRateUnit))
        }
    }

    private func addHeartRate(_ entries: [(date: Date, bpm: Double)]) {
        guard !entries.isEmpty else { return }
        heartRateSamples.append(contentsOf: entries)
        if let bpm = entries.last?.bpm { currentHeartRate = bpm }
    }

    // MARK: - Active Energy

    private func startEnergyQuery(from startDate: Date) {
        let predicate = HKQuery.predicateForSamples(withStart: startDate, end: nil)
        let query = HKAnchoredObjectQuery(
            type: activeEnergyType,
            predicate: predicate,
            anchor: nil,
            limit: HKObjectQueryNoLimit
        ) { @Sendable [weak self] _, samples, _, _, _ in
            let total = Self.energyTotal(of: samples)
            Task { @MainActor in self?.addEnergy(total) }
        }
        query.updateHandler = { @Sendable [weak self] _, samples, _, _, _ in
            let total = Self.energyTotal(of: samples)
            Task { @MainActor in self?.addEnergy(total) }
        }
        store.execute(query)
        energyQuery = query
    }

    nonisolated private static func energyTotal(of samples: [HKSample]?) -> Double {
        (samples as? [HKQuantitySample] ?? []).reduce(0.0) { $0 + $1.quantity.doubleValue(for: energyUnit) }
    }

    private func addEnergy(_ total: Double) {
        guard total > 0 else { return }
        activeCalories += total
    }

    // MARK: - Summary stats

    var averageHeartRate: Double? {
        guard !heartRateSamples.isEmpty else { return nil }
        return heartRateSamples.map(\.bpm).reduce(0, +) / Double(heartRateSamples.count)
    }

    var maxHeartRate: Double? {
        heartRateSamples.map(\.bpm).max()
    }

    var minHeartRate: Double? {
        heartRateSamples.map(\.bpm).min()
    }
}
