import AppKit
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let cfg = Settings.shared
    var world: World!
    var statusItem: NSStatusItem!

    func applicationDidFinishLaunching(_ notification: Notification) {
        GiftBox.ensureFolder()
        world = World()
        world.start()

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.image = DogArt.menuBarImage()
        statusItem.button?.toolTip = cfg.name
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            self?.world.layoutScreen()
        }
    }

    // MARK: menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let name = cfg.name

        let header = NSMenuItem(title: "\(name) \(world.dog.mode.rawValue)", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        menu.addItem(.separator())

        menu.addItem(item("Give \(name) a Treat", #selector(giveTreat)))
        menu.addItem(item(world.ball == nil ? "Play Fetch" : "Put the Ball Away", #selector(toggleBall)))
        menu.addItem(item("Call \(name)", #selector(callDog)))
        menu.addItem(item("Zoomies!", #selector(zoomies)))
        menu.addItem(item("Nap Time", #selector(nap)))
        menu.addItem(item(world.focusActive ? "Put the Focus Timer Away" : "Focus Timer", #selector(toggleFocus)))
        menu.addItem(.separator())

        menu.addItem(submenu("Coat", Coat.allCases.map { ($0.title, $0.rawValue, $0 == cfg.coat) }, #selector(setCoat(_:))))
        menu.addItem(submenu("Outfit", Outfit.allCases.map { ($0.title, $0.rawValue, $0 == cfg.outfit) }, #selector(setOutfit(_:))))
        menu.addItem(submenu("Size", DogSize.allCases.map { ($0.title, $0.rawValue, $0 == cfg.size) }, #selector(setSize(_:))))
        menu.addItem(submenu("Timer Style", TimerStyle.allCases.map { ($0.title, $0.rawValue, $0 == cfg.timerStyle) }, #selector(setTimerStyle(_:))))
        menu.addItem(submenu("Mischief", Mischief.allCases.map { ($0.title, $0.rawValue, $0 == cfg.mischief) }, #selector(setMischief(_:))))
        menu.addItem(.separator())

        menu.addItem(item("Sounds", #selector(toggleSounds), on: cfg.sounds))
        menu.addItem(item("Paw Prints", #selector(togglePawPrints), on: cfg.pawPrints))
        menu.addItem(item("Bring Gifts", #selector(toggleGifts), on: cfg.gifts))
        menu.addItem(item("Eyesight Reminders", #selector(toggleEyesight), on: cfg.eyesight))
        let steal = item("Steal the Cursor", #selector(toggleSteal), on: cfg.stealCursor && cfg.mischief != .angel)
        if cfg.mischief == .angel { steal.action = nil }
        menu.addItem(steal)
        menu.addItem(.separator())

        menu.addItem(item("Rename \(name)…", #selector(rename)))
        menu.addItem(item("Open Gifts Folder", #selector(openGifts)))
        let clean = item("Clean Up Notes", #selector(cleanUp))
        if world.gifts.isEmpty { clean.action = nil }
        menu.addItem(clean)
        if #available(macOS 13.0, *) {
            menu.addItem(item("Open at Login", #selector(toggleLogin), on: SMAppService.mainApp.status == .enabled))
        }
        menu.addItem(.separator())
        menu.addItem(item("About \(name)", #selector(about)))
        menu.addItem(item("Send \(name) Home (Quit)", #selector(quit), key: "q"))
    }

    private func item(_ title: String, _ action: Selector, on: Bool? = nil, key: String = "") -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
        i.target = self
        if let on = on { i.state = on ? .on : .off }
        return i
    }

    private func submenu(_ title: String, _ options: [(String, String, Bool)], _ action: Selector) -> NSMenuItem {
        let parent = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let sub = NSMenu()
        for (label, value, on) in options {
            let i = NSMenuItem(title: label, action: action, keyEquivalent: "")
            i.target = self
            i.representedObject = value
            i.state = on ? .on : .off
            sub.addItem(i)
        }
        parent.submenu = sub
        return parent
    }

    // MARK: actions

    @objc func giveTreat() { world.giveTreat() }
    @objc func toggleBall() { world.toggleBall() }
    @objc func callDog() { world.callDog() }
    @objc func zoomies() { world.startZoomies() }
    @objc func nap() { world.startNap() }
    @objc func toggleFocus() { world.toggleFocusTimer() }

    @objc func setCoat(_ sender: NSMenuItem) {
        if let v = sender.representedObject as? String, let c = Coat(rawValue: v) { cfg.coat = c }
    }

    @objc func toggleEyesight() {
        cfg.eyesight.toggle()
        world.eyesightToggled()
    }

    @objc func setTimerStyle(_ sender: NSMenuItem) {
        if let v = sender.representedObject as? String, let t = TimerStyle(rawValue: v) {
            cfg.timerStyle = t
            world.focus?.redraw()
        }
    }

    @objc func setOutfit(_ sender: NSMenuItem) {
        if let v = sender.representedObject as? String, let o = Outfit(rawValue: v) { cfg.outfit = o }
    }

    @objc func setSize(_ sender: NSMenuItem) {
        if let v = sender.representedObject as? String, let s = DogSize(rawValue: v) {
            cfg.size = s
            world.extraDirty.append(world.view.bounds)
        }
    }

    @objc func setMischief(_ sender: NSMenuItem) {
        if let v = sender.representedObject as? String, let m = Mischief(rawValue: v) {
            cfg.mischief = m
            world.mischiefChanged()
        }
    }

    @objc func toggleSounds() { cfg.sounds.toggle() }
    @objc func togglePawPrints() { cfg.pawPrints.toggle() }
    @objc func toggleGifts() { cfg.gifts.toggle() }
    @objc func toggleSteal() { cfg.stealCursor.toggle() }
    @objc func cleanUp() { world.cleanUpGifts() }

    @objc func rename() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Rename \(cfg.name)"
        alert.informativeText = "What should your dog be called?"
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 220, height: 24))
        field.stringValue = cfg.name
        alert.accessoryView = field
        alert.addButton(withTitle: "Rename")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        if alert.runModal() == .alertFirstButtonReturn {
            let name = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if !name.isEmpty {
                cfg.name = String(name.prefix(24))
                statusItem.button?.toolTip = cfg.name
                world.say("i'm \(cfg.name)!", 2)
            }
        }
    }

    @objc func openGifts() {
        GiftBox.ensureFolder()
        NSWorkspace.shared.open(GiftBox.folder)
    }

    @objc func toggleLogin() {
        guard #available(macOS 13.0, *) else { return }
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled {
                try service.unregister()
            } else {
                try service.register()
            }
        } catch {
            NSApp.activate(ignoringOtherApps: true)
            let alert = NSAlert()
            alert.messageText = "Couldn't change Open at Login"
            alert.informativeText = "\(error.localizedDescription)\n\nYou can add the app yourself in System Settings > General > Login Items."
            alert.runModal()
        }
    }

    @objc func about() {
        NSApp.activate(ignoringOtherApps: true)
        let credits = NSAttributedString(string: "A weenie dog who lives on your desktop.\nClick for belly rubs, drag to pick up, throw the ball to play fetch.")
        NSApp.orderFrontStandardAboutPanel(options: [.applicationName: cfg.name, .credits: credits])
    }

    @objc func quit() { NSApp.terminate(nil) }
}

let args = CommandLine.arguments
if args.count >= 4, args[1] == "--render-icon" {
    DogArt.renderIcon(to: args[2], size: Int(args[3]) ?? 512)
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
