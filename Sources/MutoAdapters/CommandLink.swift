// ABOUTME: Links the muto command that the app holds into a folder where a shell looks for commands.
// ABOUTME: It makes the link and nothing more: whether the shell looks in that folder is left to the user.

import Foundation

public enum CommandLinkError: Error, Equatable, CustomStringConvertible {
    /// Something that Muto did not put there has the link's place.
    case taken(URL)
    /// The app runs from a disk image, or from the temporary place macOS gives a download, and a link to it would soon lead nowhere.
    case appMayMove

    public var description: String {
        switch self {
        case .taken(let link):
            "There is already a \(link.lastPathComponent) in \(link.deletingLastPathComponent().path), and it is not a link to Muto. Move it away first."
        case .appMayMove:
            "Move Muto into the Applications folder and open it from there first."
        }
    }
}

/// Where the XDG base directory specification has a user's own commands.
public func userCommandFolder() -> URL {
    FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".local/bin")
}

/// Where the command is inside an app.
private let placeInApp = "Contents/Helpers/muto"

public func commandInApp(at app: URL) -> URL {
    app.appendingPathComponent(placeInApp)
}

/// Links `command` into `folder`, which is made if it is missing, and returns the link.
/// A link to the command in any copy of the app is replaced; anything else in its place is left alone.
@discardableResult
public func linkCommand(_ command: URL, into folder: URL) throws -> URL {
    guard !command.pathComponents.contains("AppTranslocation"), !command.path.hasPrefix("/Volumes/") else {
        throw CommandLinkError.appMayMove
    }
    let files = FileManager.default
    let link = folder.appendingPathComponent(command.lastPathComponent)
    try files.createDirectory(at: folder, withIntermediateDirectories: true)
    // The attributes are the link's own, so a link that leads nowhere is seen too.
    if (try? files.attributesOfItem(atPath: link.path)) != nil {
        guard let destination = try? files.destinationOfSymbolicLink(atPath: link.path), destination.hasSuffix(".app/" + placeInApp) else {
            throw CommandLinkError.taken(link)
        }
        try files.removeItem(at: link)
    }
    try files.createSymbolicLink(at: link, withDestinationURL: command)
    return link
}
