import Foundation

extension Engine {
    public static func configured(directory: URL = Settings.directory) -> Engine {
        let dictionary = directory.appending(path: "dictionary.bin")
        let user = directory.appending(path: "user.tsv")
        let customURL = FileManager.default.fileExists(atPath: dictionary.path) ? dictionary : nil
        let bundledURL = Bundle.main.url(forResource: "dictionary", withExtension: "bin")
        let userURL = FileManager.default.fileExists(atPath: user.path) ? user : nil
        for mainURL in [customURL, bundledURL].compactMap({ $0 }) {
            if let engine = try? Engine(dictionary: mainURL, userDictionary: userURL) {
                return engine
            }
            if userURL != nil, let engine = try? Engine(dictionary: mainURL, userDictionary: nil) {
                return engine
            }
        }
        return (try? Engine(dictionary: nil, userDictionary: userURL)) ?? Engine()
    }
}
