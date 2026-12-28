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

/// On-screen pad. A plain UIKit view reading raw touches: every finger is re-mapped to buttons
/// on each touch event, so rolling a thumb, multi-touch and lost touch-ends cannot leave
/// a button stuck or stop responding the way SwiftUI drag gestures did.
struct TouchControls: UIViewRepresentable {
    let input: InputState

    func makeUIView(context: Context) -> TouchPadView { TouchPadView(input: input) }
    func updateUIView(_ view: TouchPadView, context: Context) {}
}

final class TouchPadView: UIView {
    private let input: InputState
    private let dpadSize: CGFloat = 160
    private let buttonSize: CGFloat = 64
    private let dpadView = UIImageView(image: UIImage(systemName: "dpad.fill"))
    private let buttons: [(PadInput, String)] = [(.start, "Start"), (.a, "A"), (.b, "B"), (.c, "C")]
    private var buttonViews: [PadInput: UILabel] = [:]

    init(input: InputState) {
        self.input = input
        super.init(frame: .zero)
        isMultipleTouchEnabled = true
        backgroundColor = .clear
        dpadView.tintColor = UIColor.white.withAlphaComponent(0.35)
        dpadView.contentMode = .scaleAspectFit
        addSubview(dpadView)
        for (button, title) in buttons {
            let label = UILabel()
            label.text = title
            label.textAlignment = .center
            label.font = .preferredFont(forTextStyle: .headline)
            label.textColor = .white
            label.layer.masksToBounds = true
            label.layer.cornerRadius = buttonSize / 2
            label.isUserInteractionEnabled = false
            addSubview(label)
            buttonViews[button] = label
        }
        dpadView.isUserInteractionEnabled = false
        refresh()
    }

    required init?(coder: NSCoder) { fatalError() }

    private var insets: UIEdgeInsets { window?.safeAreaInsets ?? safeAreaInsets }

    override func layoutSubviews() {
        super.layoutSubviews()
        let margin: CGFloat = 20
        let bottom = bounds.height - max(insets.bottom, 12) - margin
        dpadView.frame = CGRect(x: max(insets.left, 12) + margin, y: bottom - dpadSize, width: dpadSize, height: dpadSize)
        var x = bounds.width - max(insets.right, 12) - margin
        for button in [PadInput.c, .b, .a] {
            x -= buttonSize
            buttonViews[button]?.frame = CGRect(x: x, y: bottom - buttonSize, width: buttonSize, height: buttonSize)
            x -= 12
        }
        let rightEdge = bounds.width - max(insets.right, 12) - margin
        buttonViews[.start]?.frame = CGRect(x: rightEdge - buttonSize, y: bottom - buttonSize * 2 - 24,
                                            width: buttonSize, height: buttonSize)
    }

    override func didMoveToWindow() { setNeedsLayout() }

    // MARK: Touches

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) { update(event) }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) { update(event) }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { update(event) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { update(event) }

    /// Rebuilds the whole pressed set from the fingers that are still down.
    private func update(_ event: UIEvent?) {
        var pressed: Set<PadInput> = []
        for touch in event?.allTouches ?? [] where touch.phase != .ended && touch.phase != .cancelled {
            let point = touch.location(in: self)
            pressed.formUnion(directions(at: point))
            for (button, view) in buttonViews where view.frame.insetBy(dx: -10, dy: -10).contains(point) {
                pressed.insert(button)
            }
        }
        input.touched = pressed
        refresh()
    }

    private func directions(at point: CGPoint) -> Set<PadInput> {
        let pad = dpadView.frame
        guard pad.insetBy(dx: -20, dy: -20).contains(point) else { return [] }
        let dead = dpadSize / 8
        var result: Set<PadInput> = []
        if point.x < pad.midX - dead { result.insert(.left) }
        if point.x > pad.midX + dead { result.insert(.right) }
        if point.y < pad.midY - dead { result.insert(.up) }
        if point.y > pad.midY + dead { result.insert(.down) }
        return result
    }

    private func refresh() {
        for (button, view) in buttonViews {
            view.backgroundColor = UIColor.white.withAlphaComponent(input.touched.contains(button) ? 0.5 : 0.2)
        }
    }
}
