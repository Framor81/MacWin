import GameController
import SwiftUI

/// Controller check: does the Mac see a controller, do its buttons and sticks work, and how to pair one.
/// It checks the Mac's side; games in MacWin get the controller from there through Wine.
struct ControllerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var controllers: [GCController] = GCController.controllers()
    @State private var pressed: Set<String> = []
    @State private var left = CGPoint.zero
    @State private var right = CGPoint.zero
    @State private var triggers = (left: Float(0), right: Float(0))

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Controller check").font(.title2.weight(.semibold))
                Text(controllers.isEmpty ? "No controller found yet." : "Press buttons and move the sticks: each one lights up here.")
                    .foregroundStyle(.secondary)
            }

            if let pad = controllers.first {
                connected(pad)
            } else {
                pairingHelp
            }

            HStack {
                Button("Open Bluetooth Settings") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.BluetoothSettings")!)
                }
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 560)
        .onAppear(perform: watch)
        .onReceive(NotificationCenter.default.publisher(for: .GCControllerDidConnect)) { _ in watch() }
        .onReceive(NotificationCenter.default.publisher(for: .GCControllerDidDisconnect)) { _ in watch() }
        .animation(.snappy(duration: 0.25), value: controllers.map(\.vendorName))
    }

    // MARK: connected

    private func connected(_ pad: GCController) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "checkmark.circle.fill").font(.title2).foregroundStyle(.green)
                VStack(alignment: .leading, spacing: 2) {
                    Text(pad.vendorName ?? "Controller").font(.headline)
                    Text(details(pad)).font(.callout).foregroundStyle(.secondary)
                }
            }
            if pad.extendedGamepad != nil {
                HStack(alignment: .center, spacing: 22) {
                    Stick(name: "Left stick", position: left, clicked: pressed.contains("L3"))
                    VStack(spacing: 10) {
                        HStack(spacing: 8) {
                            Key("LT", lit: triggers.left > 0.1, amount: triggers.left)
                            Key("LB", lit: pressed.contains("LB"))
                            Key("RB", lit: pressed.contains("RB"))
                            Key("RT", lit: triggers.right > 0.1, amount: triggers.right)
                        }
                        HStack(spacing: 18) {
                            VStack(spacing: 4) {
                                Key("↑", lit: pressed.contains("up"))
                                HStack(spacing: 4) { Key("←", lit: pressed.contains("left")); Key("→", lit: pressed.contains("right")) }
                                Key("↓", lit: pressed.contains("down"))
                            }
                            VStack(spacing: 6) {
                                Key("View", lit: pressed.contains("options"))
                                Key("Menu", lit: pressed.contains("menu"))
                            }
                            VStack(spacing: 4) {
                                Key("Y", lit: pressed.contains("Y"), color: .yellow)
                                HStack(spacing: 4) { Key("X", lit: pressed.contains("X"), color: .blue); Key("B", lit: pressed.contains("B"), color: .red) }
                                Key("A", lit: pressed.contains("A"), color: .green)
                            }
                        }
                    }
                    Stick(name: "Right stick", position: right, clicked: pressed.contains("R3"))
                }
                .frame(maxWidth: .infinity)
                .padding(16)
                .background(CardStyle(), in: RoundedRectangle(cornerRadius: 12))
            }
            Text("Your Mac sees this controller, so games in MacWin can use it. If a game ignores it, check its own controller settings, or tell us with Help → Report a Result.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func details(_ pad: GCController) -> String {
        var parts = [pad.productCategory]
        if let battery = pad.battery, battery.batteryState != .unknown {
            parts.append("Battery \(Int(battery.batteryLevel * 100))%" + (battery.batteryState == .charging ? ", charging" : ""))
        }
        return parts.joined(separator: " · ")
    }

    // MARK: pairing

    private var pairingHelp: some View {
        VStack(alignment: .leading, spacing: 12) {
            PairingSteps(title: "Xbox Wireless Controller", steps: [
                "Turn it on with the Xbox button.",
                "Hold the small pair button on top until the Xbox button flashes quickly.",
                "In Bluetooth Settings, click Connect next to Xbox Wireless Controller.",
            ], note: "Xbox One controllers from before 2016 have no Bluetooth and can't pair with a Mac.")
            PairingSteps(title: "PlayStation DualSense or DualShock 4", steps: [
                "Hold Create (or Share) and the PS button until the light flashes.",
                "In Bluetooth Settings, click Connect next to the controller.",
            ], note: nil)
            PairingSteps(title: "Wired controller", steps: ["Plug it in with a USB cable that carries data."], note: nil)
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Waiting for a controller… it appears here as soon as it connects.").font(.callout).foregroundStyle(.secondary)
            }
        }
    }

    // MARK: live input

    private func watch() {
        controllers = GCController.controllers()
        for pad in controllers {
            pad.extendedGamepad?.valueChangedHandler = { gamepad, _ in
                var down: Set<String> = []
                let buttons: [(String, GCControllerButtonInput?)] = [
                    ("A", gamepad.buttonA), ("B", gamepad.buttonB), ("X", gamepad.buttonX), ("Y", gamepad.buttonY),
                    ("LB", gamepad.leftShoulder), ("RB", gamepad.rightShoulder), ("menu", gamepad.buttonMenu),
                    ("options", gamepad.buttonOptions), ("L3", gamepad.leftThumbstickButton), ("R3", gamepad.rightThumbstickButton),
                    ("up", gamepad.dpad.up), ("down", gamepad.dpad.down), ("left", gamepad.dpad.left), ("right", gamepad.dpad.right),
                ]
                for (name, button) in buttons where button?.isPressed == true { down.insert(name) }
                pressed = down
                left = CGPoint(x: CGFloat(gamepad.leftThumbstick.xAxis.value), y: CGFloat(gamepad.leftThumbstick.yAxis.value))
                right = CGPoint(x: CGFloat(gamepad.rightThumbstick.xAxis.value), y: CGFloat(gamepad.rightThumbstick.yAxis.value))
                triggers = (gamepad.leftTrigger.value, gamepad.rightTrigger.value)
            }
        }
    }
}

