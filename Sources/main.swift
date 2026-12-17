import Cocoa

// Each module owns one menu bar item. To add a service, write a module like
// ClaudeModule.swift and start it below.
final class AppDelegate: NSObject, NSApplicationDelegate {
    var claude: ClaudeModule?
    var openai: OpenAIModule?

    func applicationDidFinishLaunching(_ n: Notification) {
        claude = ClaudeModule(); claude?.start()
        openai = OpenAIModule(); openai?.start()
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
