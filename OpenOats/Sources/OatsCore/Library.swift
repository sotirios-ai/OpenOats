import Foundation

public struct LibraryType: Identifiable, Codable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var color: String
    public init(id: String = UUID().uuidString, name: String, color: String) {
        self.id = id
        self.name = name
        self.color = color
    }
    public static let initial = [("Client Call","blue"), ("Internal","purple"), ("1:1","green"), ("Personal","orange")].map {
        LibraryType(id: $0.0, name: $0.0, color: $0.1)
    }
}

public enum Library {
    public static func contents(_ root: URL) -> (folders: [URL], files: [URL]) {
        let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey, .isRegularFileKey]
        let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles, .skipsPackageDescendants])
        var folders = [URL](), files = [URL]()
        while let url = walker?.nextObject() as? URL {
            guard let values = try? url.resourceValues(forKeys: Set(keys)), values.isSymbolicLink != true else { continue }
            if values.isDirectory == true { folders.append(url) }
            else if values.isRegularFile == true && url.pathExtension.lowercased() == "md" { files.append(url) }
        }
        return (folders.sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }, files)
    }

    public static func typeID(_ url: URL) -> String? { MeetingFileHeader(url: url)?.typeID }

    public static func setType(_ id: String, file: URL, folder: MeetingFolder?) throws {
        let lock = try folder?.lock()
        defer { withExtendedLifetime(lock) {} }
        let old = try Data(contentsOf: file)
        var lines = String(decoding: old, as: UTF8.self).components(separatedBy: "\n")
        if Frontmatter.fieldLines(lines) == nil { lines.insert(contentsOf: ["---","schema: openoats/v1","---"], at: 0) }
        guard let fields = Frontmatter.fieldLines(lines) else { throw CocoaError(.fileReadCorruptFile) }
        let field = "meeting_type: " + MeetingFileWriter.quote(id)
        if let index = fields.first(where: { lines[$0].hasPrefix("meeting_type:") }) { lines[index] = field }
        else { lines.insert(field, at: 1) }
        let new = Data(lines.joined(separator: "\n").utf8)
        try new.write(to: file, options: .atomic)
        do {
            try folder?.updateStatus {
                if $0.meetingFileHash == MeetingFileWriter.hash(old) { $0.meetingFileHash = MeetingFileWriter.hash(new) }
            }
        } catch { try old.write(to: file, options: .atomic); throw error }
    }

    public static func move(_ entry: MeetingEntry, to directory: URL) throws -> URL {
        guard let old = entry.meetingFile, !entry.isBusy else { throw MeetingError.busy }
        let lock = try entry.folder?.lock()
        defer { withExtendedLifetime(lock) {} }
        let target = directory.appendingPathComponent(old.lastPathComponent)
        if target.standardizedFileURL == old.standardizedFileURL { return old }
        try FileManager.default.moveItem(at: old, to: target)
        do { try entry.folder?.updateStatus { $0.meetingFile = target.path } }
        catch { try FileManager.default.moveItem(at: target, to: old); throw error }
        return target
    }
}
