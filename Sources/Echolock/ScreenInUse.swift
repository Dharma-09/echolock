import Foundation
import IOKit.pwr_mgt

/// Whether an app is keeping the display awake: a video, a call or a presentation.
enum ScreenInUse {
    static var now: Bool {
        var status: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsStatus(&status) == kIOReturnSuccess,
              let levels = status?.takeRetainedValue() as? [String: Int] else { return false }
        return ["PreventUserIdleDisplaySleep", "NoDisplaySleepAssertion"].contains { (levels[$0] ?? 0) > 0 }
    }
}
