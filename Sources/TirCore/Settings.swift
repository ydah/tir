import Foundation

public struct Settings: Decodable, Sendable {
    public var excludedApps: [String]?
    public var live: Bool?
    public var autoCommit: Bool?
    public var englishBias: [String: Int]?
    public var reconversionApps: [String]?
    public var neural: Bool?
    public var idleSearch: Bool?
    public var sessionLearning: Bool?
    public var keys: [String: String]?

    public init(excludedApps: [String] = []) {
        self.excludedApps = excludedApps
    }

    public static let directory = URL.applicationSupportDirectory.appending(path: "tir")

    public func allows(_ id: String?, secure: Bool, privateMode: Bool) -> Bool {
        guard let id, !id.isEmpty, !secure, !privateMode else { return false }
        return !(excludedApps ?? []).contains(id)
    }
}
