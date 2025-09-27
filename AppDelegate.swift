import Cocoa
import CoreAudio

class AppDelegate: NSObject, NSApplicationDelegate {
    private let thirtyMinutesInSeconds: TimeInterval = 30 * 60
    var statusItem: NSStatusItem?
    var previousVolume: Int? = 0
    var pause: Bool = false
    var pauseTimer: Timer?
    var pauseEndTime: Date?
    var menuUpdateTimer: Timer?

    @objc func quitApp() {
        NSApp.terminate(nil)
    }
    
    @objc func togglePause(_ sender: NSMenuItem) {
        self.setPause(!self.pause)
    }

    @objc func pauseFor(_ sender: NSMenuItem) {
        guard let duration = sender.representedObject as? TimeInterval else { return }
        self.setPause(true)
        pauseTimer?.invalidate()
        menuUpdateTimer?.invalidate()
        
        if duration > 0 {
            pauseEndTime = Date().addingTimeInterval(duration)
            pauseTimer = Timer.scheduledTimer(withTimeInterval: duration, repeats: false) { _ in
                self.setPause(false)
            }
            // Update menu every second while paused
            menuUpdateTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
                self.updateMenu()
            }
        } else {
            pauseEndTime = nil
        }
    }

    @objc func unpauseStatusClicked(_ sender: NSMenuItem) {
        if self.pause {
            self.setPause(false)
        }
    }

    func setPause(_ value: Bool) {
        self.pause = value
        if !value {
            // Clear timers when unpausing
            pauseTimer?.invalidate()
            menuUpdateTimer?.invalidate()
            pauseEndTime = nil
        }
        updateMenu()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem?.button {
            button.title = "🎧"
        }
        updateMenu()
        startListening()
    }
    
    func updateMenu() {
        let menu = NSMenu()

        let pause30Item = NSMenuItem(title: "Pause for 30 Minutes", action: #selector(pauseFor(_:)), keyEquivalent: "")
        pause30Item.representedObject = thirtyMinutesInSeconds
        menu.addItem(pause30Item)

        // Submenu for timed pause
        let pauseMenu = NSMenu()
        let oneHour: TimeInterval = 1 * 60 * 60
        let twoHours: TimeInterval = 2 * 60 * 60
        let fourHours: TimeInterval = 4 * 60 * 60
        let durations: [(String, TimeInterval)] = [
            ("1 Hour", oneHour),
            ("2 Hours", twoHours),
            ("4 Hours", fourHours),
            ("Indefinitely", 0)
        ]
        for (label, secs) in durations {
            let item = NSMenuItem(title: label, action: #selector(pauseFor(_:)), keyEquivalent: "")
            item.representedObject = secs
            pauseMenu.addItem(item)
        }
        let pauseForItem = NSMenuItem(title: "Pause For…", action: nil, keyEquivalent: "")
        menu.setSubmenu(pauseMenu, for: pauseForItem)
        menu.addItem(pauseForItem)

        menu.addItem(NSMenuItem.separator())

        // Status item at bottom (renamed to avoid shadowing)
        let statusText: String
        if self.pause {
            if let endTime = pauseEndTime {
                let remaining = endTime.timeIntervalSinceNow
                if remaining > 0 {
                    let totalSeconds = Int(remaining)
                    let hours = totalSeconds / 3600
                    let minutes = (totalSeconds % 3600) / 60
                    let seconds = totalSeconds % 60
                    
                    if hours > 0 {
                        statusText = String(format: "Paused: %02d:%02d:%02d remaining", hours, minutes, seconds)
                    } else {
                        statusText = String(format: "Paused: %02d:%02d remaining", minutes, seconds)
                    }
                } else {
                    statusText = "Paused: Time expired"
                }
            } else {
                statusText = "Paused: Indefinitely"
            }
        } else {
            statusText = "Status: Running"
        }
        
        let statusMenuItem = NSMenuItem(
            title: statusText,
            action: self.pause ? #selector(unpauseStatusClicked(_:)) : nil,
            keyEquivalent: ""
        )
        menu.addItem(statusMenuItem)

        menu.addItem(NSMenuItem(title: "Quit", action: #selector(quitApp), keyEquivalent: "q"))

        // Attach menu to statusItem
        self.statusItem?.menu = menu
    }
    
    // -------- Volume Helpers --------
    func getCurrentVolume() -> Int {
        let script = "output volume of (get volume settings)"
        let task = Process()
        task.launchPath = "/usr/bin/osascript"
        task.arguments = ["-e", script]
        let pipe = Pipe()
        task.standardOutput = pipe
        task.launch()
        task.waitUntilExit()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        if let output = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
           let volume = Int(output) {
            return volume
        }
        return 18
    }

    func setVolume(_ volume: Int) {
        let script = "set volume output volume \(volume)"
        let task = Process()
        task.launchPath = "/usr/bin/osascript"
        task.arguments = ["-e", script]
        task.launch()
    }

    // -------- Device Listening --------
    func startListening() {
        var defaultOutputAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        let callback: AudioObjectPropertyListenerBlock = { _, _ in
            guard let deviceID = self.getDefaultOutputDeviceID(),
                  let name = self.getDeviceName(deviceID) else { return }

            if (self.pause) { return }

            if name.contains("Headphones") || name.contains("Line Out") {
                self.setVolume(6)
            } else {
                self.setVolume(25)
            }
        }

        AudioObjectAddPropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject),
            &defaultOutputAddress,
            DispatchQueue.main,
            callback
        )

        // Trigger once at launch
        if let id = getDefaultOutputDeviceID(), let name = getDeviceName(id) {
            if name.contains("Headphones") || name.contains("Line Out") {
                setVolume(6)
            }
        }
    }

    func getDefaultOutputDeviceID() -> AudioDeviceID? {
        var deviceID = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &size,
            &deviceID
        )
        return status == noErr ? deviceID : nil
    }

    func getDeviceName(_ deviceID: AudioDeviceID) -> String? {
        var size = UInt32(256)
        var name: CFString = "" as CFString
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioObjectPropertyName,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(
            deviceID,
            &address,
            0,
            nil,
            &size,
            &name
        )
        return status == noErr ? (name as String) : nil
    }
}
