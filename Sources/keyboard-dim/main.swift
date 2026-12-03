import Foundation
import KeyboardDimCore

let version = "0.1.0"
let serviceLabel = "io.github.vesely.keyboard-dim"
// Current Homebrew names services sh.brew.<formula>, older versions homebrew.mxcl.<formula>.
let homebrewLabels = ["sh.brew.keyboard-dim", "homebrew.mxcl.keyboard-dim"]

let usage = """
keyboard-dim \(version)
Turns off the MacBook keyboard backlight while the screen brightness is at its
minimum, and restores it when you raise the brightness again.

Usage:
  keyboard-dim run                       Run in the foreground (this is what the service runs)
  keyboard-dim status                    Show screen and keyboard brightness and the service state
  keyboard-dim service install           Start at login (for installs without Homebrew)
  keyboard-dim service uninstall         Stop and remove that login service
  keyboard-dim --version
  keyboard-dim --help

Installed with Homebrew? Use `brew services start keyboard-dim` instead of `service install`.
"""

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("keyboard-dim: \(message)\n".utf8))
    exit(1)
}

func log(_ message: String) {
    FileHandle.standardError.write(Data("\(Date().ISO8601Format()) \(message)\n".utf8))
}

func percent(_ level: Float) -> String { "\(Int((level * 100).rounded()))%" }

// MARK: - run

func run() -> Never {
    // Two instances would both save and restore the same backlight.
    let lockPath = (NSTemporaryDirectory() as NSString).appendingPathComponent("keyboard-dim.lock")
    let lock = open(lockPath, O_CREAT | O_RDWR | O_NOFOLLOW, 0o600)
    guard lock >= 0 else { fail("cannot open the lock file \(lockPath).") }
    guard flock(lock, LOCK_EX | LOCK_NB) == 0 else { fail("another keyboard-dim is already running.") }

    let controller: Controller
    do {
        controller = Controller(
            display: try BuiltInDisplay(),
            keyboard: try BuiltInKeyboard(),
            store: DefaultsLevelStore(domain: serviceLabel)
        )
    } catch {
        fail("\(error)")
    }

    func report(_ event: Event?) {
        guard let event else { return }
        switch event {
        case .dimmed(let previous): log("screen at minimum, keyboard off (was \(percent(previous)))")
        case .restored(let level): log("keyboard restored to \(percent(level))")
        case .leftAsIs(let current): log("keyboard already at \(percent(current)), left as is")
        }
    }

    let signalSources = [SIGTERM, SIGINT, SIGHUP].map { signalNumber in
        signal(signalNumber, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: signalNumber, queue: .main)
        source.setEventHandler {
            report(controller.restoreIfNeeded())
            exit(0)
        }
        source.resume()
        return source
    }

    log("keyboard-dim \(version) started")
    let timer = Timer(timeInterval: 0.4, repeats: true) { _ in report(controller.tick()) }
    timer.tolerance = 0.1
    RunLoop.main.add(timer, forMode: .common)
    withExtendedLifetime(signalSources) { RunLoop.main.run() }
    exit(0)
}

// MARK: - service

let launchAgentURL = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/LaunchAgents/\(serviceLabel).plist")
let logURL = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/Logs/keyboard-dim.log")

@discardableResult
func launchctl(_ arguments: String...) -> (status: Int32, output: String) {
    let process = Process()
    let pipe = Pipe()
    process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
    process.arguments = arguments
    process.standardOutput = pipe
    process.standardError = pipe
    do { try process.run() } catch { return (-1, "") }
    let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    process.waitUntilExit()
    return (process.terminationStatus, output)
}

let domain = "gui/\(getuid())"
let serviceTarget = "\(domain)/\(serviceLabel)"

/// nil when the job isn't loaded, otherwise whether its process is running.
func jobRunning(_ label: String) -> Bool? {
    let result = launchctl("print", "\(domain)/\(label)")
    return result.status == 0 ? result.output.contains("state = running") : nil
}

func isLoaded(_ label: String) -> Bool { jobRunning(label) != nil }
var isHomebrewServiceLoaded: Bool { homebrewLabels.contains(where: isLoaded) }