private struct Key: View {
    let label: String
    let lit: Bool
    var amount: Float = 1
    var color: Color = accent

    init(_ label: String, lit: Bool, amount: Float = 1, color: Color = accent) {
        self.label = label
        self.lit = lit
        self.amount = amount
        self.color = color
    }

    var body: some View {
        Text(label).font(.caption.weight(.bold)).frame(minWidth: 30, minHeight: 24).padding(.horizontal, 4)
            .foregroundStyle(lit ? .white : .secondary)
            .background(RoundedRectangle(cornerRadius: 6).fill(lit ? color.opacity(0.35 + 0.65 * Double(amount)) : Color.primary.opacity(0.08)))
            .shadow(color: lit ? color.opacity(0.7) : .clear, radius: 6)
            .animation(.easeOut(duration: 0.08), value: lit)
    }
}

private struct Stick: View {
    let name: String
    let position: CGPoint
    let clicked: Bool

    var body: some View {
        ZStack {
            Circle().fill(Color.primary.opacity(0.08)).frame(width: 74, height: 74)
            Circle().strokeBorder(clicked ? accent : .clear, lineWidth: 2).frame(width: 74, height: 74)
            Circle().fill(accent).frame(width: 22, height: 22)
                .shadow(color: accent.opacity(0.7), radius: position == .zero ? 0 : 6)
                .offset(x: position.x * 26, y: -position.y * 26)
        }
        .accessibilityLabel(name)
    }
}

private struct PairingSteps: View {
    let title: String
    let steps: [String]
    let note: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline)
            ForEach(Array(steps.enumerated()), id: \.offset) { i, step in
                HStack(alignment: .top, spacing: 8) {
                    Text("\(i + 1)").font(.caption.weight(.bold)).frame(width: 18, height: 18)
                        .background(Circle().fill(accent.opacity(0.25)))
                    Text(step).font(.callout).fixedSize(horizontal: false, vertical: true)
                }
            }
            if let note { Text(note).font(.caption).foregroundStyle(.secondary) }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(CardStyle(), in: RoundedRectangle(cornerRadius: 10))
    }
}
