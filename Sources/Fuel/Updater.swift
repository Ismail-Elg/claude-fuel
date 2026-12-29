import Observation
import Sparkle

/// Checks for a new version once a day. Sparkle shows what's new and installs it.
@MainActor
@Observable
final class Updater: NSObject, @preconcurrency SPUStandardUserDriverDelegate {
    /// The version found by a daily check, for the popover.
    private(set) var newVersion: String?
    @ObservationIgnored private(set) var controller: SPUStandardUpdaterController!

    override init() {
        super.init()
        controller = SPUStandardUpdaterController(
            // Sparkle shows an error at launch if there's no key yet.
            startingUpdater: Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") != nil,
            updaterDelegate: nil, userDriverDelegate: self
        )
    }

    // Sparkle's window would open behind other apps after a daily check, so the popover shows the update instead.
    let supportsGentleScheduledUpdateReminders = true

    func standardUserDriverShouldHandleShowingScheduledUpdate(
        _ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool
    ) -> Bool {
        false
    }

    func standardUserDriverWillHandleShowingUpdate(
        _ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState
    ) {
        if !handleShowingUpdate { newVersion = update.displayVersionString }
    }

    func standardUserDriverWillFinishUpdateSession() {
        newVersion = nil
    }
}
