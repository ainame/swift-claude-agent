import Foundation

/// TLS termination for the sandbox's network proxy. Omit both paths to have
/// the sandbox generate a certificate for the session.
public struct SandboxTlsTerminateConfig: Sendable, Codable, Equatable {
    public let caCertPath: String?
    public let caKeyPath: String?

    public init(caCertPath: String? = nil, caKeyPath: String? = nil) {
        self.caCertPath = caCertPath
        self.caKeyPath = caKeyPath
    }
}

/// Filesystem access for sandboxed commands.
public struct SandboxFilesystemConfig: Sendable, Codable, Equatable {
    /// Extra writable paths, in addition to Edit allow rules.
    public let allowWrite: [String]?
    /// Paths that may not be written, in addition to Edit deny rules.
    public let denyWrite: [String]?
    /// Paths that may not be read, in addition to Read deny rules.
    public let denyRead: [String]?
    /// Paths inside `denyRead` that may be read again.
    public let allowRead: [String]?
    /// In managed settings, honor only managed `allowRead` paths.
    public let allowManagedReadPathsOnly: Bool?
    /// Turns off filesystem isolation, including `denyRead` and denied
    /// credential files, while keeping network isolation.
    public let disabled: Bool?

    public init(
        allowWrite: [String]? = nil,
        denyWrite: [String]? = nil,
        denyRead: [String]? = nil,
        allowRead: [String]? = nil,
        allowManagedReadPathsOnly: Bool? = nil,
        disabled: Bool? = nil
    ) {
        self.allowWrite = allowWrite
        self.denyWrite = denyWrite
        self.denyRead = denyRead
        self.allowRead = allowRead
        self.allowManagedReadPathsOnly = allowManagedReadPathsOnly
        self.disabled = disabled
    }
}

/// `deny` withholds the credential; `mask` shows sandboxed commands a
/// placeholder that the proxy swaps for the real value on the way out. For
/// files, `mask` works like `deny` on macOS and Windows.
public enum SandboxCredentialMode: String, Sendable, Codable, Equatable {
    case deny
    case mask
}

/// What to do when a credential entry's `extract` pattern matches nothing. The
/// CLI defaults to `warn`, which leaves the credential readable.
public enum SandboxExtractNoMatch: String, Sendable, Codable, Equatable {
    /// Leave the credential unmasked.
    case warn
    /// Withhold the credential.
    case deny
    /// Stop at sandbox setup.
    case error
}

/// Token format a masked credential is decoded as.
public enum SandboxCredentialDecode: String, Sendable, Codable, Equatable {
    case jwt
}

/// A credential file or directory to protect from sandboxed commands. Every
/// option after `mode` applies to `.mask` only.
public struct SandboxCredentialFileEntry: Sendable, Codable, Equatable {
    public let path: String
    public let mode: SandboxCredentialMode
    /// Regex whose first group marks each value to mask, instead of the whole file.
    public let extract: String?
    public let onExtractNoMatch: SandboxExtractNoMatch?
    public let decode: SandboxCredentialDecode?
    /// Token claims to mask instead of the whole token. Requires `decode`.
    public let maskClaims: [String]?
    /// Also mask copies of each value found elsewhere in the file.
    public let maskDuplicates: Bool?
    /// Hosts the real value is sent to.
    public let injectHosts: [String]?

    public init(
        path: String,
        mode: SandboxCredentialMode,
        extract: String? = nil,
        onExtractNoMatch: SandboxExtractNoMatch? = nil,
        decode: SandboxCredentialDecode? = nil,
        maskClaims: [String]? = nil,
        maskDuplicates: Bool? = nil,
        injectHosts: [String]? = nil
    ) {
        self.path = path
        self.mode = mode
        self.extract = extract
        self.onExtractNoMatch = onExtractNoMatch
        self.decode = decode
        self.maskClaims = maskClaims
        self.maskDuplicates = maskDuplicates
        self.injectHosts = injectHosts
    }
}

