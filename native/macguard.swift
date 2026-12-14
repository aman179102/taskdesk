// Taskdesk Mac guard helper: asks the person at this Mac to approve a request of the Taskdesk server, with Touch ID
// (or the Mac's password). Started by the service (server/macguardmac.ts), one request at a time; SIGTERM closes it.
//
//   taskdesk-guard --title T --info I [--window M]     a Mac request: the dialog has "Approval lasts" (every time,
//                                                      15 min … 24 h), M (minutes) preselected
//   taskdesk-guard --title T --info I --confirm B      a step of the person here (the Mac guard on or off, forget
//                                                      the iPhone): button B, then Touch ID; no "Approval lasts"
//
// Prints one JSON line: {"ok":true,"minutes":M} or {"ok":false}. The decision happens here,
// on this Mac: the server only learns the answer, it cannot make one.
import AppKit
import Foundation
import LocalAuthentication

setvbuf(stdout, nil, _IOLBF, 0)
signal(SIGTERM) { _ in
  print("{\"ok\":false}")
  exit(0)
}

var title = "Taskdesk"
var info = ""
var window = 120
var confirm: String?
var args = CommandLine.arguments.dropFirst().makeIterator()
while let a = args.next() {
  switch a {
  case "--title": title = args.next() ?? title
  case "--info": info = args.next() ?? info
  case "--window": window = Int(args.next() ?? "") ?? window
  case "--confirm": confirm = args.next()
  default: break
  }
}

let windows: [(minutes: Int, label: String)] = [
  (0, "Only this step"), (15, "15 minutes"), (60, "1 hour"), (120, "2 hours"), (240, "4 hours"), (480, "8 hours"), (1440, "24 hours"),
]

func done(_ ok: Bool, _ minutes: Int? = nil) -> Never {
  if ok, let minutes { print("{\"ok\":true,\"minutes\":\(minutes)}") } else { print(ok ? "{\"ok\":true}" : "{\"ok\":false}") }
  exit(0)
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
app.activate(ignoringOtherApps: true)

// Show macOS's native Touch ID (or Mac password) sheet directly — no extra NSAlert click beforehand.
let step = title.replacingOccurrences(of: "Taskdesk: ", with: "").replacingOccurrences(of: "?", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
let windowLabel = windows.first { $0.minutes == window }?.label ?? "\(window) minutes"
let head: String
if confirm != nil {
  head = step.isEmpty ? "confirm this Taskdesk change" : step.prefix(1).lowercased() + String(step.dropFirst())
} else if window == 0 {
  head = "let the Taskdesk server run this step on this Mac"
} else {
  head = "open this Mac to the Taskdesk server for \(windowLabel)"
}
let detailLines = info
  .split(separator: "\n", omittingEmptySubsequences: true)
  .map { $0.trimmingCharacters(in: .whitespaces) }
  .filter { !$0.isEmpty }
  .prefix(4)
let detail = detailLines.joined(separator: "\n")
let fullReason = detail.isEmpty ? head : "\(head)\n\n\(detail)"
let reason = fullReason.count > 420 ? String(fullReason.prefix(419)) + "…" : fullReason

let ctx = LAContext()
ctx.localizedReason = reason
ctx.localizedCancelTitle = confirm == nil ? "Deny" : "Cancel"
var result: (ok: Bool, error: Error?)?
ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { ok, error in
  DispatchQueue.main.async { result = (ok, error) }
}
while result == nil { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
if result?.ok == true { done(true, confirm == nil ? window : nil) }
done(false)
