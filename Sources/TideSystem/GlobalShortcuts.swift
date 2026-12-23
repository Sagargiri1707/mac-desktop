import Carbon.HIToolbox

/// Control-Option-digit shortcuts that work in any app, without needing a permission.
@MainActor
public final class GlobalShortcuts {
    private static let digitKeys = [
        kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8,
        kVK_ANSI_9,
    ]
    private static let signature: OSType = 0x5449_4445  // "TIDE"
    private var registered: [EventHotKeyRef] = []
    private let onPress: (Int) -> Void

    public init(onPress: @escaping (Int) -> Void) {
        self.onPress = onPress
        var pressed = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, context in
                var id = EventHotKeyID()
                GetEventParameter(
                    event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                    MemoryLayout<EventHotKeyID>.size, nil, &id)
                guard let context else { return noErr }
                let digit = Int(id.id)
                let shortcuts = Unmanaged<GlobalShortcuts>.fromOpaque(context).takeUnretainedValue()
                MainActor.assumeIsolated { shortcuts.onPress(digit) }
                return noErr
            }, 1, &pressed, Unmanaged.passUnretained(self).toOpaque(), nil)
    }

    /// Replaces the active shortcuts. Returns the digits another app already uses.
    public func register(_ digits: Set<Int>) -> Set<Int> {
        for shortcut in registered { UnregisterEventHotKey(shortcut) }
        registered = []
        var taken: Set<Int> = []
        for digit in digits where (1...9).contains(digit) {
            var reference: EventHotKeyRef?
            let status = RegisterEventHotKey(
                UInt32(Self.digitKeys[digit - 1]), UInt32(controlKey | optionKey),
                EventHotKeyID(signature: Self.signature, id: UInt32(digit)), GetApplicationEventTarget(),
                OptionBits(kEventHotKeyExclusive), &reference)
            if status == noErr, let reference { registered.append(reference) } else { taken.insert(digit) }
        }
        return taken
    }
}