/// An environment variable to protect from sandboxed commands. Every option
/// after `mode` applies to `.mask` only.
public struct SandboxCredentialEnvVarEntry: Sendable, Codable, Equatable {
    public let name: String
    public let mode: SandboxCredentialMode
    /// Regex whose first group marks each value to mask. Not combinable with `decode`.
    public let extract: String?
    /// With `decode`, only `.warn` is accepted.
    public let onExtractNoMatch: SandboxExtractNoMatch?
    public let decode: SandboxCredentialDecode?
    /// Token claims to mask instead of the whole token. Requires `decode`.
    public let maskClaims: [String]?
    /// Hosts the real value is sent to.
    public let injectHosts: [String]?

    public init(
        name: String,
        mode: SandboxCredentialMode,
        extract: String? = nil,
        onExtractNoMatch: SandboxExtractNoMatch? = nil,
        decode: SandboxCredentialDecode? = nil,
        maskClaims: [String]? = nil,
        injectHosts: [String]? = nil
    ) {
        self.name = name
        self.mode = mode
        self.extract = extract
        self.onExtractNoMatch = onExtractNoMatch
        self.decode = decode
        self.maskClaims = maskClaims
        self.injectHosts = injectHosts
    }
}

/// Masked environment variables that together hold one AWS credential.
public struct SandboxAwsPair: Sendable, Codable, Equatable {
    public let accessKeyIdVar: String
    public let secretAccessKeyVar: String
    public let sessionTokenVar: String?

    public init(accessKeyIdVar: String, secretAccessKeyVar: String, sessionTokenVar: String? = nil) {
        self.accessKeyIdVar = accessKeyIdVar
        self.secretAccessKeyVar = secretAccessKeyVar
        self.sessionTokenVar = sessionTokenVar
    }
}

/// How to handle AWS requests the proxy cannot re-sign. Unset means `.deny`.
public struct SandboxSigv4Config: Sendable, Codable, Equatable {
    public enum Policy: String, Sendable, Codable, Equatable {
        case deny
        case passthrough
    }

    /// Streaming uploads with per-chunk signatures.
    public let streaming: Policy?
    /// Presigned URLs.
    public let presigned: Policy?
    /// SigV4A asymmetric signatures.
    public let sigv4a: Policy?

    public init(streaming: Policy? = nil, presigned: Policy? = nil, sigv4a: Policy? = nil) {
        self.streaming = streaming
        self.presigned = presigned
        self.sigv4a = sigv4a
    }
}

/// Credentials to hide from sandboxed commands.
public struct SandboxCredentialsConfig: Sendable, Codable, Equatable {
    public let files: [SandboxCredentialFileEntry]?
    public let envVars: [SandboxCredentialEnvVarEntry]?
    /// Allow the real value to be sent over plain HTTP.
    public let allowPlaintextInject: Bool?
    /// Needed only for variable names other than the standard AWS ones.
    public let awsPairs: [SandboxAwsPair]?
    public let sigv4: SandboxSigv4Config?

    public init(
        files: [SandboxCredentialFileEntry]? = nil,
        envVars: [SandboxCredentialEnvVarEntry]? = nil,
        allowPlaintextInject: Bool? = nil,
        awsPairs: [SandboxAwsPair]? = nil,
        sigv4: SandboxSigv4Config? = nil
    ) {
        self.files = files
        self.envVars = envVars
        self.allowPlaintextInject = allowPlaintextInject
        self.awsPairs = awsPairs
        self.sigv4 = sigv4
    }
}

/// A custom ripgrep command for the sandbox.
public struct SandboxRipgrepConfig: Sendable, Codable, Equatable {
    public let command: String
    public let args: [String]?

    public init(command: String, args: [String]? = nil) {
        self.command = command
        self.args = args
    }
}

