import AppKit
import TuckCore

/// Two status items: a chevron you click, and an invisible spacer to its left.
/// Widening the spacer makes macOS fold everything further left, with its own animation.
@MainActor
final class MenuBar: NSObject, NSMenuDelegate {
    private var chevronItem: NSStatusItem
    private var spacerItem: NSStatusItem
    private var clickMonitor: Any?
    private var verification: Task<Void, Never>?
    private var autoTuck: Task<Void, Never>?
    private var settling: Task<Void, Never>?
    private var repairing: Task<Void, Never>?
    private var rescuing: Task<Void, Never>?
    private var lastRescue = Date.distantPast
    private var tuckAfterRepair = false
    private var tucked = false
    private var handledPress = false
    private var welcome: Welcome?
    private var updater: Updater?

    /// Menu bar apps are always "in the background", so App Nap would stretch short waits
    /// to a second or more. This doesn't keep the Mac awake.
    private let activity = ProcessInfo.processInfo.beginActivity(
        options: .userInitiatedAllowingIdleSystemSleep, reason: "Responding to the menu bar")

    override init() {
        Settings.registerDefaults()
        chevronItem = Self.makeItem("chevron", length: 28)
        spacerItem = Self.makeSpacer(at: Settings.slot)
        super.init()

        let button = chevronItem.button!
        button.target = self
        button.action = #selector(clicked)
        button.sendAction(on: [.leftMouseDown, .leftMouseUp, .rightMouseUp])
        describe()

        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            // Without a window, the event's location is in screen coordinates.
            let location = event.locationInWindow
            MainActor.assumeIsolated { self?.clickedElsewhere(at: location) }
        }
        NotificationCenter.default.addObserver(
            self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)

        NotificationCenter.default.addObserver(
            self, selector: #selector(itemMoved), name: NSWindow.didMoveNotification, object: button.window)

        NotificationCenter.default.addObserver(
            self, selector: #selector(chevronVisibilityChanged),
            name: NSWindow.didChangeOcclusionStateNotification, object: button.window)

        updater = Updater { [weak self] in self.map { $0.menuBarInUse || $0.welcome != nil } ?? false }

        // Item frames are only meaningful once the menu bar has placed them.
        Task {
            try? await Task.sleep(for: .milliseconds(600))
            if !Settings.welcomed { showWelcome() }
            if Settings.tucked {
                tuck()
            } else if arrangement != .ready {
                repair(thenTuck: false)
            }
        }
    }

    // MARK: Tucking

    func toggle() { tucked || tuckAfterRepair ? reveal() : tuck() }

    func tuck() {
        guard !tucked else { return }
        autoTuck?.cancel()
        verification?.cancel()
        if repairing == nil, arrangement == .ready {
            fold()
        } else {
            repair(thenTuck: true)
        }
    }

    /// Opening Tuck again, from Finder or Spotlight.
    func reopen() {
        reveal()
        welcome?.show()
    }

    func reveal() {
        verification?.cancel()
        tuckAfterRepair = false
        spacerItem.length = 0
        setTucked(false)
        scheduleAutoTuck()
    }

    private func setTucked(_ value: Bool) {
        tucked = value
        Settings.tucked = value
        describe()
        welcome?.toggled(tucked: value)
    }

    private func fold() {
        setTucked(true)
        fold(to: Fold.spacerLength(screenWidths: NSScreen.screens.map(\.frame.width)))
    }

    /// Folds, then checks it worked: a folded spacer is off the bar, while an ejected one
    /// still reports itself visible.
    private func fold(to length: CGFloat) {
        spacerItem.length = length
        verification = Task {
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled, tucked,
                  spacerItem.button?.window?.occlusionState.contains(.visible) == true else { return }
            if let shorter = Fold.retryLength(after: length) {
                fold(to: shorter)
            } else {
                reveal()
            }
        }
    }

    // MARK: Never losing the chevron

    private var chevronIsVisible: Bool {
        chevronItem.button?.window?.occlusionState.contains(.visible) == true
    }

    /// If the spacer ends up right of the chevron, a fold hides the chevron too, leaving
    /// nothing to click. Unfold to see whether that's why it went.
    @objc private func chevronVisibilityChanged() {
        guard tucked, rescuing == nil, !chevronIsVisible else { return }
        verification?.cancel()
        spacerItem.length = 0
        rescuing = Task {
            try? await Task.sleep(for: .milliseconds(400))
            rescuing = nil
            guard tucked else { return }
            guard chevronIsVisible else { return fold() } // the whole menu bar is hidden, as in full screen
            let again = Date.now.timeIntervalSince(lastRescue) < 10
            lastRescue = .now
            reveal()
            if again { autoTuck?.cancel() } else { repair(thenTuck: true) }
        }
    }

