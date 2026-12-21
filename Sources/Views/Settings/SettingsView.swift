import SwiftData
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var healthKitManager: HealthKitManager
    @EnvironmentObject private var weatherManager: WeatherManager
    @Environment(SessionRecorder.self) private var recorder
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var sessions: [Session]

    @AppStorage(AppTheme.storageKey) private var theme: AppTheme = .system
    @AppStorage(UnitSystem.storageKey) private var units: UnitSystem = .automatic
    @AppStorage(MapStyleSetting.storageKey) private var mapStyle: MapStyleSetting = .satellite
    @AppStorage(HealthKitManager.enabledKey) private var healthEnabled = true
    @AppStorage(WeatherManager.enabledKey) private var weatherEnabled = true
    @AppStorage(PrecipitationManager.homeKey) private var precipitationOnHome = true
    @State private var showDeleteAllConfirm = false
    @State private var deletedCount = 0
    /// Pushed inside the Hiker Hub: no navigation stack of its own and no Done.
    let embedded: Bool

    init(embedded: Bool = false) {
        self.embedded = embedded
    }

    var body: some View {
        Group {
            if embedded {
                page
            } else {
                NavigationStack { page }
            }
        }
    }

    /// The screen itself: in its own navigation stack as a sheet, or pushed inside the Hiker Hub.
    @ViewBuilder private var page: some View {
            ScrollViewReader { proxy in
                Form {
                    Group {
                        appearanceSection
                        unitsSection
                        mapSection
                        healthSection
                        weatherSection
                        precipitationSection
                        privacySection
                        dataSection
                        aboutSection
                    }
                    .listRowBackground(Color.cardBackground)
                }
                .scrollContentBackground(.hidden)
                .tint(Palette.accent)
                .topoBackground(opacity: 0.2)
                #if DEBUG && targetEnvironment(simulator)
                .onChange(of: TourDriver.shared.scrollSettingsToEnd) { _, scroll in
                    if scroll { proxy.scrollTo("about", anchor: .bottom) }
                }
                #endif
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !embedded {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                }
            }
            .onChange(of: healthEnabled) { _, isOn in
                // Ask Health for permission as soon as the user turns it on.
                if isOn { Task { _ = await healthKitManager.requestAuthorization() } }
            }
            .onChange(of: weatherEnabled) { _, isOn in
                if !isOn { weatherManager.clear() }
            }
            .sensoryFeedback(.success, trigger: deletedCount)
            .confirmationDialog(
                "Delete all data?",
                isPresented: $showDeleteAllConfirm,
                titleVisibility: .visible
            ) {
                Button("Delete All Data", role: .destructive, action: deleteAllData)
            } message: {
                Text("All \(sessions.count) saved hikes and walks, any unfinished session and your downloaded trails will be removed from this iPhone. This can't be undone. Workouts already in Apple Health stay there; you can delete them in the Health app.")
            }
        }

    // MARK: - Sections

    private var appearanceSection: some View {
        Section {
            Picker("Appearance", selection: $theme) {
                ForEach(AppTheme.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .listRowInsets(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12))
        } header: {
            Text("Appearance")
        } footer: {
            Text("System follows your iPhone's light and dark setting. Panels over satellite maps stay dark in every theme, so they're easy to read on the imagery.")
        }
    }

    private var unitsSection: some View {
        Section {
            Picker(selection: $units) {
                ForEach(UnitSystem.allCases) { system in
                    Text(system == .automatic ? "Automatic (\(system.unitNames))" : "\(system.title) (\(system.unitNames))")
                        .tag(system)
                }
            } label: {
                Label("Units", systemImage: "ruler")
            }
        } header: {
            Text("Units")
        } footer: {
            Text("Automatic follows your iPhone's region.")
        }
    }

    private var mapSection: some View {
        Section {
            Picker(selection: $mapStyle) {
                ForEach(MapStyleSetting.allCases) { Text($0.title).tag($0) }
            } label: {
                Label("Map", systemImage: "map")
            }
        } header: {
            Text("Map")
        } footer: {
            Text("Satellite shows 3D terrain from Apple Maps imagery. Standard shows the plain map.")
        }
    }

    private var healthSection: some View {
        Section {
            Toggle(isOn: $healthEnabled) {
                Label("Apple Health", systemImage: "heart.text.square.fill")
            }
            .disabled(!healthKitManager.isAvailable)
        } header: {
            Text("Health")
        } footer: {
            Text(healthFooter)
        }
    }

    private var precipitationSection: some View {
        Section {
            Toggle(isOn: $precipitationOnHome) {
                Label("Show on Home Map", systemImage: "cloud.rain")
            }
            .disabled(!weatherEnabled)
        } header: {
            Text("Precipitation Map")
        } footer: {
            VStack(alignment: .leading, spacing: 8) {
                Text(weatherEnabled
                     ? "An animated forecast of rain and snow for the next 12 hours around you, from Apple Weather. To draw it, HikApp asks Apple Weather for the forecast at 25 points within about 15 km of you, at most every 30 minutes. The full map is in the Hiker Hub."
                     : "Needs Weather to be on.")
                AppleWeatherAttribution()
            }
        }
    }

    private var weatherSection: some View {
        Section {
            Toggle(isOn: $weatherEnabled) {
                Label("Weather", systemImage: "cloud.sun.fill")
            }
        } header: {
            Text("Weather")
        } footer: {
            Text("Shows the current temperature from Apple Weather. To get it, your approximate location is sent to Apple, not to HikApp. When off, HikApp doesn't connect to the internet at all.")
        }
    }

    private var privacySection: some View {
        Section("Privacy") {
            privacyRow("No account or sign-in", systemImage: "person.crop.circle.badge.xmark")
            privacyRow("No analytics, ads or tracking", systemImage: "eye.slash")
            privacyRow("History stays on this iPhone, not in iCloud", systemImage: "iphone")
            privacyRow("Online only for Apple Weather, Apple Maps and trails you look up or download", systemImage: "network")
        }
    }

    private func privacyRow(_ text: String, systemImage: String) -> some View {
        Label {
            Text(text)
        } icon: {
            Image(systemName: systemImage)
                .foregroundStyle(Palette.accent)
        }
    }

    private var dataSection: some View {
        Section {
            Button("Delete All Data", systemImage: "trash", role: .destructive) {
                showDeleteAllConfirm = true
            }
            .foregroundStyle(.red)
        } header: {
            Text("Data")
        } footer: {
            Text(sessions.isEmpty
                 ? "No hikes or walks are saved."
                 : "\(sessions.count) \(sessions.count == 1 ? "hike or walk is" : "hikes and walks are") saved on this iPhone.")
        }
    }

    private var aboutSection: some View {
        Section("About") {
            LabeledContent("Version", value: Self.version)
            NavigationLink("License") { LicenseView() }
            LabeledContent("Third-party code", value: "None")
            NavigationLink("Trail Data") { TrailDataCreditsView() }
        }
        .id("about")
    }

    // MARK: - Helpers

    private var healthFooter: String {
        guard healthKitManager.isAvailable else {
            return "Apple Health isn't available on this device."
        }
        return "When on, HikApp shows your heart rate and active calories during a session, and saves each hike or walk you save to Health as a workout with its route. Health asks for your permission first. To change what HikApp may access, open the Health app, then Sharing › Apps › HikApp."
    }

    private static var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }

    private func deleteAllData() {
        try? context.delete(model: Session.self)
        try? context.save()
        SavedTrailStore.shared.deleteAll()
        if !recorder.isActive {
            SessionCheckpointStore.delete(at: recorder.checkpointURL)
        }
        deletedCount += 1
    }
}

/// HikApp's MIT license, shown in full.
struct LicenseView: View {
    var body: some View {
        ScrollView {
            Text(Self.text)
                .font(.footnote)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
        }
        .navigationTitle("License")
        .navigationBarTitleDisplayMode(.inline)
    }

    static let text = """
    MIT License

    Copyright (c) 2026 miguel serna

    Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

    The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

    THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
    """
}

#Preview {
    SettingsView()
        .environment(SessionRecorder())
        .environmentObject(HealthKitManager())
        .environmentObject(WeatherManager())
}

/// Where open trail data comes from, with the credit each licence asks for.
struct TrailDataCreditsView: View {
    var body: some View {
        List {
            ForEach(TrailSource.allCases, id: \.self) { source in
                Section {
                    Text(source.credit)
                    Link("Read the licence", destination: source.licenceURL)
                } header: {
                    Text(source.name)
                }
            }
            Section {
                Text("Trail names and lengths are looked up when you open Trails nearby; a trail's route is downloaded only when you choose Download, and then stays on this iPhone. Only the area or the trail is sent: nothing about you. Trail data may be incomplete or out of date; check signs and conditions on the ground.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Trail Data")
        .navigationBarTitleDisplayMode(.inline)
    }
}
