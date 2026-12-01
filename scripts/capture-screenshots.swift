#!/usr/bin/env swift
import AppKit
import ApplicationServices

struct CaptureError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

func attribute<T>(_ node: AXUIElement, _ key: String) -> T? {
    var result: CFTypeRef?
    guard AXUIElementCopyAttributeValue(node, key as CFString, &result) == .success else { return nil }
    return result as? T
}

func find(_ node: AXUIElement, role: String, label: String? = nil) -> AXUIElement? {
    let nodeRole: String? = attribute(node, kAXRoleAttribute)
    let labels: [String] = [kAXTitleAttribute, kAXDescriptionAttribute, kAXHelpAttribute, kAXValueAttribute].compactMap { attribute(node, $0) }
    if nodeRole == role && (label.map(labels.contains) ?? true) { return node }
    let children: [AXUIElement] = attribute(node, kAXChildrenAttribute) ?? []
    for child in children {
        if let match = find(child, role: role, label: label) { return match }
    }
    return nil
}

func wait<T>(_ description: String, for read: () -> T?) throws -> T {
    for _ in 0..<120 {
        if let value = read() { return value }
        Thread.sleep(forTimeInterval: 0.1)
    }
    throw CaptureError("Could not find " + description)
}

func press(_ element: AXUIElement) throws {
    guard AXUIElementPerformAction(element, kAXPressAction as CFString) == .success else {
        throw CaptureError("Could not press the requested control.")
    }
}

func capture(_ window: AXUIElement, pid: pid_t, to path: String) throws {
    guard let pos: AXValue = attribute(window, kAXPositionAttribute),
          let size: AXValue = attribute(window, kAXSizeAttribute) else {
        throw CaptureError("Could not read the window bounds.")
    }
    var origin = CGPoint.zero
    var dimensions = CGSize.zero
    AXValueGetValue(pos, .cgPoint, &origin)
    AXValueGetValue(size, .cgSize, &dimensions)
    let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], 0) as? [[String: Any]] ?? []
    for item in windows where item[kCGWindowOwnerPID as String] as? pid_t == pid {
        guard let bounds = item[kCGWindowBounds as String] as? NSDictionary,
              let rect = CGRect(dictionaryRepresentation: bounds),
              abs(rect.minX - origin.x) < 2, abs(rect.minY - origin.y) < 2,
              abs(rect.width - dimensions.width) < 2, abs(rect.height - dimensions.height) < 2,
              let id = item[kCGWindowNumber as String] as? Int else { continue }
        let capture = Process()
        capture.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        capture.arguments = ["-x", "-o", "-l", String(id), path]
        try capture.run()
        capture.waitUntilExit()
        guard capture.terminationStatus == 0 else { throw CaptureError("Window capture failed. Check Screen Recording permission for your terminal.") }
        return
    }
    throw CaptureError("Could not match the TartDesk window to a visible window.")
}

func run() throws {
    guard AXIsProcessTrusted(), CGPreflightScreenCaptureAccess() else {
        throw CaptureError("Allow Accessibility and Screen Recording for your terminal.")
    }
    let files = FileManager.default
    let library = files.temporaryDirectory.appendingPathComponent("TartDesk-capture-" + UUID().uuidString)
    try files.createDirectory(at: library, withIntermediateDirectories: true)
    defer { try? files.removeItem(at: library) }
    var environment = ProcessInfo.processInfo.environment
    environment["TART_HOME"] = library.path
    for name in ["linux-dev", "linux-staging"] {
        let tart = Process()
        tart.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        tart.arguments = ["tart", "create", name, "--linux", "--disk-size", "20"]
        tart.environment = environment
        try tart.run()
        tart.waitUntilExit()
        guard tart.terminationStatus == 0 else { throw CaptureError("Could not create sample VM " + name) }
    }

    let app = Process()
    let bundlePath = CommandLine.arguments.dropFirst().first ?? "/Applications/TartDesk.app"
    guard let binary = Bundle(path: bundlePath)?.executableURL else { throw CaptureError("Missing app at " + bundlePath) }
    app.executableURL = binary
    app.environment = environment
    try app.run()
    defer {
        if app.isRunning { app.terminate(); app.waitUntilExit() }
    }
    let root = AXUIElementCreateApplication(app.processIdentifier)
    let window = try wait("VM library") {
        let windows: [AXUIElement] = attribute(root, kAXWindowsAttribute) ?? []
        return windows.first { find($0, role: kAXStaticTextRole, label: "linux-dev") != nil }
    }
    let edit = try wait("Edit VM settings button") { find(window, role: kAXButtonRole, label: "Edit VM settings") }
    let directory = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("docs/screenshots")
    try files.createDirectory(at: directory, withIntermediateDirectories: true)
    Thread.sleep(forTimeInterval: 0.5)
    try capture(window, pid: app.processIdentifier, to: directory.appendingPathComponent("library.png").path)
    try press(edit)
    let sheet = try wait("Edit VM Settings sheet") { find(window, role: kAXSheetRole) }
    Thread.sleep(forTimeInterval: 0.5)
    try capture(sheet, pid: app.processIdentifier, to: directory.appendingPathComponent("vm-settings.png").path)
}

do { try run() } catch {
    FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8))
    exit(1)
}
