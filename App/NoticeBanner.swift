// ABOUTME: A notice over the bottom of the preview: something that went wrong, a warning, or an export that ended.
// ABOUTME: It stays until it is dismissed or another takes its place, and an export's has a button that shows the file in Finder.

import AppKit
import SwiftUI

/// What the app has to tell the user about the last thing it did.
struct Notice: Equatable {
    enum Kind {
        case error
        /// The work was done, with something left out or read past.
        case warning
        case done
    }

    var kind: Kind
    var text: String
    /// A file the notice is about, which Finder can show.
    var file: URL?
}

struct NoticeBanner: View {
    let notice: Notice
    let dismiss: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: symbol)
                .foregroundStyle(tint)
            Text(notice.text)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            if let file = notice.file {
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([file]) }
                    .fixedSize()
            }
            Button(action: dismiss) {
                Image(systemName: "xmark")
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .accessibilityLabel("Dismiss")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(tint.opacity(0.5), lineWidth: 1))
        .padding(12)
        .accessibilityElement(children: .contain)
    }

    private var symbol: String {
        switch notice.kind {
        case .error: "exclamationmark.octagon.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .done: "checkmark.circle.fill"
        }
    }

    private var tint: Color {
        switch notice.kind {
        case .error: .red
        case .warning: .yellow
        case .done: .green
        }
    }
}
