import AppTrackingTransparency
import Flutter
import Foundation

public final class SuperMacawPlugin: NSObject, FlutterPlugin {
    public static func register(with registrar: FlutterPluginRegistrar) {
        let channel = FlutterMethodChannel(name: "com.supermacaw/flutter", binaryMessenger: registrar.messenger())
        registrar.addMethodCallDelegate(SuperMacawPlugin(), channel: channel)
    }

    public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        switch call.method {
        case "authorize":
            guard let purpose = Bundle.main.object(forInfoDictionaryKey: "NSUserTrackingUsageDescription") as? String,
                  !purpose.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                result(FlutterError(code: "configuration", message: "Add the tracking purpose in Info.plist.", details: nil))
                return
            }
            ATTrackingManager.requestTrackingAuthorization { status in
                DispatchQueue.main.async { result(status == .authorized) }
            }
        case "authorized":
            result(ATTrackingManager.trackingAuthorizationStatus == .authorized)
        case "installation":
            guard ATTrackingManager.trackingAuthorizationStatus == .authorized else {
                result(FlutterError(code: "consent", message: "Tracking authorization required.", details: nil))
                return
            }
            guard let scope = call.arguments as? String,
                  scope.range(of: "^(test|live)-smpk_[a-f0-9]{48}$", options: .regularExpression) != nil else {
                result(FlutterError(code: "configuration", message: "Invalid application key.", details: nil))
                return
            }
            do { result(try Installation.load(scope)) }
            catch { result(FlutterError(code: "storage", message: "Storage unavailable.", details: nil)) }
        case "uuid":
            result(UUID().uuidString.lowercased())
        default:
            result(FlutterMethodNotImplemented)
        }
    }
}

private enum Installation {
    private static let lock = NSLock()

    static func load(_ scope: String) throws -> String {
        let support = try FileManager.default.url(for: .applicationSupportDirectory,
                                                  in: .userDomainMask, appropriateFor: nil, create: true)
        return try load(scope, in: support)
    }

    static func load(_ scope: String, in support: URL) throws -> String {
        lock.lock()
        defer { lock.unlock() }
        let manager = FileManager.default
        var directory = support.appendingPathComponent("SuperMacaw", isDirectory: true)
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        #if os(iOS)
        var flags = URLResourceValues()
        flags.isExcludedFromBackup = true
        try directory.setResourceValues(flags)
        #endif
        let file = directory.appendingPathComponent(scope + ".uuid")
        if manager.fileExists(atPath: file.path) {
            let stored = try String(contentsOf: file, encoding: .utf8)
            guard UUID(uuidString: stored) != nil else { throw CocoaError(.fileReadCorruptFile) }
            return stored.lowercased()
        }
        let id = UUID().uuidString.lowercased()
        var options = Data.WritingOptions.atomic
        #if os(iOS)
        options.insert(.completeFileProtectionUntilFirstUserAuthentication)
        #endif
        try Data(id.utf8).write(to: file, options: options)
        return id
    }
}
