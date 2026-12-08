import AppKit
import AsyncAlgorithms
import Dependencies
import LaunchAtLoginClient
import os.log
import ServiceManagement

private let launchAtLoginLog = Logger(subsystem: "launchAtLogin", category: "loginItem")

extension DependencyValues.LaunchAtLoginClientKey: DependencyKey {
  public static var liveValue: LaunchAtLoginClient {
    .init(
      launchesAtLogin: {
        SMAppService.mainApp.status == .enabled
      },
      setLaunchesAtLogin: { launchesAtLogin in
        do {
          if launchesAtLogin {
            try SMAppService.mainApp.register()
          } else {
            try SMAppService.mainApp.unregister()
          }
        } catch {
          launchAtLoginLog.error("Couldn't \(launchesAtLogin ? "register" : "unregister", privacy: .public) login item: \(error, privacy: .public)")
        }
      },
      statusMayHaveChanged: {
        // There's no notification for login item changes, so re-check when the user is likely to
        // look at the setting: when a menu opens (such as the menu bar extra) and when the app
        // becomes active (such as when the main window opens, or the user returns from Settings).
        let center = NotificationCenter.default
        return merge(
          center.signals(named: NSMenu.didBeginTrackingNotification),
          center.signals(named: NSApplication.didBecomeActiveNotification)
        )
        .eraseToStream()
      }
    )
  }
}

@available(
  macOS,
  deprecated: 27.0,
  message: "Observe the typed NSMenu.didBeginTracking and NSApplication.didBecomeActive messages with addObserver(of:for:using:) instead."
)
private extension NotificationCenter {
  /// Emits each time `name` is posted.
  ///
  /// Why not `notifications(named:).map { _ in }`, as Apple's docs suggest? That avoids sending a
  /// `Notification` out of a `for await` loop, but `merge` needs `Sendable` *sequences*, and the
  /// standard library's `AsyncMapSequence` (and `AsyncCompactMapSequence`) is only `Sendable` when
  /// `Base.Element` is. `Notification` isn't, so no mapping helps. Instead, iterate in a task and
  /// re-emit plain signals.
  func signals(named name: Notification.Name) -> AsyncStream<Void> {
    AsyncStream { continuation in
      let task = Task {
        for await _ in notifications(named: name) {
          continuation.yield()
        }
        continuation.finish()
      }
      continuation.onTermination = { _ in task.cancel() }
    }
  }
}
