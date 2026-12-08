import Foundation
import Security
import SleepStewardShared

/// Reads the signatures `DaemonTakeover` compares.
enum SelfUpdate {
    /// The daemon's executable, resolved once: after an update the same path holds the new file.
    static let executablePath = Bundle.main.executablePath.map { URL(fileURLWithPath: $0).resolvingSymlinksInPath() }

    /// The signature of the file at `url` now.
    static func identity(of url: URL?) -> DaemonTakeover.Identity? {
        guard let code = staticCode(url) else { return nil }
        var info: CFDictionary?
        guard SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
              let info = info as? [String: Any],
              let hash = info[kSecCodeInfoUnique as String] as? Data else { return nil }
        return DaemonTakeover.Identity(cdhash: hash.map { String(format: "%02x", $0) }.joined(),
                                       teamID: info[kSecCodeInfoTeamIdentifier as String] as? String)
    }

    /// The file at `url` is a complete, valid Developer ID build of the daemon by `team`.
    static func isValidDaemon(at url: URL?, team: String) -> Bool {
        guard let code = staticCode(url) else { return false }
        var requirement: SecRequirement?
        let text = ClientRequirement.developerID(appID: SleepStewardID.daemonLabel, team: team)
        guard SecRequirementCreateWithString(text as CFString, [], &requirement) == errSecSuccess,
              let requirement else { return false }
        let flags = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSStrictValidate)
        return SecStaticCodeCheckValidity(code, flags, requirement) == errSecSuccess
    }

    private static func staticCode(_ url: URL?) -> SecStaticCode? {
        guard let url else { return nil }
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess else { return nil }
        return code
    }
}
