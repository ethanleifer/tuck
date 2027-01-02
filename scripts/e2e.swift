// Drives a built Tuck.app on the real menu bar and checks what the system reports.
// Usage: e2e <Tuck.app> <screenshot dir>. The terminal needs Accessibility and Screen
// Recording. Never touches the pointer or keyboard, and puts Tuck's preferences back.
import AppKit

setbuf(stdout, nil)
let bundle = CommandLine.arguments[1], shots = CommandLine.arguments[2], id = "com.ethanleifer.tuck"
var failures = 0
func check(_ ok: Bool, _ name: String, _ detail: String = "") { print(ok ? "PASS" : "FAIL", name, ok ? "" : detail); if !ok { failures += 1 } }
func wait(_ s: Double) { RunLoop.current.run(until: Date().addingTimeInterval(s)) }
@discardableResult func sh(_ path: String, _ args: String...) -> Int32 {
    let p = Process(); p.executableURL = URL(fileURLWithPath: path); p.arguments = args
    p.standardError = FileHandle.nullDevice; try! p.run(); p.waitUntilExit(); return p.terminationStatus
}
func extras(_ pid: pid_t) -> [CGRect] {
    let e = AXUIElementCreateApplication(pid); AXUIElementSetMessagingTimeout(e, 0.3)
    var bar: CFTypeRef?, kids: CFTypeRef?
    guard AXUIElementCopyAttributeValue(e, "AXExtrasMenuBar" as CFString, &bar) == .success else { return [] }
    AXUIElementCopyAttributeValue(bar as! AXUIElement, "AXChildren" as CFString, &kids)
    return ((kids as? [AXUIElement]) ?? []).map {
        var f: CFTypeRef?; AXUIElementCopyAttributeValue($0, "AXFrame" as CFString, &f)
        var r = CGRect.zero; if let f { AXValueGetValue(f as! AXValue, .cgRect, &r) }; return r
    }
}
func tuckPID() -> pid_t? { NSRunningApplication.runningApplications(withBundleIdentifier: id).first?.processIdentifier }
func chevron() -> CGRect? { tuckPID().flatMap { extras($0).filter { $0.width > 15 && $0.width < 60 }.first } }
/// Other apps' items left of the given x. Ice parks a dead 5000pt spacer; ignore it.
func left(of x: CGFloat) -> Int {
    var count = 0
    for app in NSWorkspace.shared.runningApplications where app.bundleIdentifier != id && app.bundleIdentifier != "com.apple.MenuBarAgent" {
        for frame in extras(app.processIdentifier) where frame.minX > 0 && frame.maxX <= x + 4 && frame.width < 1000 { count += 1 }
    }
    return count
}
func nativeButton() -> Bool {
    NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.MenuBarAgent").flatMap { extras($0.processIdentifier) }.contains { $0.width < 20 }
}
func press() {
    guard let pid = tuckPID() else { return }
    var bar: CFTypeRef?, kids: CFTypeRef?
    AXUIElementCopyAttributeValue(AXUIElementCreateApplication(pid), "AXExtrasMenuBar" as CFString, &bar)
    guard let bar else { return }
    AXUIElementCopyAttributeValue(bar as! AXUIElement, "AXChildren" as CFString, &kids)
    for item in (kids as? [AXUIElement]) ?? [] {
        var label: CFTypeRef?; AXUIElementCopyAttributeValue(item, "AXDescription" as CFString, &label)
        if let label = label as? String, label.hasSuffix("menu bar icons") { AXUIElementPerformAction(item, "AXPress" as CFString) }
    }
}
func attribute(_ e: AXUIElement, _ name: String) -> CFTypeRef? { var v: CFTypeRef?; AXUIElementCopyAttributeValue(e, name as CFString, &v); return v }
func windows() -> [AXUIElement] { tuckPID().flatMap { attribute(AXUIElementCreateApplication($0), "AXWindows") as? [AXUIElement] } ?? [] }
func everything(in e: AXUIElement) -> [AXUIElement] { [e] + ((attribute(e, "AXChildren") as? [AXUIElement]) ?? []).flatMap(everything) }
func window(shows text: String) -> Bool { windows().flatMap(everything).contains { attribute($0, "AXValue") as? String == text } }
func click(_ title: String) {
    let named = windows().flatMap(everything).first { e in ["AXTitle", "AXDescription"].contains { attribute(e, $0) as? String == title } }
    if let named { AXUIElementPerformAction(named, "AXPress" as CFString) } else { check(false, "finds \(title)") }
}
func shotWindow(_ name: String) {
    let list = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] ?? []
    let mine = list.first { $0[kCGWindowOwnerPID as String] as? pid_t == tuckPID() && $0[kCGWindowLayer as String] as? Int == Int(CGWindowLevelForKey(.floatingWindow)) }
    if let number = mine?[kCGWindowNumber as String] as? Int { sh("/usr/sbin/screencapture", "-x", "-o", "-l\(number)", "\(shots)/\(name).png") }
}
func shot(_ name: String, _ h: Int = 39) { let w = Int(NSScreen.screens[0].frame.width); sh("/usr/sbin/screencapture", "-x", "-R\(w / 2),0,\(w / 2),\(h)", "\(shots)/\(name).png") }
func instances() -> Int { NSRunningApplication.runningApplications(withBundleIdentifier: id).count }
func quit() { sh("/usr/bin/pkill", "-x", "Tuck"); wait(0.8) }
func launch() { sh("/usr/bin/open", "-g", bundle); wait(2) }
func pref(_ key: String, _ type: String, _ value: String) { sh("/usr/bin/defaults", "write", id, key, type, value) }

