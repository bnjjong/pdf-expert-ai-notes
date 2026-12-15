import Darwin
import Foundation

struct AIRequest: Equatable, Sendable {
    let command: AICommand
    var model: String?
    var effort: String?

    init(command: AICommand, model: String? = nil, effort: String? = nil) {
        self.command = command
        self.model = model
        self.effort = effort
    }

    var description: String {
        "\(command.name) · \(model ?? "모델 자동") · Effort \(effort ?? "자동")"
    }

    func answer(to prompt: String) async throws -> String {
        try await command.answer(to: prompt, model: model, effort: effort)
    }
}

struct AIModelCatalog: Sendable {
    struct Model: Identifiable, Sendable {
        let id: String
        let name: String
        let efforts: [String]
    }

    let models: [Model]
    let defaultModel: Model?

    func model(_ id: String?) -> Model? {
        if let id { return models.first { $0.id == id } }
        return defaultModel
    }

    static func load(for command: AICommand, process: Process) throws -> Self {
        let input = Pipe()
        let output = Pipe()
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        switch command {
        case .codex:
            process.arguments = ["app-server", "--listen", "stdio://", "--disable", "plugins", "--disable", "hooks"]
        case .claude:
            process.arguments = command.claudeRestrictedArguments
                + ["--input-format", "stream-json", "--output-format", "stream-json", "--verbose"]
        }
        let finished = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in finished.signal() }
        try process.run()
        defer {
            if process.isRunning { process.terminate() }
            if finished.wait(timeout: .now() + .seconds(1)) == .timedOut, process.isRunning {
                kill(process.processIdentifier, SIGKILL)
                process.waitUntilExit()
            }
        }
        let writer = input.fileHandleForWriting
        _ = fcntl(writer.fileDescriptor, F_SETNOSIGPIPE, 1)
        var reader = CLIModelReader(file: output.fileHandleForReading)
        switch command {
        case .codex:
            try send(["id": 0, "method": "initialize", "params": [
                "clientInfo": ["name": "pdf-expert-ai-notes", "version": "1"]
            ]], to: writer)
            _ = try reader.response(CodexInitialized.self) { $0.id == 0 }
            try send(["method": "initialized"], to: writer)
            try send(["id": 1, "method": "model/list", "params": ["limit": 100]], to: writer)
            let result = try reader.response(CodexResponse.self) { $0.id == 1 }
            guard let entries = result.result?.data, !entries.isEmpty else { throw CatalogError.unavailable }
            return Self(models: entries.map(\.entry), defaultModel: entries.first(where: \.isDefault)?.entry)
        case .claude:
            try send(["type": "control_request", "request_id": "models",
                      "request": ["subtype": "initialize"]], to: writer)
            let result = try reader.response(ClaudeResponse.self) { $0.response.requestID == "models" }
            guard let entries = result.response.response?.models, !entries.isEmpty else {
                throw CatalogError.unavailable
            }
            return Self(models: entries.filter { $0.value != "default" }.map(\.entry),
                        defaultModel: entries.first { $0.value == "default" }?.entry)
        }
    }

    private static func send(_ object: [String: Any], to writer: FileHandle) throws {
        var message = try JSONSerialization.data(withJSONObject: object)
        message.append(0x0A)
        try writer.write(contentsOf: message)
    }
}

private enum CatalogError: Error {
    case unavailable
}

private struct CLIModelReader {
    let file: FileHandle
    private let deadline = DispatchTime.now() + .seconds(8)
    private var pending = Data()
    private var buffer = [UInt8](repeating: 0, count: 8_192)

    mutating func response<T: Decodable>(_ type: T.Type, where matches: (T) -> Bool) throws -> T {
        let decoder = JSONDecoder()
        var descriptor = pollfd(fd: file.fileDescriptor, events: Int16(POLLIN), revents: 0)
        while DispatchTime.now() < deadline {
            while let newline = pending.firstIndex(of: 0x0A) {
                let line = pending[..<newline]
                pending.removeSubrange(...newline)
                if let result = try? decoder.decode(type, from: line), matches(result) {
                    return result
                }
            }
            let remaining = deadline.uptimeNanoseconds - min(deadline.uptimeNanoseconds,
                                                             DispatchTime.now().uptimeNanoseconds)
            let ready = poll(&descriptor, 1, Int32(remaining / 1_000_000))
            if ready < 0, errno == EINTR { continue }
            guard ready > 0 else { break }
            let length = read(file.fileDescriptor, &buffer, buffer.count)
            if length < 0, errno == EINTR { continue }
            guard length > 0, pending.count + length < 2_000_000 else { break }
            pending.append(contentsOf: buffer.prefix(length))
        }
        throw CatalogError.unavailable
    }
}

private struct CodexInitialized: Decodable {
    let id: Int
}

private struct CodexResponse: Decodable {
    struct ModelList: Decodable {
        let data: [Entry]
    }

    struct Entry: Decodable {
        struct Effort: Decodable {
            let reasoningEffort: String
        }

        let model: String
        let isDefault: Bool
        let supportedReasoningEfforts: [Effort]

        var entry: AIModelCatalog.Model {
            .init(id: model, name: model, efforts: supportedReasoningEfforts.map(\.reasoningEffort))
        }
    }

    let id: Int
    let result: ModelList?
}

private struct ClaudeResponse: Decodable {
    struct ControlResponse: Decodable {
        struct Initialization: Decodable {
            let models: [Entry]
        }

        let requestID: String
        let response: Initialization?

        enum CodingKeys: String, CodingKey {
            case requestID = "request_id"
            case response
        }
    }

    struct Entry: Decodable {
        let value: String
        let displayName: String
        let supportedEffortLevels: [String]?

        var entry: AIModelCatalog.Model {
            .init(id: value, name: displayName, efforts: supportedEffortLevels ?? [])
        }
    }

    let response: ControlResponse
}
