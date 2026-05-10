import SwiftUI

@main
struct ActivityTimeForNotchApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            SettingsView()
        }
    }
}

struct SettingsView: View {
    @StateObject private var viewModel = SettingsViewModel()

    var body: some View {
        Form {
            Section("Activity Time") {
                LabeledContent("Data source", value: "Foreground app tracker")
                LabeledContent("Refresh interval", value: "1 second")
                LabeledContent("Storage", value: viewModel.storageLocation)
            }

            Section("Website Usage") {
                Text("Website rows use the active tab domain when browser automation is allowed. Without that permission, Activity Time shows browser usage in the Websites section.")
                    .foregroundStyle(.secondary)
            }

            Section("Today") {
                Button("Reset Today's Usage") {
                    NotificationCenter.default.post(name: .activityTimeResetTodayRequested, object: nil)
                }
            }
        }
        .padding(24)
        .frame(width: 460)
    }
}

@MainActor
final class SettingsViewModel: ObservableObject {
    let storageLocation: String

    init(store: UsagePersisting = FileUsageStore()) {
        storageLocation = store.storageDescription
    }
}

