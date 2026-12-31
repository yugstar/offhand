import AppKit

MainActor.assumeIsolated {
    let application = NSApplication.shared   // first: a menu bar item made before it ends the app
    application.setActivationPolicy(.accessory)
    let app = App()
    application.delegate = app
    withExtendedLifetime(app) { application.run() }
}
