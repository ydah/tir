import Foundation

extension Engine {
    public static func configured(directory: URL = Settings.directory) -> Engine {
        let dictionary = directory.appending(path: "dictionary.bin")
        let user = directory.appending(path: "user.tsv")
        let mainURL = FileManager.default.fileExists(atPath: dictionary.path) ? dictionary : Bundle.main.url(forResource: "dictionary", withExtension: "bin")
        let userURL = FileManager.default.fileExists(atPath: user.path) ? user : nil
        return (try? Engine(dictionary: mainURL, userDictionary: userURL))
            ?? (try? Engine(dictionary: mainURL, userDictionary: nil))
            ?? Engine()
    }
}
