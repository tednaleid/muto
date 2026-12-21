// ABOUTME: What the window shows before a file is open: the app's icon, a way to open a file, and the files opened lately.
// ABOUTME: Each of these opens through the model, as the File menu does.

import AppKit
import SwiftUI

struct EmptyWindow: View {
    let model: AppModel
    /// How many recent files are listed. The File menu has them all.
    private static let recentCount = 5
    /// The icon's size where the window has the room. In a short window it is as large as fits.
    private static let iconSize = 288.0

    var body: some View {
        VStack(spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .aspectRatio(1, contentMode: .fit)
                .frame(maxWidth: Self.iconSize, maxHeight: Self.iconSize)
                .accessibilityHidden(true)
            if let progress = model.fetchProgress {
                Text(model.fetchTitle.map { "Fetching \u{201C}\($0)\u{201D}" } ?? "Finding the video")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .frame(maxWidth: 480)
                ProgressView(value: progress)
                    .frame(width: 220)
                Button("Cancel") { model.stopOpening() }
            } else {
                Text("Drop a video or GIF on this window")
                    .foregroundStyle(.secondary)
                Button("Open\u{2026}") { model.chooseSource() }
                    .controlSize(.large)
                    .keyboardShortcut(.defaultAction)
            }
            if !model.recentFiles.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Recent")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    ForEach(model.recentFiles.prefix(Self.recentCount), id: \.self) { file in
                        Button {
                            model.openChosen(file)
                        } label: {
                            Label(file.lastPathComponent, systemImage: "film")
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        .buttonStyle(.link)
                        .help(file.path)
                    }
                }
                .frame(maxWidth: 360, alignment: .leading)
                .padding(.top, 10)
            }
        }
        .padding(24)
        // The list read as the app started can be from before the system had it ready.
        .onAppear { model.recentFiles = NSDocumentController.shared.recentDocumentURLs }
    }
}
