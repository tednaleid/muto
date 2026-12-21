// ABOUTME: The text field of the dialog that asks for a link, which cuts, copies, pastes and selects all by their usual keys.
// ABOUTME: While the dialog is up the system turns the app's menu items off, and their keys with them.

import AppKit

final class LinkField: NSTextField {
    private static let actions: [String: Selector] = [
        "x": #selector(NSText.cut(_:)), "c": #selector(NSText.copy(_:)), "v": #selector(NSText.paste(_:)), "a": #selector(NSText.selectAll(_:))
    ]

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .shift, .option, .control])
        guard modifiers == .command, let editor = currentEditor(),
              let action = event.charactersIgnoringModifiers.flatMap({ Self.actions[$0.lowercased()] }) else {
            return super.performKeyEquivalent(with: event)
        }
        return NSApp.sendAction(action, to: editor, from: self)
    }
}
