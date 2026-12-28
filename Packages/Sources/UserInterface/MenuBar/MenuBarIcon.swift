import ComposableArchitecture
import SwiftUI

/// The menu bar icon, which reflects whether one-handed typing is enabled.
public struct MenuBarLabel: View {
  let store: StoreOf<UserInterface>

  public init(store: StoreOf<UserInterface>) {
    self.store = store
  }

  public var body: some View {
    MenuBarIcon(isEnabled: store.isRunning)
  }
}

/// The menu bar artwork. Its source file is `Graphics/Menu Bar Icon.skala`.
///
/// `MenuBarExtra` only shows plain images and text in its label, so the disabled icon is drawn into
/// an `Image` instead of being composed from views.
struct MenuBarIcon: View {
  let isEnabled: Bool

  var body: some View {
    if isEnabled {
      Image(.menuBarIcon)
        .accessibilityLabel("One-handed typing enabled")
    } else {
      Self.disabled
    }
  }

  /// The icon drawn faintly with a slash through it. It's a template image, so the system colors
  /// it to match the menu bar: partial alpha becomes gray, and the opaque slash becomes black in
  /// light mode and white in dark mode.
  private static var disabled: Image {
    let size = NSImage(resource: .menuBarIcon).size
    return Image(size: size, label: Text("One-handed typing disabled")) { context in
      let rect = CGRect(origin: .zero, size: size)

      var faded = context
      faded.opacity = 0.35
      faded.draw(Image(.menuBarIcon), in: rect)

      let half = size.height / 2 - 1
      let slash = Path { path in
        path.move(to: CGPoint(x: rect.midX - half, y: rect.midY - half))
        path.addLine(to: CGPoint(x: rect.midX + half, y: rect.midY + half))
      }

      // Knock out a gap around the slash, like SF Symbols' own slash variants.
      var knockout = context
      knockout.blendMode = .clear
      knockout.stroke(slash, with: .color(.black), style: StrokeStyle(lineWidth: 4, lineCap: .round))

      context.stroke(slash, with: .color(.black), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
    }
    .renderingMode(.template)
  }
}

#Preview("Menu Bar Icons") {
  HStack(spacing: 20) {
    MenuBarIcon(isEnabled: true)
    MenuBarIcon(isEnabled: false)
  }
  .padding()
}
