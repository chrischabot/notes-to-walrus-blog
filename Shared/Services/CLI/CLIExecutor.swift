import Foundation
import OSLog

/// Result of executing a CLI command
struct CLIExecutionResult: Sendable {
    let exitCode: Int32
    let stdout: String
    let stderr: String
    let duration: TimeInterval

    var success: Bool { exitCode == 0 }
}

/// Errors that can occur during CLI execution
enum CLIExecutorError: Error, LocalizedError {
    case binaryNotFound(CLITool)
    case executionFailed(String)
    case timeout(TimeInterval)
    case terminated
    case invalidOutput

    var errorDescription: String? {
        switch self {
        case .binaryNotFound(let tool):
            return "\(tool.displayName) binary not found in app bundle"
        case .executionFailed(let message):
            return "Command execution failed: \(message)"
        case .timeout(let seconds):
            return "Command timed out after \(Int(seconds)) seconds"
        case .terminated:
            return "Command was terminated"
        case .invalidOutput:
            return "Invalid output from command"
        }
    }
}

/// Actor for executing CLI commands safely
actor CLIExecutor {
    private let logger = Logger(subsystem: "com.walrus.notes-publisher", category: "CLIExecutor")
    private let resolver = CLIBinaryResolver.shared

    /// Default timeout for commands (5 minutes)
    static let defaultTimeout: TimeInterval = 300

    /// Execute a CLI tool with arguments
    /// - Parameters:
    ///   - tool: The CLI tool to execute
    ///   - arguments: Command-line arguments
    ///   - environment: Additional environment variables (merged with system env)
    ///   - workingDirectory: Working directory for the command
    ///   - timeout: Maximum time to wait (default 5 minutes)
    /// - Returns: Execution result with stdout, stderr, and exit code
    func execute(
        tool: CLITool,
        arguments: [String],
        environment: [String: String] = [:],
        workingDirectory: URL? = nil,
        timeout: TimeInterval = defaultTimeout
    ) async throws -> CLIExecutionResult {
        guard let binaryPath = resolver.binaryPath(for: tool) else {
            throw CLIExecutorError.binaryNotFound(tool)
        }

        return try await execute(
            binary: binaryPath,
            arguments: arguments,
            environment: environment,
            workingDirectory: workingDirectory,
            timeout: timeout
        )
    }

    /// Execute a binary directly with arguments
    /// - Parameters:
    ///   - binary: Path to the binary
    ///   - arguments: Command-line arguments
    ///   - environment: Additional environment variables (merged with system env)
    ///   - workingDirectory: Working directory for the command
    ///   - timeout: Maximum time to wait
    /// - Returns: Execution result
    func execute(
        binary: URL,
        arguments: [String],
        environment: [String: String] = [:],
        workingDirectory: URL? = nil,
        timeout: TimeInterval = defaultTimeout
    ) async throws -> CLIExecutionResult {
        let startTime = Date()

        logger.info("Executing: \(binary.lastPathComponent) \(arguments.joined(separator: " "))")

        let process = Process()
        process.executableURL = binary
        process.arguments = arguments

        // Merge environment with system environment
        var env = ProcessInfo.processInfo.environment
        env.merge(environment) { _, new in new }
        process.environment = env

        if let workDir = workingDirectory {
            process.currentDirectoryURL = workDir
        }

        // Set up pipes for output capture
        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        // Start the process
        do {
            try process.run()
        } catch {
            throw CLIExecutorError.executionFailed(error.localizedDescription)
        }

        // Set up timeout
        let timeoutTask = Task {
            try await Task.sleep(for: .seconds(timeout))
            if process.isRunning {
                logger.warning("Process timed out, terminating")
                process.terminate()
            }
        }

        // Wait for completion
        process.waitUntilExit()
        timeoutTask.cancel()

        let duration = Date().timeIntervalSince(startTime)

        // Read output
        let stdoutData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
        let stderrData = stderrPipe.fileHandleForReading.readDataToEndOfFile()

        let stdout = String(data: stdoutData, encoding: .utf8) ?? ""
        let stderr = String(data: stderrData, encoding: .utf8) ?? ""

        let result = CLIExecutionResult(
            exitCode: process.terminationStatus,
            stdout: stdout,
            stderr: stderr,
            duration: duration
        )

        if result.success {
            logger.info("Command completed successfully in \(String(format: "%.2f", duration))s")
        } else {
            logger.error("Command failed with exit code \(result.exitCode): \(stderr)")
        }

        return result
    }

    /// Execute a CLI tool and parse JSON output
    /// - Parameters:
    ///   - tool: The CLI tool to execute
    ///   - arguments: Command-line arguments (should include --json flag if needed)
    ///   - type: The Decodable type to parse
    /// - Returns: Parsed result
    func executeJSON<T: Decodable>(
        tool: CLITool,
        arguments: [String],
        as type: T.Type,
        environment: [String: String] = [:],
        workingDirectory: URL? = nil
    ) async throws -> T {
        let result = try await execute(
            tool: tool,
            arguments: arguments,
            environment: environment,
            workingDirectory: workingDirectory
        )

        guard result.success else {
            throw CLIExecutorError.executionFailed(result.stderr)
        }

        guard let data = result.stdout.data(using: .utf8) else {
            throw CLIExecutorError.invalidOutput
        }

        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            logger.error("Failed to parse JSON output: \(error)")
            throw CLIExecutorError.invalidOutput
        }
    }

    /// Get the version of a CLI tool
    /// - Parameter tool: The tool to check
    /// - Returns: Version string
    func getVersion(of tool: CLITool) async throws -> String {
        let result = try await execute(tool: tool, arguments: ["--version"])
        return result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Check if a tool is working (can execute --version)
    /// - Parameter tool: The tool to check
    /// - Returns: true if the tool executes successfully
    func isToolWorking(_ tool: CLITool) async -> Bool {
        do {
            let result = try await execute(tool: tool, arguments: ["--version"], timeout: 10)
            return result.success
        } catch {
            return false
        }
    }
}
