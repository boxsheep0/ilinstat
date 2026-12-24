#if !APP_STORE
import AppKit
import Sparkle
import Testing
@testable import ilinstat

private func sparkleError(_ error: SUError) -> NSError {
    NSError(domain: SUSparkleErrorDomain, code: Int(error.rawValue))
}

@Test func updateFailuresNeverAdvanceSuccessfulCheck() throws {
    let suite = "ilinstat.update-tests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    var record = UpdateRecord(defaults: defaults, installedBuild: "15")
    #expect(record.lastSuccess == nil)
    #expect(record.status == .idle)
    record.finish(error: URLError(.notConnectedToInternet))
    #expect(record.status == .connectionFailed)
    #expect(record.lastSuccess == nil)

    let now = Date(timeIntervalSince1970: 1_789_000_000)
    record.show(.noUpdate, checkedAt: now)
    record.finish(error: sparkleError(.noUpdateError))
    #expect(record.status == .noUpdate)
    #expect(record.lastSuccess == now)
    record.finish(error: sparkleError(.downloadError))
    #expect(record.status == .connectionFailed)
    #expect(record.lastSuccess == now)
    for issue in [SUError.appcastParseError, .signatureError, .validationError] {
        record.finish(error: sparkleError(issue))
        #expect(record.status == .failed)
        #expect(record.lastSuccess == now)
    }
    let restored = UpdateRecord(defaults: defaults, installedBuild: "15")
    #expect(restored.lastSuccess == now)
    #expect(restored.status == .previouslyNoUpdate)
}

@Test func onlyLastVerifiedResultForInstalledBuildSurvivesRelaunch() throws {
    let suite = "ilinstat.update-tests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    func launch(_ build: String = "15") -> UpdateRecord {
        UpdateRecord(defaults: defaults, installedBuild: build)
    }
    let now = Date(timeIntervalSince1970: 1_789_000_000)
    var record = launch()
    record.show(.available("2.0.0"))
    #expect(launch().status == .idle)
    record.show(.available("2.0.0"), checkedAt: now)
    #expect(launch().status == .previouslyAvailable("2.0.0"))
    #expect(launch().status.offeredVersion == "2.0.0")
    #expect(launch("16").status == .idle)
    record.show(.downloading("2.0.0"))
    #expect(launch().status == .previouslyAvailable("2.0.0"))
    record.show(.onQuit("2.0.0"))
    #expect(launch().status == .previouslyAvailable("2.0.0"))
    record.finish(error: URLError(.timedOut))
    #expect(record.status == .connectionFailed)
    #expect(launch().lastSuccess == now)
    #expect(launch().status == .previouslyAvailable("2.0.0"))
    record.show(.idle) // User skipped this version.
    #expect(launch().status == .idle)
    record.show(.available("2.1.0"), checkedAt: now.addingTimeInterval(60))
    record.show(.noUpdate, checkedAt: now.addingTimeInterval(120))
    #expect(launch().status == .previouslyNoUpdate)
    #expect(launch().status.offeredVersion == nil)
}

@Test func updateAvailableResumedCanceledAndReadyOnQuit() throws {
    let suite = "ilinstat.update-tests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    var record = UpdateRecord(defaults: defaults)
    let now = Date(timeIntervalSince1970: 1_789_000_000)
    record.show(.available("2.0.0"), checkedAt: now)
    record.finish(error: nil)
    #expect(record.status.offeredVersion == "2.0.0")
    record.show(.downloading("2.0.0"))
    #expect(record.status.offeredVersion == nil)
    record.finish(error: URLError(.cancelled))
    #expect(record.status == .available("2.0.0"))
    record.finish(error: sparkleError(.installationCanceledError))
    #expect(record.status == .available("2.0.0"))
    record.show(.onQuit("2.0.0"))
    record.finish(error: nil)
    #expect(record.status == .onQuit("2.0.0"))
    #expect(record.lastSuccess == now)
    record.show(.idle)
    #expect(record.status.offeredVersion == nil)
}

@MainActor
@Test func unbundledUpdatesAreInertAndControlsFit() throws {
    _ = NSApplication.shared
    let center = UpdateCenter()
    center.start()
    center.setAutomatic(true)
    center.setInstalls(true)
    center.check()
    #expect(!center.canCheck && !center.enabled && !center.automatic && !center.installs)
    #expect(center.record.status == .unavailable)
    let view = UpdatesView(center: center, language: .english)
    for language in [AppLanguage.english, .traditional, .simplified] {
        view.refresh(language)
        let switches = view.subviews.compactMap { $0 as? NSSwitch }
        #expect(switches.count == 2)
        for control in switches {
            #expect(!control.isEnabled)
            #expect(control.state == .off)
            #expect(control.accessibilityLabel()?.isEmpty == false)
        }
        let buttons = view.subviews.compactMap { $0 as? NSButton }
        #expect(buttons.filter { $0.isEnabled }.map(\.title) == [language.done])
        for field in view.subviews.compactMap({ $0 as? NSTextField }) {
            #expect(field.intrinsicContentSize.width <= field.frame.width, "\(language) \(field.stringValue)")
        }
        let last = language.lastCheck(Date(timeIntervalSince1970: 1_789_000_000))
        #expect(last != language.lastCheck(nil))
        #expect(language.updateDescription(.available("2.0.0")).contains("2.0.0"))
        #expect(language.updateDescription(.onQuit("2.0.0")).contains("2.0.0"))
        #expect(language.updateDescription(.noUpdate) != language.updateDescription(.failed))
    }
}

@MainActor
@Test func updateShortcutAndDashboardReminderDoNotMoveControls() throws {
    _ = NSApplication.shared
    for language in [AppLanguage.english, .traditional, .simplified] {
        var settings = Preferences()
        settings.language = language
        let view = SettingsView(preferences: settings) { _ in }
        let buttons = view.subviews.compactMap { $0 as? NSButton }
        let entry = try #require(buttons.first { $0.title == language.updates + "…" })
        let done = try #require(buttons.first { $0.title == language.done })
        #expect(entry.frame.maxX < done.frame.minX)
        #expect(entry.intrinsicContentSize.width <= entry.frame.width)
        var opened = 0
        view.onUpdates = { opened += 1 }
        entry.performClick(nil)
        #expect(opened == 1)

        let dashboard = DashboardView(options: NSMenu(), language: language, thermal: .nominal) {}
        let options = try #require(dashboard.subviews.compactMap { $0 as? NSButton }.first { $0.toolTip == language.options })
        let frame = options.frame
        dashboard.showUpdateReminder(.available("2.0.0"))
        #expect(options.accessibilityLabel()?.contains("2.0.0") == true)
        #expect(options.image != nil)
        #expect(options.frame == frame)
        dashboard.showUpdateReminder(.noUpdate)
        #expect(options.toolTip == language.options)
    }
}
#endif