func installService() {
    if isHomebrewServiceLoaded {
        fail("already set up as a Homebrew service. Use `brew services` to manage it.")
    }
    guard let executable = Bundle.main.executablePath else { fail("cannot find the keyboard-dim binary path.") }
    // launchd runs this binary at every login, so other users must not be able to replace it:
    // neither the file nor any directory above it may be writable by others (unless sticky, like /tmp).
    var url = URL(fileURLWithPath: executable).resolvingSymlinksInPath()
    while true {
        var info = stat()
        guard stat(url.path, &info) == 0 else { fail("cannot check \(url.path).") }
        if info.st_mode & S_IWOTH != 0 && info.st_mode & S_ISVTX == 0 {
            fail("\(url.path) is writable by other users. Install keyboard-dim first, e.g. with `sudo make install`.")
        }
        if url.path == "/" { break }
        url.deleteLastPathComponent()
    }

    let plist: [String: Any] = [
        "Label": serviceLabel,
        "ProgramArguments": [executable, "run"],
        "RunAtLoad": true,
        "KeepAlive": ["Crashed": true],
        "ProcessType": "Background",
        "StandardErrorPath": logURL.path,
    ]
    do {
        try FileManager.default.createDirectory(at: launchAgentURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: launchAgentURL, options: .atomic)
    } catch {
        fail("cannot write \(launchAgentURL.path): \(error.localizedDescription)")
    }

    // bootout returns before the old job is gone, and bootstrap fails while it is still there.
    launchctl("bootout", serviceTarget)
    for _ in 0..<30 {
        if !isLoaded(serviceLabel) { break }
        usleep(100_000)
    }
    let bootstrap = launchctl("bootstrap", domain, launchAgentURL.path)
    guard bootstrap.status == 0 else {
        try? FileManager.default.removeItem(at: launchAgentURL)
        fail("launchctl could not start the service: \(bootstrap.output.trimmingCharacters(in: .whitespacesAndNewlines))")
    }
    // bootstrap only registers the job; it can still exit right away, e.g. when another instance holds the lock.
    usleep(500_000)
    guard jobRunning(serviceLabel) == true else { fail("the service is installed but exited right away. See \(logURL.path). Once the cause is fixed, it starts at your next login or when you run `keyboard-dim service install` again.") }
    print("keyboard-dim is running and will start at login.")
    print("Log: \(logURL.path)")
}

func uninstallService() {
    let wasInstalled = FileManager.default.fileExists(atPath: launchAgentURL.path) || isLoaded(serviceLabel)
    launchctl("bootout", serviceTarget)
    try? FileManager.default.removeItem(at: launchAgentURL)
    print(wasInstalled ? "keyboard-dim login service removed." : "No keyboard-dim login service was installed.")
    if isHomebrewServiceLoaded {
        print("The Homebrew service is still set up. Stop it with `brew services stop keyboard-dim`.")
    }
}

// MARK: - status

func status() {
    let screen: String
    do {
        screen = try BuiltInDisplay().brightness().map(percent) ?? "no reading (lid closed or no built-in display)"
    } catch {
        screen = "unsupported: \(error)"
    }

    let keyboard: String
    do {
        keyboard = percent(try BuiltInKeyboard().brightness)
    } catch {
        keyboard = "unsupported: \(error)"
    }

    let services = homebrewLabels.map { ($0, "Homebrew service") } + [(serviceLabel, "login service")]
    let states = services.compactMap { label, name in
        jobRunning(label).map { "\(name) \($0 ? "running" : "loaded but not running, see the log")" }
    }

    print("Screen brightness:   \(screen)")
    print("Keyboard backlight:  \(keyboard)")
    print("Service:             \(states.isEmpty ? "not running" : states.joined(separator: "; "))")
}

// MARK: - arguments

let arguments = Array(CommandLine.arguments.dropFirst())

switch arguments.first {
case "run":
    guard arguments.count == 1 else { fail("usage: keyboard-dim run") }
    run()
case "status":
    status()
case "service":
    switch arguments.dropFirst().first {
    case "install": installService()
    case "uninstall": uninstallService()
    default: fail("use `keyboard-dim service install` or `keyboard-dim service uninstall`.")
    }
case "--version", "-v":
    print(version)
case "--help", "-h", nil:
    print(usage)
default:
    fail("unknown command `\(arguments[0])`. See `keyboard-dim --help`.")
}
