import Foundation
import OSLog

/// Errors specific to Node.js operations
enum NodeError: Error, LocalizedError {
    case npmInstallFailed(String)
    case scriptFailed(String, String)
    case npxFailed(String, String)
    case nodeNotFound
    case invalidProject

    var errorDescription: String? {
        switch self {
        case .npmInstallFailed(let message):
            return "npm install failed: \(message)"
        case .scriptFailed(let script, let message):
            return "npm run \(script) failed: \(message)"
        case .npxFailed(let command, let message):
            return "npx \(command) failed: \(message)"
        case .nodeNotFound:
            return "Node.js not found in app bundle"
        case .invalidProject:
            return "Not a valid Node.js project (missing package.json)"
        }
    }
}

/// Swift wrapper for Node.js and npm operations
actor NodeService {
    private let executor = CLIExecutor()
    private let resolver = CLIBinaryResolver.shared
    private let logger = Logger(subsystem: "com.walrus.notes-publisher", category: "NodeService")

    // MARK: - Version Information

    /// Get Node.js version
    func nodeVersion() async throws -> String {
        let result = try await executor.execute(
            tool: .node,
            arguments: ["--version"],
            environment: resolver.nodeEnvironment()
        )

        return result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Get npm version
    func npmVersion() async throws -> String {
        let result = try await executor.execute(
            tool: .npm,
            arguments: ["--version"],
            environment: resolver.nodeEnvironment()
        )

        return result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - npm Operations

    /// Run npm install in a directory
    /// - Parameter directory: Directory containing package.json
    func install(in directory: URL) async throws {
        // Verify package.json exists
        let packageJson = directory.appendingPathComponent("package.json")
        guard FileManager.default.fileExists(atPath: packageJson.path) else {
            throw NodeError.invalidProject
        }

        let result = try await executor.execute(
            tool: .npm,
            arguments: ["install"],
            environment: resolver.nodeEnvironment(),
            workingDirectory: directory,
            timeout: 600 // npm install can be slow
        )

        guard result.success else {
            throw NodeError.npmInstallFailed(result.stderr)
        }

        logger.info("npm install completed in \(String(format: "%.2f", result.duration))s")
    }

    /// Run npm ci (clean install) in a directory
    /// - Parameter directory: Directory containing package.json and package-lock.json
    func cleanInstall(in directory: URL) async throws {
        let result = try await executor.execute(
            tool: .npm,
            arguments: ["ci"],
            environment: resolver.nodeEnvironment(),
            workingDirectory: directory,
            timeout: 600
        )

        guard result.success else {
            throw NodeError.npmInstallFailed(result.stderr)
        }
    }

    /// Run an npm script
    /// - Parameters:
    ///   - script: Script name from package.json scripts
    ///   - directory: Directory containing package.json
    /// - Returns: Script output
    func runScript(_ script: String, in directory: URL) async throws -> String {
        let result = try await executor.execute(
            tool: .npm,
            arguments: ["run", script],
            environment: resolver.nodeEnvironment(),
            workingDirectory: directory,
            timeout: 300
        )

        guard result.success else {
            throw NodeError.scriptFailed(script, result.stderr)
        }

        return result.stdout
    }

    /// Run npm script with additional arguments
    func runScript(_ script: String, args: [String], in directory: URL) async throws -> String {
        var arguments = ["run", script, "--"]
        arguments.append(contentsOf: args)

        let result = try await executor.execute(
            tool: .npm,
            arguments: arguments,
            environment: resolver.nodeEnvironment(),
            workingDirectory: directory,
            timeout: 300
        )

        guard result.success else {
            throw NodeError.scriptFailed(script, result.stderr)
        }

        return result.stdout
    }

    // MARK: - npx Operations

    /// Execute a command with npx
    /// - Parameters:
    ///   - command: Command to execute
    ///   - arguments: Command arguments
    ///   - directory: Working directory
    /// - Returns: Command output
    func npx(
        _ command: String,
        arguments: [String] = [],
        in directory: URL
    ) async throws -> String {
        var args = [command]
        args.append(contentsOf: arguments)

        let result = try await executor.execute(
            tool: .npx,
            arguments: args,
            environment: resolver.nodeEnvironment(),
            workingDirectory: directory
        )

        guard result.success else {
            throw NodeError.npxFailed(command, result.stderr)
        }

        return result.stdout
    }

    // MARK: - Direct Node Execution

    /// Execute a JavaScript file with Node.js
    /// - Parameters:
    ///   - scriptPath: Path to the JavaScript file
    ///   - arguments: Arguments to pass to the script
    ///   - directory: Working directory
    /// - Returns: Script output
    func executeScript(
        _ scriptPath: URL,
        arguments: [String] = [],
        in directory: URL? = nil
    ) async throws -> String {
        var args = [scriptPath.path]
        args.append(contentsOf: arguments)

        let result = try await executor.execute(
            tool: .node,
            arguments: args,
            environment: resolver.nodeEnvironment(),
            workingDirectory: directory ?? scriptPath.deletingLastPathComponent()
        )

        guard result.success else {
            throw NodeError.scriptFailed(scriptPath.lastPathComponent, result.stderr)
        }

        return result.stdout
    }

    /// Execute inline JavaScript code
    /// - Parameters:
    ///   - code: JavaScript code to execute
    ///   - directory: Working directory
    /// - Returns: Execution output
    func executeCode(_ code: String, in directory: URL? = nil) async throws -> String {
        let result = try await executor.execute(
            tool: .node,
            arguments: ["-e", code],
            environment: resolver.nodeEnvironment(),
            workingDirectory: directory
        )

        guard result.success else {
            throw NodeError.scriptFailed("inline code", result.stderr)
        }

        return result.stdout
    }

    // MARK: - Utility

    /// Check if Node.js is available
    func isAvailable() async -> Bool {
        await executor.isToolWorking(.node)
    }

    /// Get all available npm scripts in a project
    func getAvailableScripts(in directory: URL) async throws -> [String] {
        let packageJson = directory.appendingPathComponent("package.json")

        guard FileManager.default.fileExists(atPath: packageJson.path),
              let data = try? Data(contentsOf: packageJson),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let scripts = json["scripts"] as? [String: String] else {
            return []
        }

        return Array(scripts.keys).sorted()
    }
}
