import AppKit
import InputMethodKit
import OSLog

let logger = Logger()
let bundle = Bundle.main
guard let identifier = bundle.bundleIdentifier,
      let connection = bundle.object(forInfoDictionaryKey: "InputMethodConnectionName") as? String,
      bundle.object(forInfoDictionaryKey: "InputMethodServerControllerClass") as? String
        == NSStringFromClass(InputController.self),
      let server = IMKServer(name: connection, bundleIdentifier: identifier)
else {
    logger.error("Could not start tir. Check the input method bundle and Info.plist.")
    exit(EXIT_FAILURE)
}

logger.notice("tir input method started")
withExtendedLifetime(server) {
    NSApplication.shared.run()
}
