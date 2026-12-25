import Carbon.HIToolbox
import Foundation

@MainActor
final class GlobalHotkeys {
    enum Action: UInt32 {
        case togglePanel = 1
        case toggleBreak = 2
        case togglePause = 3
    }

    private static let signature: OSType = 0x494E544C // 'INTL'
    private var handlerRef: EventHandlerRef?
    private var refs: [EventHotKeyRef] = []
    private var enabled = false
    var onAction: ((Action) -> Void)?

    private static weak var sharedInstance: GlobalHotkeys?

    func setEnabled(_ active: Bool) {
        if active == enabled { return }
        if active {
            registerAll()
        } else {
            unregisterAll()
        }
    }

    @discardableResult
    func registerAll() -> Int {
        unregisterAll()
        Self.sharedInstance = self
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let handlerStatus = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, _ -> OSStatus in
                guard let event else { return OSStatus(eventNotHandledErr) }
                var hotKeyID = EventHotKeyID()
                let status = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                guard status == noErr, hotKeyID.signature == GlobalHotkeys.signature,
                      let action = GlobalHotkeys.Action(rawValue: hotKeyID.id) else {
                    return OSStatus(eventNotHandledErr)
                }
                Task { @MainActor in
                    GlobalHotkeys.sharedInstance?.onAction?(action)
                }
                return noErr
            },
            1,
            &spec,
            nil,
            &handlerRef
        )
        guard handlerStatus == noErr else {
            NSLog("Interlude global hotkey handler install failed: %d", handlerStatus)
            enabled = false
            return 0
        }

        let mods = UInt32(controlKey | optionKey)
        let bindings: [(Action, UInt32)] = [
            (.togglePanel, UInt32(kVK_ANSI_I)),
            (.toggleBreak, UInt32(kVK_ANSI_B)),
            (.togglePause, UInt32(kVK_ANSI_P))
        ]
        var count = 0
        for (action, keyCode) in bindings {
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(signature: Self.signature, id: action.rawValue)
            let status = RegisterEventHotKey(keyCode, mods, id, GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref {
                refs.append(ref)
                count += 1
            } else {
                NSLog("Interlude hotkey %d registration degraded (status=%d)", action.rawValue, status)
            }
        }
        enabled = true
        return count
    }

    func unregisterAll() {
        for ref in refs {
            UnregisterEventHotKey(ref)
        }
        refs.removeAll()
        if let handlerRef {
            RemoveEventHandler(handlerRef)
            self.handlerRef = nil
        }
        enabled = false
    }

    var registeredCount: Int { refs.count }
}
