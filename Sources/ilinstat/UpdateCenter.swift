#if !APP_STORE
import Foundation
import Sparkle

enum UpdateStatus: Equatable {
    case idle, noUpdate, failed, connectionFailed, unavailable
    case available(String), downloading(String), onQuit(String)
    case previouslyAvailable(String), previouslyNoUpdate

    var offeredVersion: String? {
        switch self {
        case .available(let version), .previouslyAvailable(let version), .onQuit(let version): version
        default: nil
        }
    }
}

struct UpdateRecord {
    private(set) var lastSuccess: Date?
    private(set) var status: UpdateStatus = .idle
    private let defaults: UserDefaults
    private let installedBuild: String?
    private static let key = "lastSuccessfulUpdateCheck"
    private static let resultKey = "lastUpdateCheckResult"

    init(defaults: UserDefaults,
         installedBuild: String? = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String) {
        self.defaults = defaults
        self.installedBuild = installedBuild
        lastSuccess = defaults.object(forKey: Self.key) as? Date
        // Restore a reminder only. Sparkle must check again before offering to install.
        if let installedBuild, let previous = defaults.dictionary(forKey: Self.resultKey) as? [String: String],
           previous["build"] == installedBuild, lastSuccess != nil {
            status = previous["version"].map(UpdateStatus.previouslyAvailable) ?? .previouslyNoUpdate
        }
    }

    // Sparkle's lastUpdateCheckDate also changes on unsuccessful attempts.
    // A resumed download, by contrast, didn't fetch a new feed at all.
    mutating func show(_ status: UpdateStatus, checkedAt date: Date? = nil) {
        self.status = status
        if status == .idle { defaults.removeObject(forKey: Self.resultKey) } // Skip This Version
        guard let date, status == .noUpdate || status.offeredVersion != nil else { return }
        lastSuccess = date
        defaults.set(date, forKey: Self.key)
        guard let installedBuild else { return }
        var result = ["build": installedBuild]
        result["version"] = status.offeredVersion
        defaults.set(result, forKey: Self.resultKey)
    }

    mutating func finish(error: Error?) {
        if case .downloading(let version) = status { status = .available(version) }
        guard let error = error as NSError? else { return }
        if error.domain == SUSparkleErrorDomain {
            switch SUError(rawValue: Int32(clamping: error.code)) {
            case .noUpdateError: status = .noUpdate
            case .downloadError: status = .connectionFailed
            case .installationCanceledError, .installationAuthorizeLaterError: break
            default: status = .failed
            }
        } else if error.domain == NSURLErrorDomain {
            if error.code != NSURLErrorCancelled { status = .connectionFailed }
        } else {
            status = .failed
        }
    }
}

@MainActor
final class UpdateCenter: NSObject, SPUUpdaterDelegate, @preconcurrency SPUStandardUserDriverDelegate {
    private var controller: SPUStandardUpdaterController?
    private var observations: [NSKeyValueObservation] = []
    private var feedDate: Date?
    private(set) var record = UpdateRecord(defaults: .standard) {
        didSet { onChange?() }
    }
    var onChange: (() -> Void)?

    func start() {
        guard controller == nil else { return }
        let bundle = Bundle.main
        guard bundle.bundleURL.pathExtension == "app",
              bundle.object(forInfoDictionaryKey: "SUFeedURL") != nil,
              bundle.object(forInfoDictionaryKey: "SUPublicEDKey") != nil,
              ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else {
            record.show(.unavailable)
            return
        }
        let controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: self,
                                                       userDriverDelegate: self)
        let updater = controller.updater
        if updater.sendsSystemProfile { updater.sendsSystemProfile = false }
        do { try updater.start() }
        catch {
            record.show(.unavailable)
            return
        }
        self.controller = controller
        observations = [\SPUUpdater.canCheckForUpdates, \.sessionInProgress,
                        \.automaticallyChecksForUpdates, \.automaticallyDownloadsUpdates].map { keyPath in
            updater.observe(keyPath, options: [.new]) { [weak self] _, _ in
                Task { @MainActor in self?.onChange?() }
            }
        }
    }

    var enabled: Bool { controller != nil }
    var canCheck: Bool { controller?.updater.canCheckForUpdates == true }
    var checking: Bool { controller?.updater.sessionInProgress == true && !canCheck }
    var automatic: Bool { controller?.updater.automaticallyChecksForUpdates == true }
    var allowsInstallation: Bool { automatic && controller?.updater.allowsAutomaticUpdates == true }
    var installs: Bool { allowsInstallation && controller?.updater.automaticallyDownloadsUpdates == true }

    func setAutomatic(_ enabled: Bool) {
        guard let updater = controller?.updater else { return }
        if !enabled { updater.automaticallyDownloadsUpdates = false }
        updater.automaticallyChecksForUpdates = enabled
    }

    func setInstalls(_ enabled: Bool) {
        guard allowsInstallation else { return }
        controller?.updater.automaticallyDownloadsUpdates = enabled
    }

    func check() {
        guard canCheck else { return }
        controller?.checkForUpdates(nil)
    }

    func updater(_ updater: SPUUpdater, didFinishLoading appcast: SUAppcast) {
        // Sparkle can still reject the feed during update selection.
        feedDate = appcast.signingValidationStatus == .succeeded ? Date() : nil
    }

    func updaterDidNotFindUpdate(_ updater: SPUUpdater, error: Error) {
        record.show(.noUpdate, checkedAt: feedDate)
        feedDate = nil
    }

    func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        let version = item.displayVersionString
        record.show(record.status == .onQuit(version) ? .onQuit(version) : .available(version), checkedAt: feedDate)
        feedDate = nil
    }

    func updater(_ updater: SPUUpdater, willDownloadUpdate item: SUAppcastItem,
                 with request: NSMutableURLRequest) {
        record.show(.downloading(item.displayVersionString))
    }

    func updater(_ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem,
                 immediateInstallationBlock: @escaping () -> Void) -> Bool {
        record.show(.onQuit(item.displayVersionString))
        return false // Sparkle retains control of installation and subsequent checks.
    }

    func updater(_ updater: SPUUpdater, userDidMake choice: SPUUserUpdateChoice,
                 forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        if choice == .skip { record.show(.idle) }
    }

    func updater(_ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck, error: Error?) {
        feedDate = nil
        record.finish(error: error)
    }

    // For this menu bar app, surface ordinary scheduled updates in the options menu.
    // Sparkle still handles critical notices and all user-initiated interactions.
    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem,
                                                              andInImmediateFocus immediateFocus: Bool) -> Bool {
        update.isCriticalUpdate
    }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool,
                                                  forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        if !handleShowingUpdate, state.stage != .installing {
            record.show(.available(update.displayVersionString))
        }
    }
}
#endif
