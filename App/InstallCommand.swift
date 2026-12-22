// ABOUTME: The menu item that links the muto command, which is inside the app, into the user's folder of commands.
// ABOUTME: It says where the link is and leaves the shell's settings to the user.

import AppKit
import MutoAdapters
import SwiftUI

struct InstallCommand: View {
    var body: some View {
        Button("Install \u{2018}muto\u{2019} Command…") { Self.install() }
    }

    private static func install() {
        let alert = NSAlert()
        do {
            let link = try linkCommand(commandInApp(at: Bundle.main.bundleURL), into: userCommandFolder())
            let folder = (link.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath
            alert.messageText = "The \u{2018}muto\u{2019} command is installed"
            alert.informativeText = "It is a link in \(folder) to the command inside this app, so it is updated with the app. "
                + "If your shell does not find it, add \(folder) to your PATH.\n\nTry: muto help"
        } catch {
            alert.alertStyle = .warning
            alert.messageText = "The \u{2018}muto\u{2019} command was not installed"
            alert.informativeText = (error as? CommandLinkError)?.description ?? error.localizedDescription
        }
        alert.runModal()
    }
}
