import Dependencies
import DependenciesMacros

/// Whether Keyb opens automatically when the user logs in.
@DependencyClient
public struct LaunchAtLoginClient: Sendable {
  /// Whether Keyb is registered to open at login. `false` if the user removed it from the list in
  /// System Settings → General → Login Items & Extensions.
  public var launchesAtLogin: @Sendable () -> Bool = { false }

  /// Adds Keyb to, or removes it from, the user's login items. Read `launchesAtLogin` afterward for
  /// the result.
  public var setLaunchesAtLogin: @Sendable (_ launchesAtLogin: Bool) -> Void

  /// Emits when the setting may have changed outside Keyb, such as in System Settings, and is
  /// worth re-reading.
  public var statusMayHaveChanged: @Sendable () -> AsyncStream<Void> = { .finished }
}

public extension LaunchAtLoginClient {
  static func noop(launchesAtLogin: Bool) -> Self {
    .init(
      launchesAtLogin: { launchesAtLogin },
      setLaunchesAtLogin: { _ in },
      statusMayHaveChanged: { .finished }
    )
  }
}

// `public` must be on the property, not the extension, for the macro to make the key public.
// swiftformat:disable:next extensionAccessControl
extension DependencyValues {
  /// The live value is in `LaunchAtLoginClientLive`, as a `DependencyKey` conformance on the key.
  @DependencyEntry("LaunchAtLoginClientKey")
  public var launchAtLoginClient = LaunchAtLoginClient()
}
