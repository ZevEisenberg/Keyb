import Foundation

/// The pane in System Settings → Privacy & Security where the user gives Keyb access. Apple has
/// renamed it twice, and changed how it works in macOS 27.3.
enum PermissionSettingsPane: Equatable, CaseIterable {
  /// macOS 26 and earlier.
  case accessibility

  /// macOS 27.0 through 27.2.
  case deviceControlAndDataAccess

  /// macOS 27.3 and later. There's still a pane called Accessibility, but it only lists apps that
  /// macOS considers assistive, which doesn't include Keyb. Apps in this pane have no switch.
  case systemAndAppProtectionOverride

  static var current: Self {
    Self(osVersion: ProcessInfo.processInfo.operatingSystemVersion)
  }

  init(osVersion: OperatingSystemVersion) {
    switch (osVersion.majorVersion, osVersion.minorVersion) {
    case (...26, _):
      self = .accessibility
    case (27, ...2):
      self = .deviceControlAndDataAccess
    default:
      self = .systemAndAppProtectionOverride
    }
  }

  /// The pane's name, as shown in System Settings.
  var name: String {
    switch self {
    case .accessibility:
      "Accessibility"
    case .deviceControlAndDataAccess:
      "Device Control and Data Access"
    case .systemAndAppProtectionOverride:
      "System & App Protection Override"
    }
  }
}
