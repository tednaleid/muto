// ABOUTME: Entry point of the Muto app and its composition root.
// ABOUTME: The only place that wires Core to adapters and views.

import SwiftUI

@main
struct MutoApp: App {
    var body: some Scene {
        WindowGroup("Muto") {
            Color.clear
                .frame(minWidth: 640, minHeight: 400)
        }
    }
}
