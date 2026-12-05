import AppKit
import PerchCore
import PerchUI

/// Links Perch with the "Perch for Brave" extension.
///
/// Brave starts `Perch chrome-extension://<id>/` as a native messaging host. In that mode
/// (`BrowserHost.run`) Perch shows no UI: it relays messages between the extension (stdin/stdout,
/// length-prefixed JSON) and the running Perch app (distributed notifications).
enum BrowserBridge {
    static let update = Notification.Name("local.perch.browser.update")
    static let command = Notification.Name("local.perch.browser.command")
    static let hello = Notification.Name("local.perch.browser.hello")
    static let hostName = "local.perch.browser"
    static let extensionID = "agghoelhdgfehphjcagognifnggpamoa"

    /// True when this process was started by the browser as the messaging host.
    static var isHostLaunch: Bool {
        CommandLine.arguments.dropFirst().contains { $0.hasPrefix("chrome-extension://") }
    }

    /// Sends a command to the extension (through whichever host process is running).
    static func send(_ cmd: BrowserCommand) {
        DistributedNotificationCenter.default().postNotificationName(
            command, object: nil, userInfo: ["json": String(decoding: cmd.json, as: UTF8.self)], deliverImmediately: true)
    }

    // MARK: Setup (runs in the app at launch)

    static let braveBundleID = "com.brave.Browser"
    static let extensionsPage = "brave://extensions"

    /// Opens Brave on its extensions page. Brave ignores its own pages when asked through a plain "open",
    /// so Perch asks it over AppleScript (macOS asks once to let Perch control Brave). If that's declined or
    /// fails, Brave is brought forward with the address copied to paste. The script runs off the main thread
    /// (it waits for the permission prompt and for Brave to launch), and `completion` runs on the main thread.
    @MainActor static func openExtensionsPage(completion: @escaping @MainActor (BraveOpenResult) -> Void) {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: braveBundleID) else {
            completion(.notInstalled); return
        }
        let source = """
            tell application id "\(braveBundleID)"
                activate
                if (count of windows) = 0 then make new window
                tell front window to make new tab with properties {URL:"\(extensionsPage)"}
            end tell
            """
        DispatchQueue.global(qos: .userInitiated).async {
            var error: NSDictionary?
            let script = NSAppleScript(source: source)
            script?.executeAndReturnError(&error)
            let opened = script != nil && error == nil
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    if opened { completion(.opened); return }
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(extensionsPage, forType: .string)
                    NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
                    completion(.copiedAddress)
                }
            }
        }
    }

    /// The extension folder, if it's in place.
    static var preparedExtensionFolder: URL? {
        FileManager.default.fileExists(atPath: extensionFolder.appendingPathComponent("manifest.json").path) ? extensionFolder : nil
    }

    static var extensionFolder: URL {
        PlannerFile.defaultURL.deletingLastPathComponent().appendingPathComponent("BraveExtension", isDirectory: true)
    }

    /// Copies the extension next to Perch's data and registers the messaging host with Brave
    /// (and Chrome, if present). Only the extension's fixed ID may use it.
    static func install() {
        let fm = FileManager.default
        if let src = Bundle.main.resourceURL?.appendingPathComponent("BraveExtension"), fm.fileExists(atPath: src.path) {
            try? fm.createDirectory(at: extensionFolder, withIntermediateDirectories: true)
            for name in (try? fm.contentsOfDirectory(atPath: src.path)) ?? [] {
                let to = extensionFolder.appendingPathComponent(name)
                try? fm.removeItem(at: to)
                try? fm.copyItem(at: src.appendingPathComponent(name), to: to)
            }
        }
        guard let exe = Bundle.main.executablePath else { return }
        let manifest: [String: Any] = [
            "name": hostName, "description": "Perch", "path": exe, "type": "stdio",
            "allowed_origins": ["chrome-extension://\(extensionID)/"],
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted]) else { return }
        let support = fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        for browser in ["BraveSoftware/Brave-Browser", "Google/Chrome"] {
            let dir = support.appendingPathComponent(browser)
            guard fm.fileExists(atPath: dir.path) else { continue }
            let hosts = dir.appendingPathComponent("NativeMessagingHosts", isDirectory: true)
            try? fm.createDirectory(at: hosts, withIntermediateDirectories: true)
            try? data.write(to: hosts.appendingPathComponent("\(hostName).json"), options: .atomic)
        }
    }
}

/// The messaging-host process: stdin → app, app → stdout. Never returns.
enum BrowserHost {
    static func run() -> Never {
        DistributedNotificationCenter.default().postNotificationName(BrowserBridge.hello, object: nil, userInfo: nil,
                                                                    deliverImmediately: true)
        // Commands from the app → the extension.
        DistributedNotificationCenter.default().addObserver(forName: BrowserBridge.command, object: nil, queue: .main) { note in
            if let s = note.userInfo?["json"] as? String { write(Data(s.utf8)) }
        }
        // Messages from the extension → the app. Brave closes stdin when the extension disconnects.
        Thread.detachNewThread {
            let input = FileHandle.standardInput
            while true {
                guard let head = try? input.read(upToCount: 4), head.count == 4 else { exit(0) }
                let length = Int(UInt32(head[0]) | UInt32(head[1]) << 8 | UInt32(head[2]) << 16 | UInt32(head[3]) << 24)
                guard length > 0, length < 1_000_000,
                      let body = try? input.read(upToCount: length), body.count == length else { exit(0) }
                DistributedNotificationCenter.default().postNotificationName(
                    BrowserBridge.update, object: nil, userInfo: ["json": String(decoding: body, as: UTF8.self)],
                    deliverImmediately: true)
            }
        }
        RunLoop.main.run()
        exit(0)
    }

    static func write(_ body: Data) {
        let n = UInt32(body.count)
        let head = Data([UInt8(n & 0xFF), UInt8(n >> 8 & 0xFF), UInt8(n >> 16 & 0xFF), UInt8(n >> 24 & 0xFF)])
        FileHandle.standardOutput.write(head + body)
    }
}
