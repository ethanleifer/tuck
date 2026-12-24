import Carbon.HIToolbox

/// ⌃⌥⌘M, through the Carbon hot key API because it needs no permissions.
@MainActor
final class HotKey {
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private let action: @MainActor () -> Void

    init(action: @escaping @MainActor () -> Void) {
        self.action = action
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
            let hotKey = Unmanaged<HotKey>.fromOpaque(context!).takeUnretainedValue()
            MainActor.assumeIsolated { hotKey.action() }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    var isEnabled: Bool {
        get { hotKey != nil }
        set {
            if newValue, hotKey == nil {
                RegisterEventHotKey(UInt32(kVK_ANSI_M), UInt32(controlKey | optionKey | cmdKey),
                                    EventHotKeyID(signature: 0x5455_434B, id: 1), GetApplicationEventTarget(), 0, &hotKey)
            } else if !newValue, let registered = hotKey {
                UnregisterEventHotKey(registered)
                hotKey = nil
            }
        }
    }
}
