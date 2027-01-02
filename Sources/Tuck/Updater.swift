import Foundation
import Sparkle

/// Updates Tuck by itself: Sparkle checks daily, downloads in the background, and only
/// accepts updates signed with Tuck's key.
@MainActor
final class Updater: NSObject, SPUUpdaterDelegate {
    private var controller: SPUStandardUpdaterController!
    private let isBusy: () -> Bool

    /// Nil for source builds, which would otherwise replace themselves with a release.
    init?(isBusy: @escaping () -> Bool) {
        guard Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0.0.0" != "0.0.0" else { return nil }
        self.isBusy = isBusy
        super.init()
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: self, userDriverDelegate: nil)
    }

    var isAutomatic: Bool {
        get { controller.updater.automaticallyChecksForUpdates }
        set {
            controller.updater.automaticallyChecksForUpdates = newValue
            controller.updater.automaticallyDownloadsUpdates = newValue
        }
    }

    /// False while a check is already running.
    var canCheck: Bool { controller.updater.canCheckForUpdates }

    /// Checks now and shows the result, in Sparkle's own windows.
    func check() { controller.updater.checkForUpdates() }

    /// Sparkle would wait for Tuck to quit, which a menu bar app rarely does. Relaunch when
    /// the menu bar is idle instead; tucked icons are tucked again on launch.
    func updater(_ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem, immediateInstallationBlock install: @escaping () -> Void) -> Bool {
        Task {
            while isBusy() { try? await Task.sleep(for: .seconds(5)) }
            install()
        }
        return true
    }
}
