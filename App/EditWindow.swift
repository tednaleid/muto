// ABOUTME: One edit window: a model of its own under the window's views, made known to the app's list of windows.
// ABOUTME: Also the view that finds the window it is in and says when that window comes to the front or closes.

import AppKit
import SwiftUI

struct EditWindow: View {
    let windows: Windows
    @State private var model = AppModel()
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        ContentView(model: model)
            .background(
                WindowReader(
                    found: { windows.add(model, in: $0) }, cameToFront: { windows.cameToFront(model) }, closed: { windows.closed(model) }
                )
            )
            .onAppear { windows.openWindow = { openWindow(id: AppModel.editWindowID) } }
    }
}

private struct WindowReader: NSViewRepresentable {
    let found: (NSWindow) -> Void
    let cameToFront: () -> Void
    let closed: () -> Void

    func makeNSView(context: Context) -> WindowReadingView {
        let view = WindowReadingView()
        view.found = found
        view.cameToFront = cameToFront
        view.closed = closed
        return view
    }

    func updateNSView(_ view: WindowReadingView, context: Context) {}
}

private final class WindowReadingView: NSView {
    var found: (NSWindow) -> Void = { _ in }
    var cameToFront: () -> Void = {}
    var closed: () -> Void = {}

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        let center = NotificationCenter.default
        center.removeObserver(self, name: NSWindow.didBecomeMainNotification, object: nil)
        center.removeObserver(self, name: NSWindow.willCloseNotification, object: nil)
        guard let window else { return }
        center.addObserver(self, selector: #selector(windowCameToFront), name: NSWindow.didBecomeMainNotification, object: window)
        center.addObserver(self, selector: #selector(windowClosed), name: NSWindow.willCloseNotification, object: window)
        found(window)
    }

    @objc private func windowCameToFront() {
        cameToFront()
    }

    @objc private func windowClosed() {
        closed()
    }
}
