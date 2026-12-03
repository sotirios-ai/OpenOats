import Foundation
import FoundationModels
import OatsCore

enum MeetingClassifier {
    static func classify(_ text: String, options: [LibraryType], backend: (any NotesBackend)?) async throws -> String? {
        guard !options.isEmpty else { return nil }
        let labels = options.map(\.name)
        let prompt = "Classify the meeting using its title and notes. Reply with exactly one of these labels: "
            + labels.joined(separator: ", ") + ". Reply NONE when there is insufficient evidence."
        let reply: String
        if let backend {
            reply = try await backend.complete(system: prompt, user: text)
        } else if #available(macOS 26, *), SystemLanguageModel.default.isAvailable {
            reply = try await LanguageModelSession(instructions: prompt).respond(to: text).content
        } else {
            throw NSError(domain: "MeetingClassifier", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "To auto-assign meeting types, choose a notes model in Settings or enable Apple Intelligence."
            ])
        }
        let label = reply.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"'*.")))
        return options.first { $0.name.caseInsensitiveCompare(label) == .orderedSame }?.id
    }
}
