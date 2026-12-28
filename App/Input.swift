import EmulatorKit
import GameController
import SwiftUI

/// Merges touch and game controller input.
final class InputState {
    var touched: Set<PadInput> = []

    var pressed: Set<PadInput> {
        var result = touched
        guard let pad = GCController.current?.extendedGamepad else { return result }
        let stick = pad.leftThumbstick
        let mapping: [(Bool, PadInput)] = [
            (pad.dpad.up.isPressed || stick.yAxis.value > 0.5, .up),
            (pad.dpad.down.isPressed || stick.yAxis.value < -0.5, .down),
            (pad.dpad.left.isPressed || stick.xAxis.value < -0.5, .left),
            (pad.dpad.right.isPressed || stick.xAxis.value > 0.5, .right),
            (pad.buttonX.isPressed, .a), (pad.buttonA.isPressed, .b), (pad.buttonB.isPressed, .c),
            (pad.leftShoulder.isPressed, .x), (pad.buttonY.isPressed, .y), (pad.rightShoulder.isPressed, .z),
            (pad.buttonMenu.isPressed, .start), (pad.buttonOptions?.isPressed ?? false, .mode),
        ]
        for (isPressed, button) in mapping where isPressed { result.insert(button) }
        return result
    }
}

struct TouchControls: View {
    let input: InputState

    var body: some View {
        VStack {
            Spacer()
            HStack(alignment: .bottom) {
                DirectionPad(input: input)
                Spacer()
                VStack(alignment: .trailing, spacing: 24) {
                    PadButton(label: "Start", button: .start, input: input)
                    HStack(spacing: 12) {
                        PadButton(label: "A", button: .a, input: input)
                        PadButton(label: "B", button: .b, input: input)
                        PadButton(label: "C", button: .c, input: input)
                    }
                }
            }
            .padding()
        }
    }
}

private struct PadButton: View {
    let label: String
    let button: PadInput
    let input: InputState

    var body: some View {
        Text(label)
            .font(.headline)
            .foregroundStyle(.white)
            .frame(width: 64, height: 64)
            .background(.white.opacity(0.2), in: Circle())
            .contentShape(Circle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in input.touched.insert(button) }
                .onEnded { _ in input.touched.remove(button) })
    }
}

/// One touch surface, so a thumb can roll between directions and hit diagonals.
private struct DirectionPad: View {
    let input: InputState
    private let size: CGFloat = 160

    var body: some View {
        Image(systemName: "dpad.fill")
            .resizable()
            .foregroundStyle(.white.opacity(0.35))
            .frame(width: size, height: size)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { update($0.location) }
                .onEnded { _ in release() })
    }

    private func release() {
        input.touched.subtract([.up, .down, .left, .right])
    }

    private func update(_ point: CGPoint) {
        release()
        let dead = size / 8
        if point.x < size / 2 - dead { input.touched.insert(.left) }
        if point.x > size / 2 + dead { input.touched.insert(.right) }
        if point.y < size / 2 - dead { input.touched.insert(.up) }
        if point.y > size / 2 + dead { input.touched.insert(.down) }
    }
}
