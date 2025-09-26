import Cocoa
import CoreAudio

//@main
class AppDelegate: NSObject, NSApplicationDelegate {
    var statusItem: NSStatusItem?
    var previousVolume: Int? = 0
    var pause: Bool = false

    @objc func quitApp() {
        NSApp.terminate(nil)
    }
    
    @objc func pauseApp(_ sender: NSMenuItem) {
        self.pause.toggle()
        sender.title = self.pause ? "Unpause" : "Pause"
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Optional: Create a menu bar icon (invisible if you skip this)
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem?.button {
            button.title = "🎧"
            
            let menu = NSMenu()
            menu.addItem(NSMenuItem(title: "Quit", action: #selector(quitApp), keyEquivalent: "q"))
            menu.addItem(NSMenuItem(title: "Pause", action: #selector(pauseApp(_:)), keyEquivalent: "p"))

            statusItem?.menu = menu
        }


        startListening()
    }
    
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
        return 18 // Fallback default
    }

    func setVolume(_ volume: Int) {
        let script = "set volume output volume \(volume)"
        let task = Process()
        task.launchPath = "/usr/bin/osascript"
        task.arguments = ["-e", script]
        task.launch()
    }


    func startListening() {
        var defaultOutputAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        let callback: AudioObjectPropertyListenerBlock = { _, _ in
            guard let deviceID = self.getDefaultOutputDeviceID(),
                  let name = self.getDeviceName(deviceID) else { return }

            if (self.pause) {
                return
            }

            if name.contains("Headphones") || name.contains("Line Out") {
                // Save current volume if not already saved
//                if self.previousVolume == nil {
//                    self.previousVolume = self.getCurrentVolume()
//                }
                self.setVolume(6)
            } else {
                // Restore volume if we previously saved it
//                if let vol = self.previousVolume {
//                    self.setVolume(vol)
//                    self.previousVolume = nil
//                }
                self.setVolume(25)
            }
        }


        AudioObjectAddPropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject),
            &defaultOutputAddress,
            DispatchQueue.main,
            callback
        )

        // Trigger once on launch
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
