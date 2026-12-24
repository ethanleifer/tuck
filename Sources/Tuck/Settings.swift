import Foundation
import ServiceManagement

@MainActor
enum Settings {
    private static let defaults = UserDefaults.standard

    static func registerDefaults() {
        // Drop the 16pt the system pads around every status item, for this app only, so the
        // spacer takes no room and nothing shifts when it moves. Read at the first item.
        defaults.register(defaults: ["NSStatusItemSpacing": 0, "NSStatusItemSelectionPadding": 0])
        defaults.register(defaults: ["tucked": false, "autoTuckDelay": 10.0, "hotKey": true, "slot": 10_000.0])
    }

    static var tucked: Bool {
        get { defaults.bool(forKey: "tucked") }
        set { defaults.set(newValue, forKey: "tucked") }
    }

    /// The position that last put the spacer beside the chevron. Starts leftmost, like the chevron.
    static var slot: Double {
        get { defaults.double(forKey: "slot") }
        set { defaults.set(newValue, forKey: "slot") }
    }

    static var spacerGeneration: Int {
        get { defaults.integer(forKey: "spacerGeneration") }
        set { defaults.set(newValue, forKey: "spacerGeneration") }
    }

    /// Seconds before revealed icons tuck themselves away; 0 means never.
    static var autoTuckDelay: TimeInterval {
        get { defaults.double(forKey: "autoTuckDelay") }
        set { defaults.set(newValue, forKey: "autoTuckDelay") }
    }

    static var hotKey: Bool {
        get { defaults.bool(forKey: "hotKey") }
        set { defaults.set(newValue, forKey: "hotKey") }
    }

    static var welcomed: Bool {
        get { defaults.bool(forKey: "welcomed") }
        set { defaults.set(newValue, forKey: "welcomed") }
    }

    static var opensAtLogin: Bool { SMAppService.mainApp.status == .enabled }

    static func setOpensAtLogin(_ on: Bool) throws {
        if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
    }
}
