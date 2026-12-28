import ComposableArchitecture
import SwiftUI

struct PermissionErrorView: View {
  enum Mode {
    case awaiting
    case problem

    var title: String {
      switch self {
      case .awaiting:
        "Awaiting Accessibility Access"
      case .problem:
        "⚠️ Accessibility Access Issue"
      }
    }
  }

  let mode: Mode
  let store: StoreOf<UserInterface>
  var settingsPane = PermissionSettingsPane.current

  var body: some View {
    VStack(alignment: .leading) {
      Text(mode.title)
        .font(.headline)
      Text("Keyb needs your permission to watch your keystrokes in order to work.")
      Spacer()
        .frame(height: 10)

      // No button: the system's Accessibility alert doesn't come back once the user has answered
      // it, and there's no way to tell whether it appeared, so describe the path instead.
      // TODO: #54. Before macOS 27.3, if Keyb was removed from the list, there's no switch to
      // enable, and these steps don't help.
      AutoNumberingView { counter in
        Text("\(counter()). Open \(boldText("System Settings")) → \(boldText("Privacy & Security")).")
        Text("\(counter()). Click \(boldText(settingsPane.name)).")
        switch settingsPane {
        case .accessibility,
             .deviceControlAndDataAccess:
          Text("\(counter()). Enable the switch next to Keyb.")
        case .systemAndAppProtectionOverride:
          Text("\(counter()). If Keyb is already in the list, select it and click \(boldText("−")) to remove it.")
          Text("\(counter()). Click \(boldText("+")) and choose Keyb.")
          Text("\(counter()). Click \(boldText("Override System Protections")), not \(boldText("Choose Apps")).")
          Text("\(counter()). Click \(boldText("OK")) next to each warning, then click \(boldText("Allow System & App Protection Override")).")
        }
      }
    }
    .fixedSize(horizontal: false, vertical: true)
    .task {
      if mode == .problem {
        store.send(.permissionErrorAppeared)
      }
    }
  }
}

private extension PermissionErrorView {
  func boldText(_ text: String) -> Text {
    Text(text).fontWeight(.bold)
  }
}

#Preview("Awaiting") {
  PermissionErrorView(
    mode: .awaiting,
    store: .init(
      initialState: .init(mode: .noAccessibilityPermission(.awaitingUser)),
      reducer: UserInterface.init
    )
  )
  .frame(width: 400)
}

#Preview("Problem") {
  VStack(alignment: .leading, spacing: 30) {
    ForEach(PermissionSettingsPane.allCases, id: \.self) { settingsPane in
      PermissionErrorView(
        mode: .problem,
        store: .init(
          initialState: .init(mode: .noAccessibilityPermission(.permissionError)),
          reducer: UserInterface.init
        ),
        settingsPane: settingsPane
      )
    }
  }
  .frame(width: 400)
  .padding()
}
