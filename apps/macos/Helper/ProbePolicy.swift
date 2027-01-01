import Foundation

enum ProbePolicy {
    static func permits(user: uid_t, console: uid_t, owner: uid_t) -> Bool {
        user != 0 && user == console && user == owner
    }

    static func matches(_ requested: String, file: stat) -> Bool {
        guard file.st_uid == 0, file.st_nlink == 1,
            file.st_mode & mode_t(S_IFMT) == mode_t(S_IFREG), file.st_mode & 0o077 == 0,
            file.st_size > 0, file.st_size <= 16 * 1024 * 1024
        else { return false }

        // Same fields and units as xray_status.config_identity, including in-place changes.
        let modified = file.st_mtimespec.tv_sec * 1_000_000_000 + file.st_mtimespec.tv_nsec
        let changed = file.st_ctimespec.tv_sec * 1_000_000_000 + file.st_ctimespec.tv_nsec

        return requested == "\(file.st_dev):\(file.st_ino):\(file.st_size):\(modified):\(changed)"
    }

    static func isManaged(_ data: Data) -> Bool {
        guard let config = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let api = config["api"] as? [String: Any], api["tag"] as? String == "sbx-api",
            let routing = config["routing"] as? [String: Any],
            let balancers = routing["balancers"] as? [[String: Any]]
        else { return false }

        return balancers.contains { $0["tag"] as? String == "auto" }
    }
}
