import Foundation
import Testing
@testable import UserInterface

struct PermissionSettingsPaneTests {
  @Test(arguments: [
    (15, 0, PermissionSettingsPane.accessibility),
    (26, 0, .accessibility),
    (26, 9, .accessibility),
    (27, 0, .deviceControlAndDataAccess),
    (27, 2, .deviceControlAndDataAccess),
    (27, 3, .systemAndAppProtectionOverride),
    (27, 4, .systemAndAppProtectionOverride),
    (28, 0, .systemAndAppProtectionOverride),
  ])
  func paneForOSVersion(major: Int, minor: Int, expected: PermissionSettingsPane) {
    let version = OperatingSystemVersion(majorVersion: major, minorVersion: minor, patchVersion: 1)
    #expect(PermissionSettingsPane(osVersion: version) == expected)
  }
}
