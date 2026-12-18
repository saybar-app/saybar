import Carbon.HIToolbox
import os

/// Global shortcuts through Carbon hot keys. Delivers key-down and key-up without the
/// Accessibility permission.
final class HotKeyCenter {
    typealias Handler = () -> Void

    private struct Registration {
        let ref: EventHotKeyRef
        let onPress: Handler
        let onRelease: Handler?
    }

    private static let signature: OSType = "Sbar".utf8.reduce(0) { ($0 << 8) | OSType($1) }
    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Saybar", category: "HotKeys")

    private var registrations: [UInt32: Registration] = [:]
    private var nextID: UInt32 = 1
    private var eventHandler: EventHandlerRef?

    /// - Returns: an id for `unregister`, or nil if the system refused the shortcut (for example, it is taken).
    @discardableResult
    func register(_ combo: KeyCombo, onPress: @escaping Handler, onRelease: Handler? = nil) -> UInt32? {
        installEventHandlerIfNeeded()
        let id = nextID
        nextID += 1
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            combo.keyCode,
            combo.carbonModifiers,
            EventHotKeyID(signature: Self.signature, id: id),
            GetEventDispatcherTarget(),
            0,
            &ref
        )
        guard status == noErr, let ref else {
            Self.log.error("Could not register shortcut \(combo.keyCode) / \(combo.carbonModifiers): \(status)")
            return nil
        }
        registrations[id] = Registration(ref: ref, onPress: onPress, onRelease: onRelease)
        return id
    }

    func unregister(_ id: UInt32) {
        guard let registration = registrations.removeValue(forKey: id) else { return }
        UnregisterEventHotKey(registration.ref)
    }

    func unregisterAll() {
        for id in Array(registrations.keys) {
            unregister(id)
        }
        if let eventHandler {
            RemoveEventHandler(eventHandler)
            self.eventHandler = nil
        }
    }

    fileprivate func handle(id: UInt32, kind: UInt32) {
        guard let registration = registrations[id] else { return }
        switch Int(kind) {
        case kEventHotKeyPressed: registration.onPress()
        case kEventHotKeyReleased: registration.onRelease?()
        default: break
        }
    }

    private func installEventHandlerIfNeeded() {
        guard eventHandler == nil else { return }
        let types = [
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased)),
        ]
        let context = Unmanaged.passUnretained(self).toOpaque()
        let status = types.withUnsafeBufferPointer { buffer in
            InstallEventHandler(GetEventDispatcherTarget(), hotKeyEventCallback, buffer.count, buffer.baseAddress, context, &eventHandler)
        }
        if status != noErr {
            Self.log.error("Could not install hot key handler: \(status)")
        }
    }
}

/// Carbon calls this on the main thread.
private nonisolated func hotKeyEventCallback(_ next: EventHandlerCallRef?, _ event: EventRef?, _ context: UnsafeMutableRawPointer?) -> OSStatus {
    guard let event, let context else { return OSStatus(eventNotHandledErr) }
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
    guard status == noErr else { return status }
    let kind = GetEventKind(event)
    let id = hotKeyID.id
    nonisolated(unsafe) let pointer = context
    MainActor.assumeIsolated {
        Unmanaged<HotKeyCenter>.fromOpaque(pointer).takeUnretainedValue().handle(id: id, kind: kind)
    }
    return noErr
}
