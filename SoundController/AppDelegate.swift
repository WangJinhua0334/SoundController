import AppKit
import SwiftUI
import Combine

class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private let audioManager = AudioManager()
    private var cancellables = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        if let button = statusItem.button {
            button.setAccessibilityIdentifier("SoundController.statusBarButton")
            button.image = NSImage(
                systemSymbolName: "speaker.wave.3.fill",
                accessibilityDescription: "声音控制"
            )
            button.action = #selector(togglePopover)
            button.target = self
        }

        let contentView = PopoverContentView()
            .environmentObject(audioManager)

        popover = NSPopover()
        popover.contentSize = NSSize(width: 400, height: 560)
        popover.behavior = .transient
        popover.animates = false
        popover.contentViewController = NSHostingController(rootView: contentView)

        audioManager.$outputVolume
            .combineLatest(audioManager.$isMuted)
            .receive(on: RunLoop.main)
            .sink { [weak self] volume, isMuted in
                self?.updateStatusIcon(volume: volume, isMuted: isMuted)
            }
            .store(in: &cancellables)

        if ProcessInfo.processInfo.arguments.contains("-UITest") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.statusItem?.button?.performClick(nil)
            }
        }
    }

    @objc private func togglePopover(_ sender: Any?) {
        guard let button = statusItem.button else { return }

        if popover.isShown {
            popover.performClose(sender)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
    }

    private func updateStatusIcon(volume: Float, isMuted: Bool) {
        let iconName: String
        if isMuted || volume <= 0.01 {
            iconName = "speaker.slash.fill"
        } else if volume < 0.33 {
            iconName = "speaker.wave.1.fill"
        } else if volume < 0.66 {
            iconName = "speaker.wave.2.fill"
        } else {
            iconName = "speaker.wave.3.fill"
        }
        statusItem.button?.image = NSImage(
            systemSymbolName: iconName,
            accessibilityDescription: "声音控制"
        )
    }
}
