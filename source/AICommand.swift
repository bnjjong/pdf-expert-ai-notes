import Darwin
import Foundation

enum AICommand: String, CaseIterable, Sendable {
    case claude
    case codex

    var name: String {
        switch self {
        case .claude: "Claude Code"
        case .codex: "Codex"
        }
    }

    static var preferred: Self {
        if let saved = UserDefaults.standard.string(forKey: "aiCommand"),
           let command = Self(rawValue: saved), command.executable != nil {
            return command
        }
        return AICommand.codex.executable != nil ? .codex : .claude
    }

    private static var executableDirectories: [String] {
        let environment = ProcessInfo.processInfo.environment
        let inherited = (environment["PATH"] ?? "").split(separator: ":").map(String.init)
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return (inherited + [
            "\(home)/.local/bin", "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin"
        ]).filter { $0.hasPrefix("/") }
    }

    private var executable: URL? {
        let files = FileManager.default
        return Self.executableDirectories.lazy.map {
            URL(fileURLWithPath: $0, isDirectory: true).appendingPathComponent(rawValue)
        }.first { candidate in
            var isDirectory: ObjCBool = false
            return files.fileExists(atPath: candidate.path, isDirectory: &isDirectory)
                && !isDirectory.boolValue && files.isExecutableFile(atPath: candidate.path)
        }
    }

    func modelCatalog() async throws -> AIModelCatalog {
        try await Task.detached(priority: .userInitiated) {
            try withCLIProcess { process, _ in
                try AIModelCatalog.load(for: self, process: process)
            }
        }.value
    }

    func answer(to prompt: String, model: String?, effort: String?) async throws -> String {
        try await Task.detached(priority: .userInitiated) {
            try withCLIProcess { process, directory in
                try run(prompt: prompt, model: model, effort: effort,
                        process: process, directory: directory)
            }
        }.value
    }

    private func withCLIProcess<T>(_ run: (Process, URL) throws -> T) throws -> T {
        guard let executable else {
            throw AICommandError.notInstalled(name, rawValue)
        }
        let files = FileManager.default
        let directory = files.temporaryDirectory
            .appendingPathComponent("PDFExpertAINotes-\(UUID().uuidString)", isDirectory: true)
        try files.createDirectory(at: directory, withIntermediateDirectories: false,
                                  attributes: [.posixPermissions: 0o700])
        defer { try? files.removeItem(at: directory) }

        let process = Process()
        process.executableURL = executable
        process.currentDirectoryURL = directory
        var environment = ProcessInfo.processInfo.environment
        // Finder에서 실행한 경우에도 CLI가 같은 설치 경로의 Node를 찾을 수 있게 한다.
        environment["PATH"] = ([executable.deletingLastPathComponent().path] + Self.executableDirectories)
            .joined(separator: ":")
        process.environment = environment
        return try run(process, directory)
    }

    var claudeRestrictedArguments: [String] {
        ["--safe-mode", "--print", "--no-session-persistence",
         "--tools", "", "--strict-mcp-config", "--permission-mode", "dontAsk"]
    }

    private func run(prompt: String, model: String?, effort: String?, process: Process,
                     directory: URL) throws -> String {
        let inputURL = directory.appendingPathComponent("question")
        let outputURL = directory.appendingPathComponent("output")
        let errorURL = directory.appendingPathComponent("error")
        let answerURL = directory.appendingPathComponent("answer")
        try Data(prompt.utf8).write(to: inputURL)
        try Data().write(to: outputURL)
        try Data().write(to: errorURL)
        let input = try FileHandle(forReadingFrom: inputURL)
        let output = try FileHandle(forWritingTo: outputURL)
        let errors = try FileHandle(forWritingTo: errorURL)

        process.standardInput = input
        process.standardOutput = output
        process.standardError = errors

        var arguments: [String]
        switch self {
        case .claude:
            arguments = claudeRestrictedArguments + ["--output-format", "json"]
            if let effort {
                process.environment?.removeValue(forKey: "CLAUDE_CODE_EFFORT_LEVEL")
                arguments += ["--effort", effort]
            }
        case .codex:
            arguments = [
                "-a", "never", "exec", "--ephemeral", "--ignore-user-config", "--skip-git-repo-check",
                "--sandbox", "read-only", "--disable", "shell_tool", "--disable", "unified_exec",
                "--disable", "hooks", "--disable", "plugins", "-c", "web_search=\"disabled\"",
                "--color", "never", "--output-last-message", answerURL.path
            ]
            if let effort, effort.range(of: "^[a-z][a-z0-9_-]*$", options: .regularExpression) != nil {
                arguments += ["-c", "model_reasoning_effort=\"\(effort)\""]
            }
        }
        if let model { arguments += ["--model", model] }
        if self == .codex { arguments.append("-") }
        process.arguments = arguments

        let finished = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in finished.signal() }
        try process.run()
        if finished.wait(timeout: .now() + .seconds(180)) == .timedOut {
            if process.isRunning { process.terminate() }
            if finished.wait(timeout: .now() + .seconds(3)) == .timedOut, process.isRunning {
                kill(process.processIdentifier, SIGKILL)
                process.waitUntilExit()
            }
            throw AICommandError.timedOut(name)
        }

        let claudeResult = self == .claude
            ? try? JSONDecoder().decode(ClaudeResult.self, from: Data(contentsOf: outputURL))
            : nil
        if process.terminationStatus != 0 || claudeResult?.isError == true {
            let diagnostics = (try? String(contentsOf: errorURL, encoding: .utf8)) ?? ""
            let detail = claudeResult?.result ?? diagnostics.split(whereSeparator: \.isNewline).suffix(3).joined(separator: "\n")
            throw AICommandError.failed(name, String(detail.prefix(500)))
        }

        let answer = self == .claude ? claudeResult?.result : try? String(contentsOf: answerURL, encoding: .utf8)
        guard let answer = answer?.trimmingCharacters(in: .whitespacesAndNewlines), !answer.isEmpty else {
            throw AICommandError.emptyAnswer(name)
        }
        return answer
    }

    private struct ClaudeResult: Decodable {
        let result: String?
        let isError: Bool

        enum CodingKeys: String, CodingKey {
            case result
            case isError = "is_error"
        }
    }
}

private enum AICommandError: LocalizedError {
    case notInstalled(String, String)
    case timedOut(String)
    case failed(String, String)
    case emptyAnswer(String)

    var errorDescription: String? {
        switch self {
        case let .notInstalled(name, command):
            "\(name) 실행 파일을 찾지 못했어요. 터미널에서 \(command) 설치를 확인하거나 다른 도구를 선택해 주세요."
        case let .timedOut(name):
            "\(name)에서 3분 안에 답변이 오지 않았어요. 잠시 뒤 다시 질문해 주세요."
        case let .failed(name, detail):
            detail.isEmpty ? "\(name) 실행에 실패했어요. 터미널에서 로그인과 설치를 확인해 주세요."
                : "\(name) 실행에 실패했어요.\n\(detail)"
        case let .emptyAnswer(name):
            "\(name)이 빈 답변을 돌려줬어요. 질문을 다시 보내 주세요."
        }
    }
}
