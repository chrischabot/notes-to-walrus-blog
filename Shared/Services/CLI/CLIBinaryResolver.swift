import Foundation
import OSLog

/// Resolves paths to bundled CLI binaries and scripts
/// Note: We only bundle Node.js - transactions are built via the sui-bridge.js script
struct CLIBinaryResolver: Sendable {
    private let logger = Logger(subsystem: "com.walrus.notes-publisher", category: "CLIBinaryResolver")

    /// Shared instance
    static let shared = CLIBinaryResolver()

    /// Base URL for CLI resources in the app bundle
    private var cliResourcesURL: URL? {
        Bundle.main.resourceURL?.appendingPathComponent("CLI")
    }

    // MARK: - Node.js Binary Paths

    /// Get the path to a CLI binary
    /// - Parameter tool: The CLI tool to locate
    /// - Returns: URL to the binary, or nil if not found
    func binaryPath(for tool: CLITool) -> URL? {
        guard let resourcesURL = cliResourcesURL else {
            logger.error("CLI resources directory not found in bundle")
            return nil
        }

        // All tools are Node.js tools in node/{arch}/bin/
        let path = resourcesURL
            .appendingPathComponent("node")
            .appendingPathComponent(CLIArchitecture.current.rawValue)
            .appendingPathComponent("bin")
            .appendingPathComponent(tool.binaryName)

        // Verify the binary exists
        if FileManager.default.fileExists(atPath: path.path) {
            return path
        }

        logger.warning("Binary not found at expected path: \(path.path)")
        return nil
    }

    /// Get the path to Node.js binary
    func nodePath() -> URL? {
        binaryPath(for: .node)
    }

    // MARK: - Script Paths

    /// Get the path to the scripts directory
    func scriptsPath() -> URL? {
        cliResourcesURL?.appendingPathComponent("scripts")
    }

    /// Get the path to the Sui bridge script
    func suiBridgeScript() -> URL? {
        scriptsPath()?.appendingPathComponent("sui-bridge.js")
    }

    // MARK: - Configuration

    /// Get the path to CLI configuration files
    func configPath() -> URL? {
        cliResourcesURL?.appendingPathComponent("config")
    }

    /// Get the path to a specific config file
    func configFile(named filename: String) -> URL? {
        configPath()?.appendingPathComponent(filename)
    }

    /// Get the path to networks.json configuration
    func networksConfig() -> URL? {
        configFile(named: "networks.json")
    }

    /// Get the path to license files
    func licensesPath() -> URL? {
        cliResourcesURL?.appendingPathComponent("LICENSES")
    }

    // MARK: - Availability Checks

    /// Check if a tool is available (binary exists)
    func isToolAvailable(_ tool: CLITool) -> Bool {
        binaryPath(for: tool) != nil
    }

    /// Get all available tools
    func availableTools() -> [CLITool] {
        CLITool.allCases.filter { isToolAvailable($0) }
    }

    /// Check if the Sui bridge script is available
    func isSuiBridgeAvailable() -> Bool {
        guard let scriptPath = suiBridgeScript() else { return false }
        return FileManager.default.fileExists(atPath: scriptPath.path)
    }

    // MARK: - Environment

    /// Get environment variables needed for Node.js execution
    func nodeEnvironment() -> [String: String] {
        guard let resourcesURL = cliResourcesURL else {
            return [:]
        }

        let arch = CLIArchitecture.current.rawValue
        let nodeDir = resourcesURL
            .appendingPathComponent("node")
            .appendingPathComponent(arch)

        let nodeBinDir = nodeDir.appendingPathComponent("bin")
        let nodeModulesDir = nodeDir.appendingPathComponent("lib/node_modules")

        // Also include scripts directory node_modules
        let scriptsNodeModules = resourcesURL
            .appendingPathComponent("scripts")
            .appendingPathComponent("node_modules")

        // Get current PATH and prepend our node bin directory
        var path = ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin"
        path = "\(nodeBinDir.path):\(path)"

        return [
            "PATH": path,
            "NODE_PATH": "\(nodeModulesDir.path):\(scriptsNodeModules.path)",
            "npm_config_prefix": nodeDir.path
        ]
    }
}
