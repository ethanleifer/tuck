import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var bar: MenuBar?

    func applicationDidFinishLaunching(_ notification: Notification) {
        bar = MenuBar()
    }

    /// Opening Tuck again from Finder or Spotlight reveals everything.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        bar?.reveal()
        return false
    }
}
