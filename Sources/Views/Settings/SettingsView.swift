import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var healthKitManager: HealthKitManager
    @AppStorage(HealthKitManager.enabledKey) private var healthEnabled = true
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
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
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onChange(of: healthEnabled) { _, isOn in
                // Ask Health for permission as soon as the user turns it on.
                if isOn { Task { _ = await healthKitManager.requestAuthorization() } }
            }
        }
    }

    private var healthFooter: String {
        guard healthKitManager.isAvailable else {
            return "Apple Health isn't available on this device."
        }
        return "When on, HikApp shows your heart rate and active calories during a session, and saves each hike or walk you save to Health as a workout with its route. Health asks for your permission first. To change what HikApp may access, open the Health app, then Sharing › Apps › HikApp."
    }
}

#Preview {
    SettingsView()
        .environmentObject(HealthKitManager())
}
