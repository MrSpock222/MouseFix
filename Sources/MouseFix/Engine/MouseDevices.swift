import Foundation
import IOKit
import IOKit.hid

struct MouseInfo {
    var name: String
    var buttonCount: Int
}

/// Looks up attached mice through IOKit (used for "Restore Defaults" and first-launch defaults).
enum MouseDevices {
    static func all() -> [MouseInfo] {
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let matching: [String: Any] = [
            kIOHIDDeviceUsagePageKey: kHIDPage_GenericDesktop,
            kIOHIDDeviceUsageKey: kHIDUsage_GD_Mouse,
        ]
        IOHIDManagerSetDeviceMatching(manager, matching as CFDictionary)
        guard let devices = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice> else { return [] }

        var result: [MouseInfo] = []
        for device in devices {
            let name = (IOHIDDeviceGetProperty(device, kIOHIDProductKey as CFString) as? String) ?? "Mouse"
            if name.localizedCaseInsensitiveContains("trackpad") { continue }
            let builtIn = (IOHIDDeviceGetProperty(device, "Built-In" as CFString) as? Bool) ?? false
            if builtIn { continue }
            result.append(MouseInfo(name: name, buttonCount: buttonCount(of: device)))
        }
        return result
    }

    /// The external mouse with the most buttons.
    static func primaryMouse() -> MouseInfo? {
        all().max(by: { $0.buttonCount < $1.buttonCount })
    }

    private static func buttonCount(of device: IOHIDDevice) -> Int {
        let match: [String: Any] = [kIOHIDElementUsagePageKey: kHIDPage_Button]
        guard let elements = IOHIDDeviceCopyMatchingElements(device, match as CFDictionary, IOOptionBits(kIOHIDOptionsTypeNone)) as? [IOHIDElement] else {
            return 3
        }
        var maxUsage = 0
        for element in elements {
            let usage = Int(IOHIDElementGetUsage(element))
            let usageMax = (IOHIDElementGetProperty(element, kIOHIDElementUsageMaxKey as CFString) as? Int) ?? usage
            maxUsage = max(maxUsage, usage, usageMax)
        }
        // Sanity bounds – some receivers report absurd ranges
        if maxUsage <= 0 { return 3 }
        return min(maxUsage, 16)
    }
}
