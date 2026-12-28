import Foundation
import IOKit
import IOKit.pwr_mgt

/// kIOPMMessageClamshellStateChange: iokit_family_msg(sub_iokit_powermanagement, 0x100).
private let clamshellStateChange: UInt32 = 0xE003_4100
/// kClamshellStateBit in the message argument: the lid is closed.
private let lidClosedBit = 1

/// Reports the lid closing, from IOPMrootDomain's interest notifications, on the main queue.
final class LidWatcher {
    private let onClose: @MainActor () -> Void
    private var port: IONotificationPortRef?
    private var notification: io_object_t = 0

    init?(onClose: @escaping @MainActor () -> Void) {
        self.onClose = onClose
        let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard root != 0 else { return nil }
        defer { IOObjectRelease(root) }
        guard let port = IONotificationPortCreate(kIOMainPortDefault) else { return nil }
        IONotificationPortSetDispatchQueue(port, .main)
        self.port = port
        let result = IOServiceAddInterestNotification(port, root, kIOGeneralInterest, { refcon, _, messageType, argument in
            guard let refcon, messageType == clamshellStateChange,
                  Int(bitPattern: argument) & lidClosedBit != 0 else { return }
            let onClose = Unmanaged<LidWatcher>.fromOpaque(refcon).takeUnretainedValue().onClose
            MainActor.assumeIsolated { onClose() }
        }, Unmanaged.passUnretained(self).toOpaque(), &notification)
        guard result == KERN_SUCCESS else { return nil }
    }

    deinit {
        if notification != 0 { IOObjectRelease(notification) }
        if let port { IONotificationPortDestroy(port) }
    }
}
