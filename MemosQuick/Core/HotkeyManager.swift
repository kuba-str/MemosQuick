import Carbon
import AppKit

final class HotkeyManager {
    private var eventHotKeyRefs: [UInt32: EventHotKeyRef] = [:]
    private var handlers: [UInt32: () -> Void] = [:]
    private var eventHandlerRef: EventHandlerRef?
    private var nextID: UInt32 = 1

    enum Key {
        case space
        case a, b, c, d, e, f, g, h, i, j, k, l, m
        case n, o, p, q, r, s, t, u, v, w, x, y, z

        var carbonKeyCode: UInt32 {
            switch self {
            case .space: return UInt32(kVK_Space)
            case .a: return UInt32(kVK_ANSI_A)
            case .b: return UInt32(kVK_ANSI_B)
            case .c: return UInt32(kVK_ANSI_C)
            case .d: return UInt32(kVK_ANSI_D)
            case .e: return UInt32(kVK_ANSI_E)
            case .f: return UInt32(kVK_ANSI_F)
            case .g: return UInt32(kVK_ANSI_G)
            case .h: return UInt32(kVK_ANSI_H)
            case .i: return UInt32(kVK_ANSI_I)
            case .j: return UInt32(kVK_ANSI_J)
            case .k: return UInt32(kVK_ANSI_K)
            case .l: return UInt32(kVK_ANSI_L)
            case .m: return UInt32(kVK_ANSI_M)
            case .n: return UInt32(kVK_ANSI_N)
            case .o: return UInt32(kVK_ANSI_O)
            case .p: return UInt32(kVK_ANSI_P)
            case .q: return UInt32(kVK_ANSI_Q)
            case .r: return UInt32(kVK_ANSI_R)
            case .s: return UInt32(kVK_ANSI_S)
            case .t: return UInt32(kVK_ANSI_T)
            case .u: return UInt32(kVK_ANSI_U)
            case .v: return UInt32(kVK_ANSI_V)
            case .w: return UInt32(kVK_ANSI_W)
            case .x: return UInt32(kVK_ANSI_X)
            case .y: return UInt32(kVK_ANSI_Y)
            case .z: return UInt32(kVK_ANSI_Z)
            }
        }
    }

    struct ModifierFlags: OptionSet {
        let rawValue: UInt32
        static let command = ModifierFlags(rawValue: UInt32(cmdKey))
        static let shift   = ModifierFlags(rawValue: UInt32(shiftKey))
        static let option  = ModifierFlags(rawValue: UInt32(optionKey))
        static let control = ModifierFlags(rawValue: UInt32(controlKey))
    }

    func register(modifiers: ModifierFlags, key: Key, handler: @escaping () -> Void) {
        let id = nextID
        nextID += 1
        handlers[id] = handler

        var hotKeyID = EventHotKeyID()
        hotKeyID.signature = OSType(0x4d514b20) // 'MQK '
        hotKeyID.id = id

        var ref: EventHotKeyRef?
        RegisterEventHotKey(
            key.carbonKeyCode, modifiers.rawValue,
            hotKeyID, GetApplicationEventTarget(), 0, &ref
        )
        if let ref = ref { eventHotKeyRefs[id] = ref }

        // Instaluj handler zdarzeń tylko raz
        if eventHandlerRef == nil {
            installEventHandler()
        }
    }

    private func installEventHandler() {
        var eventSpec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(
            GetApplicationEventTarget(),
            { (_, event, userData) -> OSStatus in
                guard let userData, let event else {
                    return OSStatus(eventNotHandledErr)
                }
                let manager = Unmanaged<HotkeyManager>.fromOpaque(userData).takeUnretainedValue()
                var hkID = EventHotKeyID()
                GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hkID
                )
                manager.handlers[hkID.id]?()
                return noErr
            },
            1, &eventSpec, selfPtr, &eventHandlerRef
        )
    }

    deinit {
        eventHotKeyRefs.values.forEach { UnregisterEventHotKey($0) }
        if let handler = eventHandlerRef { RemoveEventHandler(handler) }
    }
}
