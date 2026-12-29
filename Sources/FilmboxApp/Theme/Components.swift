import SwiftUI

enum ToolboxButtonRole {
    case primary
    case secondary
    case ghost
}

struct ToolboxButton: View {
    let title: String
    var systemImage: String?
    var role: ToolboxButtonRole = .secondary
    var compact: Bool = false
    var fullWidth: Bool = false
    var isActive: Bool = false
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: ToolboxTheme.s2) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: compact ? 13 : 14, weight: .medium))
                }
                if !title.isEmpty {
                    Text(title)
                        .font(compact ? ToolboxTheme.small.weight(.semibold) : ToolboxTheme.body)
                }
            }
            .foregroundStyle(foregroundColor)
            .padding(.horizontal, compact ? ToolboxTheme.s3 : ToolboxTheme.s4)
            .frame(height: compact ? 32 : 40)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .background(
                RoundedRectangle(cornerRadius: ToolboxTheme.rM, style: .continuous)
                    .fill(backgroundColor)
            )
            .contentShape(RoundedRectangle(cornerRadius: ToolboxTheme.rM, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }

    private var foregroundColor: Color {
        switch role {
        case .primary: return ToolboxTheme.ink
        case .secondary: return isActive ? ToolboxTheme.ink : ToolboxTheme.text
        case .ghost: return isActive ? ToolboxTheme.text : ToolboxTheme.dim
        }
    }

    private var backgroundColor: Color {
        switch role {
        case .primary:
            return isHovered ? ToolboxTheme.accentHover : ToolboxTheme.accent
        case .secondary:
            if isActive { return ToolboxTheme.paper }
            return isHovered ? ToolboxTheme.raisedHover : ToolboxTheme.raised
        case .ghost:
            if isActive { return ToolboxTheme.raised }
            return isHovered ? ToolboxTheme.raised.opacity(0.6) : .clear
        }
    }
}

struct ToolboxSegmented<Option: Hashable>: View {
    let options: [Option]
    @Binding var selection: Option
    let label: (Option) -> String
    var compact: Bool = false

    var body: some View {
        HStack(spacing: ToolboxTheme.s1) {
            ForEach(options, id: \.self) { option in
                let isSelected = option == selection
                Button {
                    withAnimation(.easeOut(duration: 0.14)) {
                        selection = option
                    }
                } label: {
                    Text(label(option))
                        .font(compact ? ToolboxTheme.small.weight(.semibold) : ToolboxTheme.body)
                        .foregroundStyle(isSelected ? ToolboxTheme.ink : ToolboxTheme.dim)
                        .frame(maxWidth: .infinity)
                        .frame(height: compact ? 28 : 34)
                        .background(
                            RoundedRectangle(cornerRadius: ToolboxTheme.rS, style: .continuous)
                                .fill(isSelected ? ToolboxTheme.paper : .clear)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: ToolboxTheme.rS, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(ToolboxTheme.s1)
        .background(
            RoundedRectangle(cornerRadius: ToolboxTheme.rM, style: .continuous)
                .fill(ToolboxTheme.surface)
        )
    }
}

struct ToolboxSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var defaultValue: Double = 0
    var formatValue: (Double) -> String = { String(format: "%.0f", $0) }
    var onDragStart: (() -> Void)?
    var onDragEnd: (() -> Void)?

    @State private var isDragging = false

    private var fraction: Double {
        let span = range.upperBound - range.lowerBound
        guard span > 0 else { return 0 }
        return min(max((value - range.lowerBound) / span, 0), 1)
    }

    private var defaultFraction: Double {
        let span = range.upperBound - range.lowerBound
        guard span > 0 else { return 0 }
        return min(max((defaultValue - range.lowerBound) / span, 0), 1)
    }

    var body: some View {
        VStack(spacing: ToolboxTheme.s2) {
            HStack {
                Text(title)
                    .font(ToolboxTheme.small)
                    .foregroundStyle(abs(value - defaultValue) > 0.001 ? ToolboxTheme.text : ToolboxTheme.dim)
                Spacer()
                Text(formatValue(value))
                    .font(ToolboxTheme.small.monospacedDigit())
                    .foregroundStyle(abs(value - defaultValue) > 0.001 ? ToolboxTheme.paper : ToolboxTheme.faint)
                    .onTapGesture(count: 2) {
                        resetToDefault()
                    }
                    .help("Double-click to reset \(title)")
            }

            GeometryReader { geo in
                let width = max(1, geo.size.width)
                let knobX = width * fraction
                let zeroX = width * defaultFraction

                ZStack(alignment: .leading) {
                    // Track
                    Capsule()
                        .fill(ToolboxTheme.raised)
                        .frame(height: 2)

                    // Center / default tick
                    if defaultFraction > 0.01 && defaultFraction < 0.99 {
                        Rectangle()
                            .fill(ToolboxTheme.faint)
                            .frame(width: 1.5, height: 8)
                            .offset(x: zeroX - 0.75)
                    }

                    // Active fill (from default/zero to current)
                    let fillStart = min(zeroX, knobX)
                    let fillWidth = abs(knobX - zeroX)
                    Capsule()
                        .fill(ToolboxTheme.paper)
                        .frame(width: max(2, fillWidth), height: 2)
                        .offset(x: fillStart)

                    // Knob
                    Circle()
                        .fill(ToolboxTheme.paper)
                        .frame(width: isDragging ? 18 : 14, height: isDragging ? 18 : 14)
                        .shadow(color: .black.opacity(0.45), radius: 2, y: 1)
                        .offset(x: min(max(knobX - (isDragging ? 9 : 7), 0), width - (isDragging ? 18 : 14)))
                }
                .frame(height: 22)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 2)
                        .onChanged { drag in
                            if !isDragging {
                                isDragging = true
                                onDragStart?()
                            }
                            let pct = min(max(drag.location.x / width, 0), 1)
                            var next = range.lowerBound + pct * (range.upperBound - range.lowerBound)
                            // Gentle snap near default value
                            let snapThreshold = (range.upperBound - range.lowerBound) * 0.015
                            if abs(next - defaultValue) < snapThreshold {
                                next = defaultValue
                            }
                            value = next
                        }
                        .onEnded { _ in
                            isDragging = false
                            onDragEnd?()
                        }
                )
                .simultaneousGesture(
                    TapGesture(count: 2).onEnded {
                        resetToDefault()
                    }
                )
            }
            .frame(height: 22)
        }
    }

    private func resetToDefault() {
        guard abs(value - defaultValue) > 0.0001 else { return }
        onDragStart?()
        value = defaultValue
        onDragEnd?()
    }
}

struct SectionLabel: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text.uppercased())
            .font(ToolboxTheme.label)
            .tracking(0.88)
            .foregroundStyle(ToolboxTheme.dim)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct OverlayTag: View {
    let text: String
    var showDot: Bool = false

    var body: some View {
        HStack(spacing: 6) {
            if showDot {
                Circle()
                    .fill(ToolboxTheme.accent)
                    .frame(width: 6, height: 6)
            }
            Text(text.uppercased())
                .font(ToolboxTheme.label)
                .tracking(0.88)
                .foregroundStyle(ToolboxTheme.text)
        }
        .padding(.horizontal, ToolboxTheme.s2)
        .frame(height: 24)
        .background(
            RoundedRectangle(cornerRadius: ToolboxTheme.rS, style: .continuous)
                .fill(ToolboxTheme.bg.opacity(0.76))
        )
    }
}
