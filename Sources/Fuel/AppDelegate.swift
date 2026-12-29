import AppKit
import ServiceManagement
import Sparkle
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let monitor = UsageMonitor()
    let costLog = CostLog()
    let updater = Updater()
    var shown: [Int?]?
    var popover: NSPopover?

    func applicationDidFinishLaunching(_ notification: Notification) {
        monitor.onChange = { [unowned self] in updateStatusItem() }
        monitor.start()
        statusItem.button!.action = #selector(clicked)
        statusItem.button!.sendAction(on: [.leftMouseUp, .rightMouseUp])
        startAtLogin()
    }

    /// Only the first time, so removing Fuel from the login items in System Settings sticks.
    func startAtLogin() {
        let key = "addedToLoginItems"
        if !UserDefaults.standard.bool(forKey: key), (try? SMAppService.mainApp.register()) != nil {
            UserDefaults.standard.set(true, forKey: key)
        }
    }

    @objc func clicked() {
        // There's no event when VoiceOver does the click.
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            showMenu()
        } else {
            togglePopover()
        }
    }

    func showMenu() {
        let menu = NSMenu()
        menu.addItem(
            withTitle: "Check for Updates…", action: #selector(SPUStandardUpdaterController.checkForUpdates),
            keyEquivalent: ""
        ).target = updater.controller
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Fuel", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        // The menu is only set while it's open, so a left click still opens the popover.
        statusItem.menu = menu
        statusItem.button!.performClick(nil)
        statusItem.menu = nil
    }

    func togglePopover() {
        if let popover { return popover.close() }
        monitor.refreshIfOld()

        let popover = NSPopover()
        popover.behavior = .transient
        popover.delegate = self
        let content = NSHostingController(rootView: PopoverView(monitor: monitor, costLog: costLog, updater: updater))
        // Without this, the popover doesn't know its size yet and opens too far down.
        content.sizingOptions = .preferredContentSize
        popover.contentViewController = content
        let button = statusItem.button!
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        NSApp.activate()
        popover.contentViewController!.view.window!.makeKey()
        self.popover = popover
    }

    func popoverDidClose(_ notification: Notification) {
        popover = nil
    }

    func updateStatusItem() {
        let button = statusItem.button!
        let session = monitor.usage?.session?.percent
        let weekly = monitor.usage?.weekly?.percent
        if shown != [session, weekly] {
            shown = [session, weekly]
            button.image = menuBarImage(session: session, weekly: weekly)
        }
        button.appearsDisabled = !monitor.isCurrent
        button.toolTip = monitor.usage.map { "Updated \($0.date.formatted(date: .abbreviated, time: .shortened))" }
    }
}
