import Foundation
import Security

@objc(SBXProbeService) protocol ProbeService {
    // The returned handle is the unprivileged probe's stdout, never the config.
    func testTunnels(_ configID: String, reply: @escaping (FileHandle?, Bool) -> Void)
}

enum ProbeServiceIdentity {
    static let app = "io.github.vahn-gh.sbx"
    static let helper = "io.github.vahn-gh.sbx.helper"
    static let installation = "/Applications/sbx.app"

    static func requirement(for identifier: String) -> String? {
        // Use the actual signature of this process, not a team supplied over XPC.
        var running: SecCode?
        var code: SecStaticCode?
        var information: CFDictionary?
        guard SecCodeCopySelf([], &running) == errSecSuccess, let running,
            SecCodeCopyStaticCode(running, [], &code) == errSecSuccess, let code,
            SecCodeCopySigningInformation(
                code, SecCSFlags(rawValue: kSecCSSigningInformation), &information)
                == errSecSuccess,
            let fields = information as? [String: Any],
            let team = fields[kSecCodeInfoTeamIdentifier as String] as? String,
            team.range(of: "^[A-Z0-9]{10}$", options: .regularExpression) != nil
        else { return nil }

        return "anchor apple generic and identifier \"\(identifier)\""
            + " and certificate leaf[subject.OU] = \"\(team)\""
    }
}