    // MARK: Keeping the spacer beside the chevron

    /// A new item has no place on the bar for a moment.
    private var spacerIsPlaced: Bool {
        guard let spacer = spacerItem.button?.window?.frame,
              let chevron = chevronItem.button?.window?.frame else { return false }
        return spacer.minY == chevron.minY && spacer.height > 0
    }

    private var arrangement: Arrangement {
        guard spacerIsPlaced, let spacer = spacerItem.button?.window?.frame,
              let chevron = chevronItem.button?.window?.frame else { return .swapped }
        return Arrangement(spacer: spacer, chevron: chevron)
    }

    /// ⌘-dragging moves the chevron without the spacer. Once the drag settles, bring it along.
    @objc private func itemMoved() {
        guard !tucked, repairing == nil else { return }
        settling?.cancel()
        settling = Task {
            repeat { try? await Task.sleep(for: .milliseconds(500)) } while !Task.isCancelled && NSEvent.pressedMouseButtons != 0
            guard !Task.isCancelled, !tucked, arrangement != .ready else { return }
            repair(thenTuck: false)
        }
    }

    /// Searches for the position that puts the spacer directly left of the chevron.
    ///
    /// macOS 27 remembers a dragged item's place itself, without telling us, and stored
    /// positions don't convert to frames. They do sort in the same order, so bisecting works.
    private func repair(thenTuck: Bool) {
        tuckAfterRepair = thenTuck
        guard repairing == nil else { return }
        repairing = Task {
            var search = SlotSearch(guess: Settings.slot)
            while let position = search.next {
                moveSpacer(to: position)
                try? await Task.sleep(for: .milliseconds(250))
                for _ in 0..<20 where !spacerIsPlaced { try? await Task.sleep(for: .milliseconds(50)) }
                search.record(arrangement)
            }
            if let found = search.found { Settings.slot = found }
            repairing = nil
            defer { tuckAfterRepair = false }
            // Even if something is still in between, folding is safe while the chevron is on the right.
            if tuckAfterRepair, arrangement != .swapped { fold() }
        }
    }

    private static func makeItem(_ name: String, length: CGFloat) -> NSStatusItem {
        let item = NSStatusBar.system.statusItem(withLength: length)
        item.autosaveName = name
        return item
    }

    /// After a drag macOS pins every item's place by name, and it confuses an item with a
    /// namesake that was just removed. So moving the spacer means a new item with a new name.
    private func moveSpacer(to position: Double) {
        NSStatusBar.system.removeStatusItem(spacerItem)
        UserDefaults.standard.removeObject(forKey: Self.positionKey(Self.spacerName))
        Settings.spacerGeneration += 1
        spacerItem = Self.makeSpacer(at: position)
    }

    private static var spacerName: String { "spacer-\(Settings.spacerGeneration)" }

    /// Where AppKit looks for a new item's place. Larger is further left.
    private static func positionKey(_ name: String) -> String { "NSStatusItem Preferred Position \(name)" }

    private static func makeSpacer(at position: Double) -> NSStatusItem {
        UserDefaults.standard.set(position, forKey: positionKey(spacerName))
        let item = makeItem(spacerName, length: 0)
        // A status item with no content at all makes accessibility fail for the whole app.
        item.button?.setAccessibilityElement(false)
        return item
    }

    // MARK: Tucking automatically

    private func scheduleAutoTuck() {
        autoTuck?.cancel()
        let delay = Settings.autoTuckDelay
        guard delay > 0, !tucked, welcome == nil else { return }
        autoTuck = Task {
            repeat { try? await Task.sleep(for: .seconds(delay)) } while !Task.isCancelled && menuBarInUse
            if !Task.isCancelled { tuck() }
        }
    }

