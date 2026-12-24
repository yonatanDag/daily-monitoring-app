import Foundation

/// Finds the App Group that was really granted to this process.
///
/// A sideloading tool signs with the person's own team and renames the group, for example
/// to `<group>.<team id>`. The requested name is therefore only the last thing to try.
struct AppGroup: Equatable, Sendable {
    let identifier: String
    let container: URL

    static func granted(in bundle: Bundle = .main) -> AppGroup? {
        let candidates = candidates(
            requested: bundle.object(forInfoDictionaryKey: "AppGroupID") as? String,
            // AltStore and SideStore write the granted groups here, in the app and in the widget.
            fromTool: bundle.object(forInfoDictionaryKey: "ALTAppGroups") as? [String] ?? [],
            fromProfile: bundle.url(forResource: "embedded", withExtension: "mobileprovision")
                .flatMap { try? Data(contentsOf: $0) }
                .map(groups(inProfile:)) ?? []
        )
        for identifier in candidates {
            // Returns nil when the signature does not grant this group.
            if let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier) {
                return AppGroup(identifier: identifier, container: url)
            }
        }
        return nil
    }

    /// The app and the widget must choose the same group, so the order depends only on the names.
    static func candidates(requested: String?, fromTool: [String], fromProfile: [String]) -> [String] {
        let known = Set(fromTool + fromProfile)
        guard let requested else { return known.sorted() }
        let renamed = known.filter { $0.hasPrefix(requested + ".") }.sorted()
        let others = known.subtracting(renamed).subtracting([requested]).sorted()
        return renamed + [requested] + others
    }

    /// A provisioning profile is a signed envelope with a readable property list inside.
    static func groups(inProfile data: Data) -> [String] {
        guard let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex),
              let plist = try? PropertyListSerialization.propertyList(
                from: Data(data[start.lowerBound..<end.upperBound]), format: nil) as? [String: Any],
              let entitlements = plist["Entitlements"] as? [String: Any]
        else { return [] }
        return entitlements["com.apple.security.application-groups"] as? [String] ?? []
    }
}
