import DataSource
import Model
import SwiftUI
import UserInterface

@main
struct RunCatNeoPowerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @AppStorage(.showsMetricsBar) private var showsMetricsBar = false

    var body: some Scene {
        RunnerBarScene()
        MetricsBarScene(isInserted: $showsMetricsBar)
        SettingsWindowScene()
        OpenSourceLicenseWindowScene()
        OnboardingWindowScene()
        RunnerAnnouncementWindowScene()
    }
}
