import AppKit
import Combine
import ServiceManagement
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    private var statusItem: NSStatusItem?
    private var window: NSWindow?
    private var keys: Any?
    private var subscriptions = Set<AnyCancellable>()
    // A restored recovery file goes in place before anything reads its file.
    private let restored: Void = AppInfo.isUnitTest ? () : Recovery.prepare()
    // Knows the language, so it comes before everything that has a name.
    private let settings = AppSettings.shared
    private let hub = Hub.shared

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Two copies would overwrite each other's settings.
        if let id = Bundle.main.bundleIdentifier, !AppInfo.isTest, let other = NSRunningApplication.runningApplications(withBundleIdentifier: id).first(where: { $0 != .current }) {
            other.activate(options: [])
            NSApp.terminate(nil)
            return
        }
        SafeStart.begin()
        InstallerDisk.ejectLeftOver()
        makeMainMenu()
        showStatusItem(settings.values.showsMenuIcon)
        // Only what the menus and the menu bar show: a slider that moves must not rebuild them at every step.
        settings.$values.dropFirst().removeDuplicates { $0.language == $1.language && $0.showsMenuIcon == $1.showsMenuIcon
            && $0.menuShowsCount == $1.menuShowsCount && $0.uiAppearance == $1.uiAppearance && $0.developerMode == $1.developerMode }
        .receive(on: DispatchQueue.main).sink { [weak self] new in
            self?.window?.appearance = new.uiAppearance.appearance
            self?.makeMainMenu()
            self?.showStatusItem(new.showsMenuIcon || self?.finishesFirst == true)
            // The setting itself is in values already; showUpdateCount reads it after this change.
            DispatchQueue.main.async { self?.showUpdateCount() }
        }.store(in: &subscriptions)
        // The menu bar shows how many updates there are.
        hub.objectWillChange.merge(with: Updates.shared.objectWillChange).receive(on: DispatchQueue.main).sink { [weak self] _ in
            DispatchQueue.main.async { self?.showUpdateCount(); self?.quitWhenDone() }
        }.store(in: &subscriptions)
        keys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, let window = self.window, event.window === window, window.attachedSheet == nil else { return event }
            // Return and Escape while a letter is still being made (é, Japanese) belong to that letter.
            if (window.firstResponder as? NSTextView)?.hasMarkedText() != true, Search.shared.handle(event.keyCode) { return nil }
            guard !(window.firstResponder is NSText) else { return event }
            return Tour.shared.handle(event) ? nil : event
        }
        // On the main thread, before anything in the background asks whether developer access is on.
        _ = DevAccess.shared
        hub.start()
        Links.shared.start()
        if SafeStart.isOn {
            hub.message = L("Nuviko stopped unexpectedly a few times, so it started without checking for updates by itself. Everything else works; the next time it starts normally.")
        } else if Recovery.justRestored {
            hub.message = L("The recovery file is back in place. Welcome back.")
        } else if Recovery.isIncomplete {
            hub.message = L("Not everything from the recovery file could be put back. Is your disk full? Nuviko tries again the next time it starts.")
        } else if settings.restoredFromBackup {
            hub.message = L("Your settings were damaged and have been restored from a backup.")
        } else if settings.startedFresh {
            hub.message = L("Your settings were damaged and no copy could be read, so Nuviko starts with the standard settings. The damaged file is kept in Nuviko's folder.")
        }
        Updates.shared.start()
        // The page you chose; a developer page only while it can be seen.
        if let tab = Tab(rawValue: settings.values.startPage), Tab.visible.contains(tab) { Navigation.shared.tab = tab }
        #if DEBUG
        // For pictures of a page: NUVIKO_TAB=updates
        if let tab = ProcessInfo.processInfo.environment["NUVIKO_TAB"].flatMap(Tab.init), !tab.isForDevelopers || AppInfo.showsDeveloper { Navigation.shared.tab = tab }
        Remote.start()
        if let app = ProcessInfo.processInfo.environment["NUVIKO_APP"] {
            if Navigation.shared.tab == .inspector { Navigation.shared.inspected = app } else { Navigation.shared.detail = app }
        }
        #endif
        // At login it only comes to the menu bar.
        if !isStartedByMac { openWindow() }
        if !settings.values.knowsBasics, window != nil { Tour.shared.start() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        Log.info(.app, "Nuviko quit")
        SafeStart.end()
        Log.shared.saveNow()
        AppSettings.shared.saveNow()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        openWindow()
        return false
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        // Apps may have come or gone meanwhile.
        if window != nil { hub.scan() }
    }

    // MARK: Window

    private static var windowType: NSWindow.Type {
        #if DEBUG
        if QuietWindow.isOn { return QuietWindow.self }
        #endif
        return NSWindow.self
    }

    @objc func openWindow() {
        if window == nil {
            let new = Self.windowType.init(contentRect: NSRect(x: 0, y: 0, width: 1140, height: 760), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
            new.title = AppInfo.displayName
            new.titleVisibility = .hidden // the page has its own, next to the tabs
            new.titlebarAppearsTransparent = true
            // Only there to give the top of the window the height of the tabs.
            new.toolbar = NSToolbar()
            new.toolbarStyle = .unified
            new.titlebarSeparatorStyle = .none
            new.isReleasedWhenClosed = false
            new.delegate = self
            new.appearance = settings.values.uiAppearance.appearance
            // The window has its own smallest size. Without this SwiftUI measures the whole page again at every step of a
            // moving bar, which took most of a processor core.
            let content = NSHostingView(rootView: MainView())
            content.sizingOptions = []
            new.contentView = content
            new.contentMinSize = NSSize(width: 1060, height: 680)
            new.center()
            new.setFrameAutosaveName("Main")
            window = new
        }
        finishesFirst = false
        showStatusItem(settings.values.showsMenuIcon)
        hub.scan()
        #if DEBUG
        // For pictures while someone works on this Mac: nothing comes to the front, in the Dock or on the screen.
        if QuietWindow.isOn { window?.alphaValue = 0; window?.ignoresMouseEvents = true; window?.orderBack(nil); return }
        #endif
        // In the Dock and with a menu bar as long as the window is open.
        NSApp.setActivationPolicy(.regular)
        window?.makeKeyAndOrderFront(nil)
        // No search field that waits for typing as soon as the window opens.
        DispatchQueue.main.async { [weak self] in self?.window?.makeFirstResponder(nil) }
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowWillClose(_ notification: Notification) {
        window?.contentView = nil
        window = nil
        // Without an icon in the menu bar there would be no way to see that it still runs.
        switch Self.afterClosing(showsIcon: settings.values.showsMenuIcon, isBusy: isBusy) {
        case .stay: NSApp.setActivationPolicy(.accessory)
        case .finishFirst:
            finishesFirst = true
            showStatusItem(true)
            NSApp.setActivationPolicy(.accessory)
        case .quit: NSApp.terminate(nil)
        }
    }

    enum AfterClosing { case stay, finishFirst, quit }
    /// Without the menu bar icon, closing the window quits; an app that is being installed is finished first.
    static func afterClosing(showsIcon: Bool, isBusy: Bool) -> AfterClosing { showsIcon ? .stay : isBusy ? .finishFirst : .quit }

    /// The window is closed and Nuviko only finishes its work; meanwhile its icon is in the menu bar.
    private var finishesFirst = false

    /// An app that is being installed or removed, or Nuviko that updates itself.
    private var isBusy: Bool { !hub.activity.isEmpty || Updates.shared.state == .installing }

    private func quitWhenDone() {
        guard finishesFirst, !isBusy else { return }
        // A moment later: the next app of "Update all" may begin, and an updated app is still being opened again.
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            guard let self, self.finishesFirst, !self.isBusy else { return }
            if self.settings.values.showsMenuIcon { self.finishesFirst = false } else { NSApp.terminate(nil) }
        }
    }

    // MARK: Menu bar

    private var isStartedByMac: Bool {
        CommandLine.arguments.contains("--background")
            || NSAppleEventManager.shared().currentAppleEvent?.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem)
    }

    private func showStatusItem(_ shows: Bool) {
        if !shows {
            if let statusItem { NSStatusBar.system.removeStatusItem(statusItem) }
            statusItem = nil
            return
        }
        guard statusItem == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
        showUpdateCount()
    }

    private func showUpdateCount() {
        guard let button = statusItem?.button else { return }
        let count = settings.values.menuShowsCount ? hub.updates.count + (Updates.shared.available == nil ? 0 : 1) : 0
        button.image = NSImage(systemSymbolName: count > 0 ? "square.stack.3d.up.fill" : "square.stack.3d.up", accessibilityDescription: AppInfo.displayName)
        button.imagePosition = .imageLeading
        button.title = count > 0 ? " \(count)" : ""
        // No tooltip: it can stay on the screen when another app covers the whole screen, as Curviko does. Only a name for VoiceOver.
        button.setAccessibilityLabel(count > 0 ? "\(AppInfo.displayName), " + L("Updates: %d", count) : AppInfo.displayName)
    }

    /// Built again every time it opens, so it is always up to date.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        add(menu, L("Open Nuviko…"), #selector(openWindow))
        let updates = hub.updates
        if !updates.isEmpty {
            menu.addItem(.separator())
            for app in updates {
                if case let .update(_, release) = hub.state(app) { add(menu, L("Update %@ to %@", app.name, release.version), #selector(update(_:))).representedObject = app.id }
            }
            if hub.allowedUpdates.count > 1 { add(menu, L("Update all (%d)", hub.allowedUpdates.count), #selector(updateAll)) }
        }
        let installed = hub.installedApps
        if !installed.isEmpty {
            menu.addItem(.separator())
            for app in installed {
                let item = add(menu, L("Open %@", app.name), #selector(openApp(_:)))
                item.representedObject = app.id
                if let url = hub.installed[app.id] {
                    let icon = NSWorkspace.shared.icon(forFile: url.path)
                    icon.size = NSSize(width: 16, height: 16)
                    item.image = icon
                }
            }
        }
        menu.addItem(.separator())
        add(menu, hub.isChecking ? L("Checking…") : L("Check for new versions"), #selector(checkNow)).isEnabled = !hub.isChecking
        if let release = Updates.shared.available { add(menu, L("A new Nuviko is ready: version %@", release.version) + "…", #selector(showSettings)) }
        add(menu, L("Open at login"), #selector(toggleLogin)).state = LoginItem.isOn ? .on : .off
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: L("Quit Nuviko"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    @discardableResult private func add(_ menu: NSMenu, _ title: String, _ action: Selector, _ key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        menu.addItem(item)
        return item
    }

    private func app(_ sender: NSMenuItem) -> CatalogApp? { hub.apps.first { $0.id == sender.representedObject as? String } }
    @objc private func openApp(_ sender: NSMenuItem) { if let app = app(sender) { hub.open(app) } }
    @objc private func update(_ sender: NSMenuItem) { if let app = app(sender) { Task { @MainActor in await hub.install(app) } } }
    @objc private func updateAll() { Task { @MainActor in await hub.updateAll() } }
    @objc private func checkNow() { Task { @MainActor in await hub.check() } }
    @objc private func find() { showWindow(); if window?.attachedSheet == nil { Search.shared.open() } }
    /// Also when it is only small in the Dock.
    private func showWindow() { if window == nil || window?.isMiniaturized == true { openWindow() } }
    @objc private func goTo(_ sender: NSMenuItem) {
        guard let tab = (sender.representedObject as? String).flatMap(Tab.init), Tour.shared.step == nil, window?.attachedSheet == nil else { return }
        showWindow()
        Search.shared.close()
        Navigation.shared.show(tab)
    }
    @objc private func showSettings() { openWindow(); Navigation.shared.tab = .settings }
    @objc private func toggleLogin() { LoginItem.set(!LoginItem.isOn); if hub.message != nil { openWindow() } }

    private func makeMainMenu() {
        let main = NSMenu()
        func submenu(_ title: String) -> NSMenu {
            let item = NSMenuItem(), menu = NSMenu(title: title)
            item.submenu = menu
            main.addItem(item)
            return menu
        }
        let appMenu = submenu(AppInfo.displayName)
        appMenu.addItem(withTitle: L("About Nuviko"), action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        let settingsItem = add(appMenu, L("Settings…"), #selector(showSettings), ",")
        settingsItem.keyEquivalentModifierMask = .command
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: L("Hide Nuviko"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(withTitle: L("Quit Nuviko"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        let file = submenu(L("File"))
        add(file, L("Check for new versions"), #selector(checkNow), "r")

        let edit = submenu(L("Edit"))
        edit.addItem(withTitle: L("Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: L("Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: L("Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: L("Select all"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")

        edit.addItem(.separator())
        add(edit, L("Find a setting") + "…", #selector(find), "f")

        // ⌘1 to ⌘5, in the order of the sidebar.
        let go = submenu(L("Go to"))
        for (index, tab) in Tab.forEveryone.enumerated() {
            let item = add(go, tab.title, #selector(goTo(_:)), "\(index + 1)")
            item.representedObject = tab.rawValue
        }

        let windows = submenu(L("Window"))
        windows.addItem(withTitle: L("Minimise"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windows.addItem(withTitle: L("Close"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        NSApp.mainMenu = main
        NSApp.windowsMenu = windows
    }
}

enum LoginItem {
    static var isOn: Bool { SMAppService.mainApp.status == .enabled }

    static func set(_ on: Bool) {
        do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } } catch {
            Log.error(.app, "Open at login could not be turned \(on ? "on" : "off")", error: error)
            Hub.shared.message = L("Opening at login could not be changed: %@", error.localizedDescription)
        }
    }
}
