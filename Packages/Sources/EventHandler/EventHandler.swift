import Carbon.HIToolbox
import Combine
import CoreGraphics
import Foundation
import HumanReadable
import KeyProcessor
import os.log

private let keypressLog = Logger(subsystem: "events", category: "keypresses")

/// `.notice`, not `.debug`, so these can be read back with `log show` during manual QA.
private let tapLog = Logger(subsystem: "events", category: "tap")

@MainActor
public final class EventHandler {
  public enum Mode {
    /// Start a tap in order to prompt for accessibility permissions, and then shut off again
    case provisional

    /// Intercept keystrokes to enable one-handed typing
    case active
  }

  // Public Properties

  /// Whether we are currently intercepting and modifying keystrokes. This can become `false`
  /// without `stop()` being called from outside, such as when Accessibility permission is lost.
  public var isEnabled: any Publisher<Bool, Never> {
    isEnabledGuts
  }

  // Private Properties

  private var isEnabledGuts: CurrentValueSubject<Bool, Never> = .init(false)
  private var eventTap: CFMachPort?
  private let keyProcessor = KeyProcessor()

  /// Passed to the tap callback through `userInfo`, so it must outlive the tap.
  private var tapContext: TapContext?

  /// While the tap is active, checks once a second that Keyb still has permission (#53).
  private var permissionCheckTimer: Timer?

  // Lifecycle

  public nonisolated init() {}

  /// Attempt to start the event handler
  /// - Returns: `true` if successfully started. Otherwise, `false`, probably due to a permissions error.
  public func start(mode: Mode) -> Bool {
    guard !isEnabledGuts.value else {
      return true
    }

    // Intercept keyDown, keyUp, and flagsChanged events
    let mask: CGEventMask = 1 << CGEventType.keyDown.rawValue | 1 << CGEventType.keyUp.rawValue | 1 << CGEventType.flagsChanged.rawValue

    let callbackTrampoline: CGEventTapCallBack = { (proxy: CGEventTapProxy, type: CGEventType, event: CGEvent, userInfo: UnsafeMutableRawPointer?) in
      guard let userInfo else {
        return Unmanaged.passUnretained(event)
      }
      let context = Unmanaged<TapContext>.fromOpaque(userInfo).takeUnretainedValue()

      // macOS disables the tap when this callback seems too slow, or for some user input.
      if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        context.tapWasDisabled()
        return Unmanaged.passUnretained(event)
      }

      #if DEBUG
      // Log the key press in a privacy-preserving way for debugging purposes
      keypressLog.debug("0x\(UInt64(event.getIntegerValueField(.keyboardEventKeycode)), format: .hex, privacy: .private) \(type.humanReadable) flags: \(event.flags.humanReadable)")
      #endif

      let events = context.keyProcessor.process(event: event, type: type)

      events?.preEvents.forEach { event in
        event.takeUnretainedValue().tapPostEvent(proxy)
      }

      return events?.mainEvent
    }

    let context = TapContext(keyProcessor: keyProcessor) { [weak self] in
      self?.tapWasDisabled()
    }

    // Set up the tap to intercept events
    eventTap = CGEvent.tapCreate(
      tap: .cgSessionEventTap,
      place: .headInsertEventTap,
      options: .defaultTap,
      eventsOfInterest: mask,
      callback: callbackTrampoline,
      userInfo: Unmanaged.passUnretained(context).toOpaque()
    )

    guard let eventTap else {
      return false
    }
    tapContext = context

    // Enable the tap
    let runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, eventTap, 0)
    CFRunLoopAddSource(CFRunLoopGetCurrent(), runLoopSource, CFRunLoopMode.commonModes)
    CGEvent.tapEnable(tap: eventTap, enable: true)
    isEnabledGuts.value = true

    switch mode {
    case .provisional:
      stop()
    case .active:
      startCheckingPermission()
    }
    return true
  }

  public func stop() {
    guard eventTap != nil, isEnabledGuts.value else {
      return
    }
    // TODO: do this in Obj-C to catch thrown errors
    CFMachPortInvalidate(eventTap)
    eventTap = nil
    tapContext = nil
    permissionCheckTimer?.invalidate()
    permissionCheckTimer = nil
    isEnabledGuts.value = false
  }

  /// If Keyb is removed from the Accessibility list while the tap is active, macOS keeps calling
  /// the tap's callback but ignores what it returns, and all keyboard and mouse input across the
  /// system freezes until the tap goes away (#53). macOS doesn't tell Keyb about a removal: no
  /// notification is posted, `AXIsProcessTrusted()` and the `CGPreflight…Access()` functions
  /// keep returning a cached `true`, and the tap isn't reliably disabled. Only asking for a new
  /// tap notices, so do that once a second, and stop as soon as it fails.
  private func startCheckingPermission() {
    permissionCheckTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
      MainActor.assumeIsolated {
        guard let self, !Self.canCreateEventTap() else {
          return
        }
        tapLog.notice("Can't create an event tap anymore. Permission was lost, so stopping.")
        self.stop()
      }
    }
  }

  /// Called after macOS disables the tap. If Keyb can still create a tap, it still has
  /// permission, so turn the tap back on. If not, permission was lost, so tear the tap down.
  /// Leaving it in place would freeze all input (#53).
  private func tapWasDisabled() {
    guard let eventTap else {
      return
    }
    if Self.canCreateEventTap() {
      tapLog.notice("Tap was disabled. Still have permission, so re-enabling it.")
      CGEvent.tapEnable(tap: eventTap, enable: true)
    } else {
      tapLog.notice("Tap was disabled. Permission was lost, so stopping.")
      stop()
    }
  }

  /// Checks permission by asking the window server for a new tap, which it refuses to apps
  /// without Accessibility permission. Unlike `AXIsProcessTrusted()`, this isn't cached, so it
  /// notices right away when Keyb is removed from the Accessibility list.
  public nonisolated static func canCreateEventTap() -> Bool {
    let probe = CGEvent.tapCreate(
      tap: .cgSessionEventTap,
      place: .tailAppendEventTap,
      options: .defaultTap,
      eventsOfInterest: 1 << CGEventType.keyDown.rawValue,
      callback: { _, _, event, _ in Unmanaged.passUnretained(event) },
      userInfo: nil
    )
    guard let probe else {
      return false
    }
    CFMachPortInvalidate(probe)
    return true
  }
}

/// What the tap callback needs. The callback is a C function pointer, so it can't capture
/// anything, and gets this through `userInfo` instead.
///
/// `@unchecked Sendable` because the callback isn't marked as isolated. In practice it only runs
/// on the main thread, because `start(mode:)` adds the tap's run loop source to the main run loop.
private final class TapContext: @unchecked Sendable {
  let keyProcessor: KeyProcessor
  private let onTapDisabled: @MainActor () -> Void

  init(keyProcessor: KeyProcessor, onTapDisabled: @escaping @MainActor () -> Void) {
    self.keyProcessor = keyProcessor
    self.onTapDisabled = onTapDisabled
  }

  /// Handles the tap being disabled on the main actor, after the callback has returned, so the
  /// tap isn't re-enabled or torn down from inside its own callback.
  func tapWasDisabled() {
    Task { @MainActor [onTapDisabled] in
      onTapDisabled()
    }
  }
}
