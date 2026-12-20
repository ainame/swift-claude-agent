import Foundation
import Testing
@testable import ClaudeAgent

@Suite
struct SandboxTests {
    private func json(_ object: Any) throws -> JSONValue { try JSONValue(any: object) }

    private func parse(_ text: String) throws -> JSONValue {
        .object(try parseJSONObject(text))
    }

    /// The sandbox block sent when both settings and the option are set.
    private func merged(_ settings: String, _ option: SandboxSettings) throws -> JSONValue {
        let base = try JSONSerialization.jsonObject(with: Data(settings.utf8), options: [.fragmentsAllowed])
        return try json(mergeSandboxSettings(base: base, option: option.jsonObject))
    }

    @Test
    func encodesEveryField() throws {
        let settings = SandboxSettings(
            enabled: true,
            network: .values(strictAllowlist: true, tlsTerminate: .init(caCertPath: "/a.pem", caKeyPath: "/a.key")),
            failIfUnavailable: true,
            filesystem: .init(allowWrite: ["/w"], denyWrite: ["/dw"], denyRead: ["/dr"], allowRead: ["/r"], allowManagedReadPathsOnly: true, disabled: false),
            credentials: .init(
                files: [.init(path: "~/.netrc", mode: .mask, extract: "x(.*)", onExtractNoMatch: .deny, decode: .jwt, maskClaims: ["sub"], maskDuplicates: true, injectHosts: ["h"])],
                envVars: [.init(name: "TOKEN", mode: .deny)],
                allowPlaintextInject: false,
                awsPairs: [.init(accessKeyIdVar: "A", secretAccessKeyVar: "B")],
                sigv4: .init(streaming: .passthrough, presigned: .deny)
            ),
            enableWeakerNetworkIsolation: false,
            allowAppleEvents: false,
            ripgrep: .init(command: "/usr/bin/rg", args: ["--hidden"])
        )
        #expect(try json(settings.jsonObject) == parse(#"""
        {"enabled":true,"failIfUnavailable":true,"enableWeakerNetworkIsolation":false,"allowAppleEvents":false,
         "network":{"strictAllowlist":true,"tlsTerminate":{"caCertPath":"/a.pem","caKeyPath":"/a.key"}},
         "filesystem":{"allowWrite":["/w"],"denyWrite":["/dw"],"denyRead":["/dr"],"allowRead":["/r"],"allowManagedReadPathsOnly":true,"disabled":false},
         "credentials":{"files":[{"path":"~/.netrc","mode":"mask","extract":"x(.*)","onExtractNoMatch":"deny","decode":"jwt","maskClaims":["sub"],"maskDuplicates":true,"injectHosts":["h"]}],
          "envVars":[{"name":"TOKEN","mode":"deny"}],"allowPlaintextInject":false,
          "awsPairs":[{"accessKeyIdVar":"A","secretAccessKeyVar":"B"}],"sigv4":{"streaming":"passthrough","presigned":"deny"}},
         "ripgrep":{"command":"/usr/bin/rg","args":["--hidden"]}}
        """#))
    }

    @Test
    func optionReplacesItsKeysAndKeepsTheRest() throws {
        let result = try merged(
            #"{"enabled":false,"allowUnsandboxedCommands":false,"excludedCommands":["docker","git"],"network":{"allowedDomains":["a.example"],"allowLocalBinding":true},"ignoreViolations":{"*":["/x"],"npm":["/old"]}}"#,
            SandboxSettings(enabled: true, excludedCommands: ["git"], network: .values(allowedDomains: ["b.example"]), ignoreViolations: ["npm": ["/y"]])
        )
        #expect(try result == parse(#"{"enabled":true,"allowUnsandboxedCommands":false,"excludedCommands":["git"],"network":{"allowedDomains":["b.example"],"allowLocalBinding":true},"ignoreViolations":{"*":["/x"],"npm":["/y"]}}"#))
    }

    @Test
    func restrictionListsAreCombined() throws {
        let result = try merged(
            #"{"filesystem":{"denyRead":["~/.ssh","~/.aws"],"denyWrite":["/etc"],"allowWrite":["/a"]},"network":{"deniedDomains":["bad.example"]},"credentials":{"files":[{"path":"~/.netrc","mode":"deny"}],"envVars":[{"name":"TOKEN","mode":"deny"}],"awsPairs":[{"accessKeyIdVar":"A"}]}}"#,
            SandboxSettings(
                network: .values(deniedDomains: ["bad.example", "worse.example"]),
                filesystem: .init(allowWrite: ["/b"], denyWrite: ["/usr"], denyRead: ["~/.aws", "~/.gnupg"]),
                credentials: .init(
                    files: [.init(path: "~/.netrc", mode: .deny)],
                    envVars: [.init(name: "KEY", mode: .deny)],
                    awsPairs: [.init(accessKeyIdVar: "B", secretAccessKeyVar: "C")]
                )
            )
        )
        #expect(try result == parse(#"{"filesystem":{"denyRead":["~/.ssh","~/.aws","~/.gnupg"],"denyWrite":["/etc","/usr"],"allowWrite":["/b"]},"network":{"deniedDomains":["bad.example","worse.example"]},"credentials":{"files":[{"path":"~/.netrc","mode":"deny"},{"path":"~/.netrc","mode":"deny"}],"envVars":[{"name":"TOKEN","mode":"deny"},{"name":"KEY","mode":"deny"}],"awsPairs":[{"accessKeyIdVar":"B","secretAccessKeyVar":"C"}]}}"#))
    }

    @Test
    func pathsThatDifferOnlyInNormalizationAreBothKept() throws {
        let base: [String: Any] = ["filesystem": ["denyRead": ["/tmp/caf\u{E9}"]]]
        let option = SandboxSettings(filesystem: .init(denyRead: ["/tmp/cafe\u{301}"]))
        let result = mergeSandboxSettings(base: base, option: option.jsonObject)
        #expect(((result["filesystem"] as? [String: Any])?["denyRead"] as? [Any])?.count == 2)
    }

    @Test
    func ripgrepAndTLSTerminateAreReplacedWhole() throws {
        let result = try merged(
            #"{"ripgrep":{"command":"/opt/rg","args":["--hidden"]},"network":{"tlsTerminate":{"caCertPath":"/a.pem","caKeyPath":"/a.key"}}}"#,
            SandboxSettings(network: .values(tlsTerminate: .init(caCertPath: "/b.pem")), ripgrep: .init(command: "/usr/bin/rg"))
        )
        #expect(try result == parse(#"{"ripgrep":{"command":"/usr/bin/rg"},"network":{"tlsTerminate":{"caCertPath":"/b.pem"}}}"#))
    }

    @Test(arguments: ["null", #""on""#, #"["enabled"]"#, "1"])
    func settingsSandboxThatIsNotAnObjectIsIgnored(base: String) throws {
        #expect(try merged(base, SandboxSettings(enabled: true)) == parse(#"{"enabled":true}"#))
    }

    @Test(arguments: [
        (SandboxSettings(filesystem: .init(denyRead: ["~/.ssh"])), true),
        (SandboxSettings(filesystem: .init()), true),
        (SandboxSettings(credentials: .init(files: [.init(path: "~/.aws", mode: .mask)])), true),
        (SandboxSettings(enabled: true), false),
        (SandboxSettings(credentials: .init(files: [])), false),
        (SandboxSettings(credentials: .init(envVars: [.init(name: "T", mode: .deny)])), false),
        (SandboxSettings(filesystem: .init(denyRead: ["~/.ssh"], disabled: true)), false),
    ])
    func disabledFilesystemIsDroppedWhenTheOptionLimitsIt(option: SandboxSettings, dropped: Bool) throws {
        let filesystem = try merged(#"{"filesystem":{"disabled":true,"allowWrite":["/tmp"]}}"#, option).objectValue?["filesystem"]?.objectValue
        #expect(filesystem?["disabled"] == (dropped ? nil : .bool(true)))
        #expect(filesystem?["allowWrite"] == .array([.string("/tmp")]))
    }

    @Test(arguments: [
        (SandboxNetworkConfig.values(allowedDomains: ["example.com"]), true),
        (.values(allowedDomains: []), true),
        (.values(deniedDomains: ["bad.example"]), true),
        (.values(strictAllowlist: true), true),
        (.values(allowLocalBinding: true), false),
        (.values(deniedDomains: []), false),
        (.values(strictAllowlist: false), false),
    ])
    func proxyPortsAreDroppedWhenTheOptionLimitsDomains(option: SandboxNetworkConfig, dropped: Bool) throws {
        let network = try merged(#"{"network":{"httpProxyPort":8080,"socksProxyPort":1080}}"#, SandboxSettings(network: option)).objectValue?["network"]?.objectValue
        #expect(network?["httpProxyPort"] == (dropped ? nil : .number(8080)))
        #expect(network?["socksProxyPort"] == (dropped ? nil : .number(1080)))
    }

    @Test
    func proxyPortSetByTheOptionIsKept() throws {
        let result = try merged(
            #"{"network":{"httpProxyPort":8080,"socksProxyPort":1080}}"#,
            SandboxSettings(network: .values(httpProxyPort: 9090, allowedDomains: ["example.com"]))
        )
        #expect(try result == parse(#"{"network":{"allowedDomains":["example.com"],"httpProxyPort":9090}}"#))
    }

    // MARK: Loading settings

    private func settingsArguments(_ configure: (inout ClaudeAgentOptions) -> Void) async throws -> [String] {
        let logURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("log")
        var options = ClaudeAgentOptions(
            cliPath: mockClaudeCLIPath(),
            env: ["MOCK_LOG_PATH": logURL.path, "MOCK_RESULT_AFTER_ASSISTANT": "1"],
            sandbox: SandboxSettings(enabled: true),
            skipVersionCheck: true
        )
        configure(&options)
        for try await _ in ClaudeAgent.query(prompt: "sandbox", options: options) {}
        let argv = try #require(readMockLogEntries(at: logURL).first { $0["argv"] != nil }?["argv"]?.arrayValue).compactMap(\.stringValue)
        return argv.indices.filter { argv[$0] == "--settings" }.map { argv[$0 + 1] }
    }

    @Test
    func readsASettingsFileRelativeToTheWorkingDirectory() async throws {
        let directory = makeTemporaryDirectory()
        let text = "\u{FEFF}" + #"{"model":"a","sandbox":{"enabled":false,"allowUnsandboxedCommands":false}}"#
        try text.write(to: directory.appendingPathComponent("settings.json"), atomically: true, encoding: .utf8)
        let values = try await settingsArguments { options in
            options.cwd = directory.path
            options.settings = "settings.json"
        }
        #expect(values.count == 1)
        #expect(try parse(#require(values.first)) == parse(#"{"model":"a","sandbox":{"enabled":true,"allowUnsandboxedCommands":false}}"#))
    }

    @Test
    func extraSettingsArgumentIsMergedInsteadOfSentTwice() async throws {
        let fromExtra = try await settingsArguments { $0.extraArguments = ["settings": .value(#"{"model":"b"}"#)] }
        #expect(fromExtra.count == 1)
        #expect(try parse(#require(fromExtra.first)) == parse(#"{"model":"b","sandbox":{"enabled":true}}"#))

        let both = try await settingsArguments { options in
            options.settings = #"{"model":"a"}"#
            options.extraArguments = ["settings": .value(#"{"model":"b"}"#)]
        }
        #expect(both.count == 1)
        #expect(try parse(#require(both.first)) == parse(#"{"model":"a","sandbox":{"enabled":true}}"#))

        let withoutSandbox = try await settingsArguments { options in
            options.sandbox = nil
            options.settings = #"{"model":"a"}"#
            options.extraArguments = ["settings": .value(#"{"model":"b"}"#)]
        }
        #expect(withoutSandbox == [#"{"model":"a"}"#, #"{"model":"b"}"#])
    }

    @Test(arguments: ["/nonexistent/settings.json", #"{"token":"s3cret""#, #"{"token":s3cret}"#])
    func settingsThatCannotBeLoadedThrow(settings: String) async throws {
        do {
            _ = try await settingsArguments { $0.settings = settings }
            Issue.record("Expected connectionFailed")
        } catch let ClaudeAgentError.connectionFailed(reason) {
            #expect(reason.hasPrefix("Failed to load settings"))
            #expect(!reason.contains("s3cret"))
        }
    }

    @Test(arguments: ["[1, 2]", #""text""#, "null"])
    func settingsFileThatIsNotAnObjectThrows(content: String) async throws {
        let file = makeTemporaryDirectory().appendingPathComponent("settings.json")
        try content.write(to: file, atomically: true, encoding: .utf8)
        do {
            _ = try await settingsArguments { $0.settings = file.path }
            Issue.record("Expected connectionFailed")
        } catch let ClaudeAgentError.connectionFailed(reason) {
            #expect(reason.contains("must contain a JSON object"))
        }
    }
}
