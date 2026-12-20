import Foundation
import Testing
@testable import ClaudeAgent

@Suite
struct PermissionTests {
    /// Runs one `can_use_tool` request and returns the SDK's reply.
    private func reply(
        env: [String: String] = [:],
        _ handler: @escaping CanUseToolHandler
    ) async throws -> [String: JSONValue] {
        let logURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("log")
        let base = ["MOCK_CAN_USE_TOOL": "1", "MOCK_RESULT_AFTER_ASSISTANT": "1", "MOCK_LOG_PATH": logURL.path]
        let options = ClaudeAgentOptions(
            cliPath: mockClaudeCLIPath(),
            env: base.merging(env) { $1 },
            canUseTool: handler,
            skipVersionCheck: true
        )
        for try await _ in ClaudeAgent.query(prompt: "permission", options: options) {}
        let response = try readMockLogEntries(at: logURL)
            .compactMap { $0["recv"]?.objectValue }
            .first { $0["type"]?.stringValue == "control_response" }?["response"]?.objectValue
        return try #require(response?["response"]?.objectValue)
    }

    @Test(arguments: [("", "Permission to use Bash has been denied."), (" \n\t", "Permission to use Bash has been denied."), ("No.", "No.")])
    func blankDenyMessageGetsADefault(message: String, expected: String) async throws {
        let response = try await reply { _, _, _ in .deny(message: message) }
        #expect(response["behavior"] == .string("deny"))
        #expect(response["message"] == .string(expected))
    }

    @Test(arguments: [true, false])
    func reportsCallsAutoModeDidNotCheck(unchecked: Bool) async throws {
        // Deny unless the context carries the expected flag.
        let response = try await reply(env: unchecked ? ["MOCK_AUTO_MODE_UNCHECKED": "1"] : [:]) { _, _, context in
            context.autoModeUnchecked == unchecked ? .allow() : .deny(message: "wrong flag")
        }
        #expect(response["behavior"] == .string("allow"))
    }

    @Test(arguments: [("plan", .plan), ("manual", .default), ("future-mode", nil), (nil, nil)] as [(String?, PermissionMode?)])
    func setPermissionModeReturnsTheModeInEffect(reported: String?, expected: PermissionMode?) async throws {
        let client = ClaudeAgentClient(options: ClaudeAgentOptions(
            cliPath: mockClaudeCLIPath(),
            env: reported.map { ["MOCK_PERMISSION_MODE": $0] } ?? [:],
            skipVersionCheck: true
        ))
        try await client.connect()
        #expect(try await client.setPermissionMode(.auto) == expected)
        try await client.disconnect()
    }
}
