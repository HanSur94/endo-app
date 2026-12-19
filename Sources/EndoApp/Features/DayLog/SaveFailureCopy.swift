// What the day editor and the daily check-in say when a save did not happen (issue #39). Before, every
// write was `try?`, so a failed save closed the sheet as if it had worked.
import Foundation

enum SaveFailureCopy {
    static var title: String { String(localized: "Your entry could not be saved.") }
    static var message: String {
        String(localized: "Nothing was changed. You can keep this screen open and save again.")
    }
    static var ok: String { String(localized: "OK") }
}
