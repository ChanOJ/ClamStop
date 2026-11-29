import AppKit
import Carbon.HIToolbox

/// ⌃⌘S (Sleep Now) and ⇧⌃⌘S (Hibernate Now, full edition) from any app. Carbon hot keys need
/// no Accessibility permission and work in the sandbox. Key codes, not characters, so the S key
/// is the same on every keyboard layout. Neither shortcut is used by macOS or by common apps
/// (checked 2026-11-29); the General tab can turn them off.
@MainActor
final class GlobalHotKeys {
    static let shared = GlobalHotKeys()

    var onSleep: () -> Void = {}
    var onHibernate: () -> Void = {}

    private var hotKeys: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?
    private static let signature: OSType = 0x434C_5354  // "CLST"

    func update(enabled: Bool) {
        hotKeys.forEach { UnregisterEventHotKey($0) }
        hotKeys = []
        guard enabled else { return }
        installHandler()
        register(id: 1, modifiers: controlKey | cmdKey)
        if Edition.current.hasBackgroundService {
            register(id: 2, modifiers: shiftKey | controlKey | cmdKey)
        }
    }

    private func register(id: UInt32, modifiers: Int) {
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(UInt32(kVK_ANSI_S), UInt32(modifiers),
                                         EventHotKeyID(signature: Self.signature, id: id),
                                         GetApplicationEventTarget(), 0, &ref)
        if status == noErr, let ref { hotKeys.append(ref) }
    }

    private func installHandler() {
        guard handler == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hotKey = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &hotKey)
            let id = hotKey.id
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    if id == 1 { GlobalHotKeys.shared.onSleep() } else if id == 2 { GlobalHotKeys.shared.onHibernate() }
                }
            }
            return noErr
        }, 1, &spec, nil, &handler)
    }
}