    /// Whether the pointer is on the menu bar or a menu is open.
    private var menuBarInUse: Bool {
        let mouse = NSEvent.mouseLocation
        if let screen = NSScreen.screens.first(where: { $0.frame.insetBy(dx: 0, dy: -1).contains(mouse) }),
           mouse.y >= screen.frame.maxY - NSStatusBar.system.thickness - 8 { return true }
        let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] ?? []
        return windows.contains { $0[kCGWindowLayer as String] as? Int == Int(CGWindowLevelForKey(.popUpMenuWindow)) }
    }

    // MARK: Events

    /// Toggles on press, not release: the system's fold has a fixed speed, so start it sooner.
    @objc private func clicked() {
        let event = NSApp.currentEvent
        let handledOnPress = handledPress
        handledPress = false

        switch event?.type {
        case .rightMouseUp:
            showMenu()
        case .leftMouseDown where event?.modifierFlags.contains(.command) == true:
            handledPress = true // the start of a ⌘-drag
        case .leftMouseDown where event?.modifierFlags.contains(.control) == true:
            break // the menu opens on release
        case .leftMouseDown:
            handledPress = true
            toggle()
        case .leftMouseUp where handledOnPress:
            break
        case .leftMouseUp where event?.modifierFlags.contains(.control) == true:
            showMenu()
        default:
            toggle()
        }
    }

    /// The empty bar beside a tucked chevron works as part of the chevron.
    private func clickedElsewhere(at location: CGPoint) {
        guard tucked, let window = chevronItem.button?.window, let screen = window.screen else { return }
        let strip = ClickTarget.strip(
            chevron: window.frame, screen: screen.frame, notchRightEdge: screen.auxiliaryTopRightArea?.minX)
        if strip.contains(location) { reveal() }
    }

    @objc private func screensChanged() {
        guard tucked else { return }
        verification?.cancel()
        fold(to: Fold.spacerLength(screenWidths: NSScreen.screens.map(\.frame.width)))
    }

    // MARK: Menu

    private func showMenu() {
        let menu = NSMenu()
        menu.delegate = self

        let delays: [(String, TimeInterval)] = [("After 5 Seconds", 5), ("After 10 Seconds", 10), ("After 30 Seconds", 30), ("Never", 0)]
        let submenu = NSMenu()
        for (title, delay) in delays {
            let item = submenu.addItem(withTitle: title, action: #selector(pickDelay), keyEquivalent: "")
            item.target = self
            item.representedObject = delay
            item.state = Settings.autoTuckDelay == delay ? .on : .off
        }
        menu.addItem(withTitle: "Tuck Automatically", action: nil, keyEquivalent: "").submenu = submenu

        let login = menu.addItem(withTitle: "Open at Login", action: #selector(toggleLogin), keyEquivalent: "")
        login.target = self
        login.state = Settings.opensAtLogin ? .on : .off

        if let updater {
            let update = menu.addItem(withTitle: "Update Automatically", action: #selector(toggleUpdates), keyEquivalent: "")
            update.target = self
            update.state = updater.isAutomatic ? .on : .off
            let check = menu.addItem(withTitle: "Check for Updates…", action: updater.canCheck ? #selector(checkForUpdates) : nil, keyEquivalent: "")
            check.target = self
        }

        menu.addItem(.separator())
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        menu.addItem(withTitle: "Tuck \(version)", action: nil, keyEquivalent: "")
        menu.addItem(withTitle: "Quit Tuck", action: #selector(NSApplication.terminate), keyEquivalent: "q")

        chevronItem.menu = menu
        chevronItem.button?.performClick(nil)
    }

    /// Detach the menu again so the next plain click toggles.
    func menuDidClose(_ menu: NSMenu) {
        Task { chevronItem.menu = nil }
    }

    @objc private func pickDelay(_ sender: NSMenuItem) {
        Settings.autoTuckDelay = sender.representedObject as? TimeInterval ?? 0
        scheduleAutoTuck()
    }

    @objc private func toggleLogin() {
        do {
            try Settings.setOpensAtLogin(!Settings.opensAtLogin)
        } catch {
            NSApp.activate()
            NSAlert(error: error).runModal()
        }
    }

    @objc private func toggleUpdates() { updater?.isAutomatic.toggle() }

    @objc private func checkForUpdates() {
        NSApp.activate() // or the result can open behind other windows
        updater?.check()
    }

    // MARK: Appearance

    private func describe() {
        chevronItem.button?.image = tucked ? Chevron.tucked : Chevron.open
        chevronItem.button?.setAccessibilityLabel(tucked ? "Show menu bar icons" : "Tuck menu bar icons")
    }

    /// Shown once. Icons stay put while it's open unless the chevron is clicked.
    private func showWelcome() {
        welcome = Welcome(chevron: { [weak self] in self?.chevronItem.button?.window?.frame }) { [weak self] in
            guard let self else { return }
            welcome = nil
            Settings.welcomed = true
            scheduleAutoTuck()
        }
    }
}
