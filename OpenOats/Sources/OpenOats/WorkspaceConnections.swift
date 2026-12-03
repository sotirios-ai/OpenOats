import FoundationModels
import SwiftUI

enum WorkspaceService: String, CaseIterable, Identifiable, Sendable {
    case drive = "Drive", docs = "Docs", notion = "Notion"
    var id: String { rawValue }
    var key: String { "workspace.enabled." + rawValue }
    var enabled: Bool { UserDefaults.standard.bool(forKey: key) }

    func invoke(tool: String? = nil, arguments: String = "{}") async throws -> String {
        let config = UserDefaults.standard.string(forKey: "workspace.googleConfig") ?? ""
        return try await Task.detached {
            let home = FileManager.default.homeDirectoryForCurrentUser
            let nodes = [home.appendingPathComponent(".local/bin/node").path, "/opt/homebrew/bin/node", "/usr/local/bin/node"]
            guard let node = nodes.first(where: FileManager.default.isExecutableFile),
                  let script = Bundle.main.url(forResource: "bridge", withExtension: "mjs", subdirectory: "workspace-mcp")
            else { throw WorkspaceError("OpenOats requires the workspace helper and Node.js 22 or later.") }
            let params = try JSONSerialization.jsonObject(with: Data(arguments.utf8))
            guard params is [String: Any] else { throw WorkspaceError("Tool arguments must be a JSON object.") }
            var request: [String: Any] = ["provider": rawValue, "googleConfig": config, "arguments": params]
            if let tool { request["tool"] = tool }
            let data = try JSONSerialization.data(withJSONObject: request)
            let process = Process(), input = Pipe(), output = Pipe(), errors = Pipe()
            process.executableURL = URL(fileURLWithPath: node)
            process.arguments = [script.path]
            process.standardInput = input
            process.standardOutput = output
            process.standardError = errors
            try process.run()
            try input.fileHandleForWriting.write(contentsOf: data)
            try input.fileHandleForWriting.close()
            let reply = output.fileHandleForReading.readDataToEndOfFile()
            let error = errors.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else {
                let reason = String(decoding: error, as: UTF8.self)
                throw WorkspaceError(reason.isEmpty ? "Could not connect to " + rawValue : reason)
            }
            return String(decoding: reply, as: UTF8.self)
        }.value
    }
}

struct WorkspaceError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

@available(macOS 26, *)
struct ReadWorkspace: Tool {
    let service: WorkspaceService
    let remoteName: String
    let name: String
    let description: String
    let parameters: GenerationSchema

    static func catalog(_ json: String, service: WorkspaceService) throws -> [ReadWorkspace] {
        let catalog = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [[String:Any]] ?? []
        let tools = catalog.compactMap { item -> ReadWorkspace? in
            guard let remote = item["name"] as? String, let spec = item["schema"] as? [String:Any] else { return nil }
            let name = remote.replacingOccurrences(of:"-",with:"_").replacingOccurrences(of:".",with:"_")
            guard let root = schema(spec, name:name, depth:0),
                  let parameters = try? GenerationSchema(root:root,dependencies:[]) else { return nil }
            let detail = item["description"] as? String ?? ""
            return ReadWorkspace(service:service,remoteName:remote,name:name,description:String(detail.prefix(250)),parameters:parameters)
        }
        guard !tools.isEmpty else { throw WorkspaceError("This service exposed no compatible read tools.") }
        return tools
    }

    private static func schema(_ spec: [String:Any], name: String, depth: Int) -> DynamicGenerationSchema? {
        guard depth < 6 else { return nil }
        if let options = spec["enum"] as? [String], !options.isEmpty {
            return DynamicGenerationSchema(name:name,anyOf:options)
        }
        switch spec["type"] as? String {
        case "string": return .init(type:String.self)
        case "boolean": return .init(type:Bool.self)
        case "integer": return .init(type:Int.self)
        case "number": return .init(type:Double.self)
        case "array":
            guard let item = spec["items"] as? [String:Any], let element = schema(item,name:name + "Item",depth:depth+1) else { return nil }
            return .init(arrayOf:element)
        case "object":
            let required = Set(spec["required"] as? [String] ?? [])
            var fields: [DynamicGenerationSchema.Property] = []
            let properties = spec["properties"] as? [String:[String:Any]] ?? [:]
            for key in properties.keys.sorted() {
                let field = properties[key]!
                guard let value = schema(field,name:name + "_" + key,depth:depth+1) else {
                    if required.contains(key) { return nil }
                    continue
                }
                fields.append(.init(name:key,description:(field["description"] as? String).map { String($0.prefix(160)) },schema:value,isOptional:!required.contains(key)))
            }
            return .init(name:name,properties:fields)
        default: return nil
        }
    }

    func call(arguments: GeneratedContent) async throws -> String {
        guard service.enabled else { throw WorkspaceError("This connection is disabled.") }
        let result = try await service.invoke(tool:remoteName,arguments:arguments.jsonString)
        return String(result.prefix(3600))
    }
}

struct WorkspaceConnections: View {
    @AppStorage("workspace.googleConfig") private var googleConfig = ""
    @State private var enabled = Set(WorkspaceService.allCases.filter(\.enabled))
    @State private var pending: WorkspaceService?
    @State private var status = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text("Connect sources for Ask OpenOats. Your Mac runs the model. The selected service receives its search terms and document requests.").font(Theme.meta)
            HStack {
                Text(googleConfig.isEmpty ? "Google OAuth client" : URL(fileURLWithPath: googleConfig).lastPathComponent)
                Spacer()
                Button("Choose JSON…") {
                    let panel = NSOpenPanel()
                    panel.allowedContentTypes = [.json]
                    if panel.runModal() == .OK, let url = panel.url { googleConfig = url.path }
                }
            }
            Text("For a Google web client, register http://localhost:39651/oauth/callback as the redirect URI.").font(Theme.meta).textSelection(.enabled)
            Link("Google Workspace MCP setup", destination: URL(string:"https://developers.google.com/workspace/guides/configure-mcp-servers")!)
            ForEach(WorkspaceService.allCases) { service in
                Divider()
                HStack {
                    Text(service == .notion ? "Notion" : "Google " + service.rawValue)
                    Spacer()
                    if pending == service { ProgressView().controlSize(.small) }
                    Button(enabled.contains(service) ? "Disconnect" : "Connect") {
                        if enabled.contains(service) {
                            UserDefaults.standard.removeObject(forKey: service.key)
                            enabled.remove(service)
                            let folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/OpenOats/Connections/" + service.rawValue)
                            do { if FileManager.default.fileExists(atPath: folder.path) { try FileManager.default.removeItem(at: folder) }; status = "" }
                            catch { status = error.localizedDescription }
                        } else {
                            pending = service
                            status = "Complete sign-in in your browser if prompted."
                            Task {
                                defer { pending = nil }
                                do {
                                    _ = try await service.invoke()
                                    UserDefaults.standard.set(true, forKey: service.key)
                                    enabled.insert(service)
                                    status = service.rawValue + " is ready."
                                } catch { status = error.localizedDescription }
                            }
                        }
                    }.disabled(pending != nil || (!enabled.contains(service) && service != .notion && googleConfig.isEmpty))
                }
            }
            Text(status).font(Theme.meta).textSelection(.enabled)
        }
    }
}
