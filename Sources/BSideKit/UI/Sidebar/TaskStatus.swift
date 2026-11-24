import AppKit
import SwiftUI

private struct StatusDotReduceMotionKey: EnvironmentKey {
    static let defaultValue: Bool = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
}

extension EnvironmentValues {
    public var statusDotReduceMotion: Bool {
        get { self[StatusDotReduceMotionKey.self] }
        set { self[StatusDotReduceMotionKey.self] = newValue }
    }
}

/// Merge state is deliberately not an input; the separate "Merged" pill shows it.
public enum TaskStatus: Hashable, Sendable {
    case question
    case running
    case unread
    case read
    case inactive

    public static func derive(
        isBlocked: Bool,
        isVanished: Bool,
        activeChildCount: Int,
        isOpen: Bool,
        isUnread: Bool,
        needsAttention: Bool = false,
        busy: Bool = false
    ) -> TaskStatus {
        if isBlocked || isVanished || needsAttention { return .question }
        if busy || activeChildCount > 0 { return .running }
        if !isOpen { return .inactive }
        return isUnread ? .unread : .read
    }

    public func color(in palette: BSidePalette) -> Color {
        switch self {
        case .question: palette.statusNeedsAttention
        case .running: palette.statusRunning
        case .unread: palette.statusUnread
        case .read: palette.statusSuccess
        case .inactive: palette.textDisabled
        }
    }

    public var accessibilityLabel: String {
        switch self {
        case .question: "Needs attention"
        case .running: "Running"
        case .unread: "Unread"
        case .read: "Open"
        case .inactive: "Not open"
        }
    }
}

public enum TaskRowLayout {
    public static let statusDotColumnWidth: CGFloat = 14
    public static let statusDotDiameter: CGFloat = 8

    public static func dotColumnWidth(for status: TaskStatus?) -> CGFloat {
        statusDotColumnWidth
    }
}

public struct StatusDot: View {
    let status: TaskStatus
    let palette: BSidePalette

    @Environment(\.statusDotReduceMotion) private var statusDotReduceMotion
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    public init(status: TaskStatus, palette: BSidePalette) {
        self.status = status
        self.palette = palette
    }

    public var body: some View {
        PulsingDotRepresentable(
            color: status.color(in: palette),
            pulses: status == .running && !statusDotReduceMotion && !systemReduceMotion
        )
        .frame(width: TaskRowLayout.statusDotDiameter, height: TaskRowLayout.statusDotDiameter)
        .accessibilityElement()
        .accessibilityLabel(status.accessibilityLabel)
    }
}

// The pulse lives entirely in Core Animation: a SwiftUI repeatForever animation re-evaluates the glass sidebar at display rate.
private struct PulsingDotRepresentable: NSViewRepresentable {
    let color: Color
    let pulses: Bool

    func makeNSView(context: Context) -> PulsingDotView { PulsingDotView() }

    func updateNSView(_ view: PulsingDotView, context: Context) {
        view.update(color: color, pulses: pulses)
    }
}

final class PulsingDotView: NSView {
    private static let pulseKey = "pulse"
    private let glowLayers: [(spec: (radius: CGFloat, alpha: CGFloat), layer: CALayer)] = [
        ((3, 0.8), CALayer()), ((5, 0.5), CALayer()),
    ]
    private let fillLayer = CALayer()
    private var color: Color = .clear
    private var pulses = false

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = false
        for (_, glow) in glowLayers { layer?.addSublayer(glow) }
        layer?.addSublayer(fillLayer)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var intrinsicContentSize: NSSize {
        NSSize(width: TaskRowLayout.statusDotDiameter, height: TaskRowLayout.statusDotDiameter)
    }

    func update(color: Color, pulses: Bool) {
        self.color = color
        self.pulses = pulses
        applyColors()
        applyPulse()
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let path = CGPath(ellipseIn: bounds, transform: nil)
        for (_, glow) in glowLayers {
            glow.frame = bounds
            glow.shadowPath = path
        }
        fillLayer.frame = bounds
        fillLayer.cornerRadius = bounds.width / 2
        CATransaction.commit()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyColors()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(self, name: NSApplication.didBecomeActiveNotification, object: nil)
        guard window != nil else { return }
        NotificationCenter.default.addObserver(
            self, selector: #selector(appDidBecomeActive), name: NSApplication.didBecomeActiveNotification, object: nil
        )
        applyPulse()
    }

    @objc private func appDidBecomeActive() { applyPulse() }

    private func applyColors() {
        var base = NSColor.clear.cgColor
        effectiveAppearance.performAsCurrentDrawingAppearance { base = NSColor(color).cgColor }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fillLayer.backgroundColor = base
        for (spec, glow) in glowLayers {
            glow.shadowColor = base.copy(alpha: base.alpha * spec.alpha)
            glow.shadowRadius = spec.radius
            glow.shadowOpacity = 1
            glow.shadowOffset = .zero
        }
        CATransaction.commit()
    }

    private func applyPulse() {
        guard let layer else { return }
        guard pulses, window != nil else {
            layer.removeAnimation(forKey: Self.pulseKey)
            return
        }
        guard layer.animation(forKey: Self.pulseKey) == nil else { return }
        let animation = CABasicAnimation(keyPath: "opacity")
        animation.fromValue = 1.0
        animation.toValue = 0.3
        animation.duration = 0.7
        animation.autoreverses = true
        animation.repeatCount = .infinity
        animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        animation.isRemovedOnCompletion = false
        animation.preferredFrameRateRange = CAFrameRateRange(minimum: 8, maximum: 15, preferred: 12)
        layer.add(animation, forKey: Self.pulseKey)
    }
}
