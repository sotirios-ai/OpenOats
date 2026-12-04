import Foundation
import FoundationModels
import OatsCore

/// Use the installed local weights only. The tags lookup never pulls a model.
enum LocalMeetingChat {
    static let model = "gemma4:12b"
    static let address = "http://127.0.0.1:11434"
    static var backend: OpenAICompatibleNotes {
        OpenAICompatibleNotes(.init(type: .openAICompatible, address: address, model: model, apiKey: nil, contextTokens: 16384))
    }

    static func available() async -> Bool {
        struct Catalog: Decodable {
            struct Model: Decodable { let name: String }
            let models: [Model]
        }
        let request = URLRequest(url: URL(string: address + "/api/tags")!, timeoutInterval: 2)
        guard let (data, _) = try? await URLSession.shared.data(for: request),
              let catalog = try? JSONDecoder().decode(Catalog.self, from: data) else { return false }
        return catalog.models.contains { $0.name == model }
    }

    struct Message: Codable {
        let role: String
        var content: String
        var tool_calls: [Call]? = nil
        var tool_name: String? = nil
    }
    struct Call: Codable {
        struct Function: Codable {
            let name: String
            let arguments: [String: Argument]
        }
        let function: Function
    }
    enum Argument: Codable {
        case number(Int), text(String)
        init(from decoder: Decoder) throws {
            let value = try decoder.singleValueContainer()
            if let number = try? value.decode(Int.self) { self = .number(number) }
            else { self = .text(try value.decode(String.self)) }
        }
        func encode(to encoder: Encoder) throws {
            var value = encoder.singleValueContainer()
            switch self { case .number(let n): try value.encode(n); case .text(let s): try value.encode(s) }
        }
    }

    @available(macOS 26, *)
    @MainActor static func answer(messages: [Message], tools: [(String, String, GenerationSchema)],
                                  run: (String, GeneratedContent) async throws -> String,
                                  update: (String) -> Void) async throws -> String {
        struct Chunk: Decodable { let message: Message?; let done: Bool?; let error: String? }
        var conversation = messages
        let encoder = JSONEncoder()
        let definitions: [[String: Any]] = try tools.map { name, description, schema in
            ["type": "function", "function": ["name": name, "description": description,
                                              "parameters": try JSONSerialization.jsonObject(with: encoder.encode(schema))]]
        }
        for _ in 0..<7 {
            var request = URLRequest(url: URL(string: address + "/api/chat")!, timeoutInterval: 120)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: [
                "model": model, "messages": try JSONSerialization.jsonObject(with: encoder.encode(conversation)),
                "tools": definitions, "stream": true, "think": false, "options": ["num_ctx": 16384, "temperature": 0.2]
            ])
            let (bytes, response) = try await URLSession.shared.bytes(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw WorkspaceError("The local Ollama model could not start.") }
            var content = "", calls: [Call] = []
            var finished = false
            for try await line in bytes.lines where !line.isEmpty {
                let chunk = try JSONDecoder().decode(Chunk.self, from: Data(line.utf8))
                if let error = chunk.error { throw WorkspaceError(error) }
                if let message = chunk.message {
                    calls += message.tool_calls ?? []
                    if !message.content.isEmpty { content += message.content; update(content) }
                }
                if chunk.done == true { finished = true; break }
            }
            guard finished else { throw WorkspaceError("The local model stopped before finishing its answer.") }
            if calls.isEmpty {
                guard !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw NotesError.empty }
                return content
            }
            conversation.append(.init(role: "assistant", content: content, tool_calls: calls))
            update("")
            for call in calls {
                let args = try GeneratedContent(json: String(decoding: encoder.encode(call.function.arguments), as: UTF8.self))
                let result = try await run(call.function.name, args)
                conversation.append(.init(role: "tool", content: result, tool_name: call.function.name))
            }
        }
        throw WorkspaceError("The local model could not finish this meeting lookup.")
    }
}
