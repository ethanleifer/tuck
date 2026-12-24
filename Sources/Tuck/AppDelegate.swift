import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var bar: MenuBar?

    func applicationDidFinishLaunching(_ notification: Notification) {
        bar = MenuBar()
    }

    /// Opening Tuck again from Finder or Spotlight reveals everything, and the welcome if it's unfinished.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        bar?.reopen()
        return false
    }
}