let saved = "\(shots)/preferences.plist"
let hadPreferences = sh("/usr/bin/defaults", "export", id, saved) == 0
quit(); sh("/usr/bin/defaults", "delete", id)
pref("autoTuckDelay", "-float", "2"); launch()
check(chevron() != nil, "first launch shows chevron")
check(window(shows: "Tuck your icons away"), "welcome opens"); shotWindow("1a-try")
press(); wait(1); check(window(shows: "And they’re gone"), "welcome follows the chevron"); shotWindow("1b-gone")
press(); wait(1.8); check(window(shows: "Choose what hides"), "using the chevron moves on"); shotWindow("1c-choose")
wait(2.5); check(chevron().map { left(of: $0.minX) } ?? 0 > 0, "icons stay put during welcome")
click("Continue"); wait(1); check(window(shows: "Tuck is ready"), "offers to open at login"); shotWindow("1d-ready")
click("Start Using Tuck"); wait(0.8); check(windows().isEmpty, "welcome closes")
quit(); launch(); check(windows().isEmpty, "welcome shows once"); quit()

// A slot that is certainly wrong: launching has to find the right one.
pref("slot", "-float", "50"); pref("spacerGeneration", "-int", "\(Int(Date().timeIntervalSince1970))")
pref("welcomed", "-bool", "true"); pref("autoTuckDelay", "-float", "0"); launch(); wait(4)
guard let c = chevron() else { print("FAIL no chevron"); exit(1) }
let before = left(of: c.minX)
check(instances() == 1, "one instance", "\(instances()) running")
check(before > 0, "icons to tuck", "none left of chevron"); shot("2-open")
func expect(tucked: Bool, _ name: String) {
    let n = chevron().map { left(of: $0.minX) } ?? -1
    check(tucked ? n == 0 : n == before, name, "\(n) icons left, expected \(tucked ? 0 : before)")
}
press(); wait(1); expect(tucked: true, "press tucks"); shot("3-tucked")
check(!nativeButton(), "no native « button")
for i in 1...3 { press(); wait(1); expect(tucked: false, "reveals (\(i))"); press(); wait(1); expect(tucked: true, "tucks (\(i))") }
// Mash it: the last press must win.
for _ in 1...5 { press(); wait(0.09) }; wait(1.2); expect(tucked: false, "survives rapid presses")
press(); wait(1); quit(); launch(); wait(0.5); expect(tucked: true, "relaunch stays tucked")
let total = left(of: 10_000) + before
// On a full bar, quitting also makes room for one more.
quit(); wait(0.5); check(left(of: 10_000) >= total, "quitting gives icons back", "\(left(of: 10_000)) of \(total)")
pref("tucked", "-bool", "true"); pref("autoTuckDelay", "-float", "5"); launch(); press(); wait(1); expect(tucked: false, "opens")
wait(6); expect(tucked: true, "tucks itself away (keep the pointer off the menu bar)")
quit()
sh("/usr/bin/defaults", "delete", id)
if hadPreferences { sh("/usr/bin/defaults", "import", id, saved) }
print(failures == 0 ? "ALL PASS" : "\(failures) FAILED"); exit(failures == 0 ? 0 : 1)
