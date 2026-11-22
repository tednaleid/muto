// ABOUTME: Turns the dev server's input into events posted to the window, as if from the keyboard or pointer.
// ABOUTME: Compiled only in debug builds.

#if DEBUG
import AppKit
import MutoDevHTTP

@MainActor
struct DevInputSender {
    let window: NSWindow

    private static let dragSteps = 8
    /// The number of the last press. The events of one press, from down to up, carry the same number.
    private static var pressNumber = 0

    /// Posts the events of `input` to the app's queue in order, leaving the app time to handle each one.
    /// The window must be the key window of the active app: AppKit drops some of the events otherwise.
    func send(_ input: DevInput) async {
        switch input {
        case .key(let key):
            await post(keyEvent(.keyDown, key))
            await post(keyEvent(.keyUp, key))
        case .click(let point, let count, let modifiers):
            for click in 1...count {
                await post(mouseEvent(.leftMouseDown, at: point, modifiers, clickCount: click))
                await post(mouseEvent(.leftMouseUp, at: point, modifiers, clickCount: click))
            }
        case .drag(let from, let to, let holdSeconds, let modifiers):
            await post(mouseEvent(.leftMouseDown, at: from, modifiers))
            for step in 1...Self.dragSteps {
                let share = Double(step) / Double(Self.dragSteps)
                let point = DevPoint(x: from.x + (to.x - from.x) * share, y: from.y + (to.y - from.y) * share)
                await post(mouseEvent(.leftMouseDragged, at: point, modifiers))
            }
            try? await Task.sleep(for: .seconds(holdSeconds))
            await post(mouseEvent(.leftMouseUp, at: to, modifiers))
        }
    }

    private func post(_ event: NSEvent?) async {
        guard let event else { return }
        NSApp.postEvent(event, atStart: false)
        try? await Task.sleep(for: .milliseconds(30))
    }

    private func keyEvent(_ type: NSEvent.EventType, _ key: DevKey) -> NSEvent? {
        guard let event = CGEvent(keyboardEventSource: nil, virtualKey: key.code, keyDown: type == .keyDown) else { return nil }
        event.flags = CGEventFlags(rawValue: UInt64(flags(key.modifiers).rawValue))
        return NSEvent(cgEvent: event)
    }

    private func mouseEvent(
        _ type: NSEvent.EventType, at point: DevPoint, _ modifiers: Set<DevModifier>, clickCount: Int = 1
    ) -> NSEvent? {
        if type == .leftMouseDown { Self.pressNumber += 1 }
        return NSEvent.mouseEvent(
            with: type, location: windowPoint(point), modifierFlags: flags(modifiers), timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, eventNumber: Self.pressNumber, clickCount: clickCount, pressure: type == .leftMouseUp ? 0 : 1
        )
    }

    /// A point measured from the top left of the window's content, in the window's own coordinates.
    private func windowPoint(_ point: DevPoint) -> NSPoint {
        guard let view = window.contentView else { return .zero }
        let inView = NSPoint(x: point.x, y: view.isFlipped ? point.y : view.bounds.height - point.y)
        return view.convert(inView, to: nil)
    }

    private func flags(_ modifiers: Set<DevModifier>) -> NSEvent.ModifierFlags {
        var flags: NSEvent.ModifierFlags = []
        for modifier in modifiers {
            switch modifier {
            case .cmd: flags.insert(.command)
            case .shift: flags.insert(.shift)
            case .option: flags.insert(.option)
            case .control: flags.insert(.control)
            }
        }
        return flags
    }
}
#endif