/// The settings JSON for a sandbox value, whose property names match the CLI's keys.
func sandboxJSONObject(_ value: some Encodable) -> Any {
    // These types hold only strings, booleans and lists of them, so encoding
    // cannot fail; dropping a restriction silently would be worse than a trap.
    try! JSONSerialization.jsonObject(with: JSONEncoder().encode(value))
}

// MARK: - Merging with settings

/// Restriction lists the option adds to. Every other list is replaced, since
/// combining an allow-list would permit more than the option chose.
private let combinedSandboxLists: Set<String> = [
    "filesystem.denyRead",
    "filesystem.denyWrite",
    "network.deniedDomains",
    "credentials.files",
    "credentials.envVars",
]

/// Objects that describe one command or one key pair; mixing halves from two
/// places would be wrong, so the option replaces them whole.
private let sandboxObjectsReplacedWhole: Set<String> = ["ripgrep", "network.tlsTerminate"]

/// Merges the `sandbox` option over the `sandbox` block of the caller's
/// settings (upstream `_merge_sandbox_settings`). A `base` that is not an
/// object counts as empty.
func mergeSandboxSettings(base: Any?, option: [String: Any]) -> [String: Any] {
    var merged = mergeSandboxBlock(base: base, option: option, path: "")

    let optionFilesystem = option["filesystem"] as? [String: Any]
    let credentialFiles = (option["credentials"] as? [String: Any])?["files"] as? [Any] ?? []
    // The CLI would otherwise turn off filesystem isolation and its denies.
    if optionFilesystem != nil || !credentialFiles.isEmpty,
       optionFilesystem?["disabled"] == nil,
       var filesystem = merged["filesystem"] as? [String: Any],
       isJSONTrue(filesystem["disabled"]) {
        filesystem.removeValue(forKey: "disabled")
        merged["filesystem"] = filesystem
    }

    // Traffic to the settings' own proxy would otherwise skip the domain lists.
    if let optionNetwork = option["network"] as? [String: Any],
       var network = merged["network"] as? [String: Any] {
        let deniedDomains = optionNetwork["deniedDomains"] as? [Any] ?? []
        if optionNetwork["allowedDomains"] != nil || !deniedDomains.isEmpty || isJSONTrue(optionNetwork["strictAllowlist"]) {
            for port in ["httpProxyPort", "socksProxyPort"] where optionNetwork[port] == nil {
                network.removeValue(forKey: port)
            }
            merged["network"] = network
        }
    }
    return merged
}

private func mergeSandboxBlock(base: Any?, option: [String: Any], path: String) -> [String: Any] {
    var merged = base as? [String: Any] ?? [:]
    for (key, value) in option {
        let keyPath = path.isEmpty ? key : "\(path).\(key)"
        if combinedSandboxLists.contains(keyPath), let existing = merged[key] as? [Any], let added = value as? [Any] {
            merged[key] = combineSandboxLists(existing, added)
        } else if !sandboxObjectsReplacedWhole.contains(keyPath),
                  let existing = merged[key] as? [String: Any],
                  let nested = value as? [String: Any] {
            merged[key] = mergeSandboxBlock(base: existing, option: nested, path: keyPath)
        } else {
            merged[key] = value
        }
    }
    return merged
}

/// Drops repeated strings; other entries, such as credential objects, are all kept.
private func combineSandboxLists(_ base: [Any], _ option: [Any]) -> [Any] {
    // Compared as bytes: String equality treats NFC and NFD spellings as the
    // same, but on Linux they can name different files.
    var seen: Set<[UInt8]> = []
    return (base + option).filter { entry in
        guard let string = entry as? String else { return true }
        return seen.insert(Array(string.utf8)).inserted
    }
}

/// Whether a JSON value is the boolean `true` (and not the number 1).
private func isJSONTrue(_ value: Any?) -> Bool {
    guard let value else { return false }
    return (try? JSONValue(any: value))?.boolValue == true
}
