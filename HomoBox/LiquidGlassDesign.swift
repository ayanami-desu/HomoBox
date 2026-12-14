//
//  LiquidGlassDesign.swift
//  HomoBox
//
//  全应用共享的 macOS 26+ Liquid Glass 设计 Token 与基础 UI 组件
//

import AppKit
import SwiftUI

/// 液态玻璃设计系统命名空间：统一圆角、控件高度、间距、强调色与格式化工具
enum LG {
    enum Radius {
        nonisolated static let xs: CGFloat = 8
        nonisolated static let sm: CGFloat = 10
        nonisolated static let md: CGFloat = 12
        nonisolated static let lg: CGFloat = 14
        nonisolated static let xl: CGFloat = 16
        nonisolated static let xxl: CGFloat = 22
        nonisolated static let xxxl: CGFloat = 24
        nonisolated static let xxxxl: CGFloat = 26
        nonisolated static let full: CGFloat = 9999

        /// 严格同心圆半径计算，避免内嵌元素圆角生硬碰撞外框
        nonisolated static func concentric(outer: CGFloat, inset: CGFloat) -> CGFloat {
            max(0, outer - inset)
        }
    }

    enum ControlHeight {
        nonisolated static let xs: CGFloat = 20
        nonisolated static let sm: CGFloat = 28
        nonisolated static let md: CGFloat = 36
        nonisolated static let lg: CGFloat = 44
    }

    enum Space {
        nonisolated static let xs: CGFloat = 4
        nonisolated static let sm: CGFloat = 8
        nonisolated static let smMd: CGFloat = 10
        nonisolated static let md: CGFloat = 12
        nonisolated static let lg: CGFloat = 16
        nonisolated static let xl: CGFloat = 20
        nonisolated static let xxl: CGFloat = 24
        nonisolated static let xxxl: CGFloat = 32
    }

    /// 收敛字阶（对齐 Liquid Glass Design Spec `typography.scale`）
    enum Typography {
        nonisolated static let micro = Font.system(size: 10, weight: .semibold)
        nonisolated static let caption = Font.system(size: 11, weight: .medium)
        nonisolated static let captionRegular = Font.system(size: 11, weight: .regular)
        nonisolated static let bodySm = Font.system(size: 12, weight: .regular)
        nonisolated static let bodySmMedium = Font.system(size: 12, weight: .medium)
        nonisolated static let bodySmSemibold = Font.system(size: 12, weight: .semibold)
        nonisolated static let body = Font.system(size: 13, weight: .medium)
        nonisolated static let bodyRegular = Font.system(size: 13, weight: .regular)
        nonisolated static let bodySemibold = Font.system(size: 13, weight: .semibold)
        nonisolated static let cta = Font.system(size: 14, weight: .semibold)
        nonisolated static let titleSm = Font.system(size: 20, weight: .semibold)
        nonisolated static let titleHero = Font.system(size: 24, weight: .semibold)
        nonisolated static let mono = Font.system(size: 11, design: .monospaced)
        nonisolated static let monoBody = Font.system(size: 12, weight: .medium, design: .monospaced)
    }

    enum Accent {
        nonisolated static let blue = Color(red: 0.36, green: 0.58, blue: 0.98)
        nonisolated static let emerald = Color(red: 0.30, green: 0.86, blue: 0.56)
        nonisolated static let emeraldGlassTint = Color(red: 0.18, green: 0.86, blue: 0.48)
        nonisolated static let emeraldSolidFallback = Color(red: 0.16, green: 0.72, blue: 0.42)
        nonisolated static let amber = Color(red: 0.98, green: 0.75, blue: 0.32)
        nonisolated static let violet = Color(red: 0.68, green: 0.56, blue: 1.00)
        nonisolated static let cyan = Color(red: 0.32, green: 0.82, blue: 0.92)
        nonisolated static let coral = Color(red: 1.00, green: 0.48, blue: 0.46)

        /// 高明度粉彩底上的深墨水文字（`#0F0F0F`）
        nonisolated static let onLightAccentInk = Color(red: 0.06, green: 0.06, blue: 0.06)

        /// 深色保持粉彩原色，浅色适度加深以保证 WCAG AA 文字对比度
        nonisolated static func readableBlue(for colorScheme: ColorScheme) -> Color {
            colorScheme == .dark ? blue : Color(red: 0.14, green: 0.39, blue: 0.84)
        }

        nonisolated static func readableEmerald(for colorScheme: ColorScheme) -> Color {
            colorScheme == .dark ? emerald : Color(red: 0.06, green: 0.49, blue: 0.28)
        }

        nonisolated static func readableAmber(for colorScheme: ColorScheme) -> Color {
            colorScheme == .dark ? amber : Color(red: 0.64, green: 0.39, blue: 0.02)
        }

        nonisolated static func readableCoral(for colorScheme: ColorScheme) -> Color {
            colorScheme == .dark ? coral : Color(red: 0.78, green: 0.20, blue: 0.18)
        }

        nonisolated static func readableCyan(for colorScheme: ColorScheme) -> Color {
            colorScheme == .dark ? cyan : Color(red: 0.04, green: 0.45, blue: 0.58)
        }
    }

    /// 表面填充 Token（对齐 `darkSurface.*` 并适配浅色模式与降低透明度）
    enum Surface {
        nonisolated static func insetCard(for colorScheme: ColorScheme, reduceTransparency: Bool) -> Color {
            if colorScheme == .dark {
                return Color.white.opacity(reduceTransparency ? 0.10 : 0.065)
            } else {
                return Color.white.opacity(reduceTransparency ? 0.92 : 0.56)
            }
        }

        nonisolated static func inputField(for colorScheme: ColorScheme, reduceTransparency: Bool) -> Color {
            if colorScheme == .dark {
                return Color.black.opacity(reduceTransparency ? 0.50 : 0.36)
            } else {
                return Color.black.opacity(reduceTransparency ? 0.10 : 0.055)
            }
        }

        nonisolated static func statusPill(for colorScheme: ColorScheme, reduceTransparency: Bool) -> Color {
            if colorScheme == .dark {
                return Color.white.opacity(reduceTransparency ? 0.16 : 0.11)
            } else {
                return Color.black.opacity(reduceTransparency ? 0.12 : 0.06)
            }
        }

        nonisolated static func segmentTrack(for colorScheme: ColorScheme, reduceTransparency: Bool) -> Color {
            if colorScheme == .dark {
                return Color.black.opacity(reduceTransparency ? 0.44 : 0.28)
            } else {
                return Color.black.opacity(reduceTransparency ? 0.12 : 0.065)
            }
        }
    }

    /// 描边与发丝线 Token（对齐 `darkBorder.*` 并适配浅色模式与高对比度）
    enum Border {
        nonisolated static func cardSubtle(for colorScheme: ColorScheme, contrast: ColorSchemeContrast) -> Color {
            if colorScheme == .dark {
                return Color.white.opacity(contrast == .increased ? 0.30 : 0.07)
            } else {
                return Color.black.opacity(contrast == .increased ? 0.28 : 0.07)
            }
        }

        nonisolated static func hairlineDivider(for colorScheme: ColorScheme, contrast: ColorSchemeContrast) -> Color {
            if colorScheme == .dark {
                return Color.white.opacity(contrast == .increased ? 0.24 : 0.07)
            } else {
                return Color.black.opacity(contrast == .increased ? 0.22 : 0.07)
            }
        }

        nonisolated static func focusRing(for colorScheme: ColorScheme) -> Color {
            if colorScheme == .dark {
                return Color.white.opacity(0.38)
            } else {
                return LG.Accent.blue.opacity(0.65)
            }
        }

        nonisolated static func highContrastStroke(for colorScheme: ColorScheme) -> Color {
            colorScheme == .dark ? Color.white.opacity(0.30) : Color.black.opacity(0.28)
        }
    }

    /// 统一动效曲线（对齐 `motion.*`）
    enum Motion {
        nonisolated static let hover = Animation.easeOut(duration: 0.14)
        nonisolated static let press = Animation.easeOut(duration: 0.09)
        nonisolated static let iconHover = Animation.easeOut(duration: 0.12)
        nonisolated static let iconPress = Animation.easeOut(duration: 0.08)
        nonisolated static let disclosure = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.24)
        nonisolated static let stageTransition = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.30)
        nonisolated static let numericSpring = Animation.spring(response: 0.28, dampingFraction: 0.84)
    }

    /// 格式化实时速率（如 `1.38 MB/s`、`130 KB/s`）
    nonisolated static func formatSpeed(_ bytesPerSec: Int64) -> (value: String, unit: String) {
        let value = Double(max(0, bytesPerSec))
        let kb = 1024.0
        let mb = kb * 1024.0
        let gb = mb * 1024.0

        if value < kb {
            return (String(Int64(value)), "B/s")
        } else if value < mb {
            let scaled = value / kb
            return (String(format: scaled >= 100 ? "%.0f" : "%.1f", scaled), "KB/s")
        } else if value < gb {
            let scaled = value / mb
            return (String(format: scaled >= 100 ? "%.1f" : "%.2f", scaled), "MB/s")
        } else {
            return (String(format: "%.2f", value / gb), "GB/s")
        }
    }

    /// 格式化累计流量字节数（如 `24.6 GB`、`3.4 MB`）
    nonisolated static func formatBytes(_ bytes: Int64) -> String {
        let value = Double(max(0, bytes))
        let kb = 1024.0
        let mb = kb * 1024.0
        let gb = mb * 1024.0
        let tb = gb * 1024.0

        if value < kb {
            return "\(Int64(value)) B"
        } else if value < mb {
            let scaled = value / kb
            return scaled >= 100 ? String(format: "%.0f KB", scaled) : String(format: "%.1f KB", scaled)
        } else if value < gb {
            return String(format: "%.1f MB", value / mb)
        } else if value < tb {
            return String(format: "%.1f GB", value / gb)
        } else {
            return String(format: "%.2f TB", value / tb)
        }
    }

    /// 格式化运行时长（固定 `HH:MM:SS`）
    nonisolated static func formatDuration(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite else { return "00:00:00" }
        let total = Int(max(0, seconds))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        return String(format: "%02d:%02d:%02d", hours, minutes, secs)
    }

    /// 延迟语义色：未测速次要灰，超时/高延迟珊瑚红，中等琥珀黄，低延迟翡翠绿
    nonisolated static func delayColor(for delay: Int?) -> Color {
        switch delay {
        case nil:
            return .secondary
        case 0:
            return Accent.coral
        case let ms? where ms < 180:
            return Accent.emerald
        case let ms? where ms < 400:
            return Accent.amber
        default:
            return Accent.coral
        }
    }
}

// MARK: - 菜单栏窗体磨砂底座容器

/// 保持连续圆角与常驻活跃态的 `NSVisualEffectView` 窗体磨砂底座
private struct LGVisualEffectBackdrop: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let colorScheme: ColorScheme
    let pointerX: CGFloat

    func makeNSView(context: Context) -> RoundedVisualEffectView {
        let view = RoundedVisualEffectView()
        view.blendingMode = .behindWindow
        view.state = .active
        view.material = material
        view.appearance = NSAppearance(named: colorScheme == .dark ? .darkAqua : .aqua)
        view.pointerX = pointerX
        return view
    }

    func updateNSView(_ nsView: RoundedVisualEffectView, context: Context) {
        nsView.blendingMode = .behindWindow
        nsView.state = .active
        if nsView.material != material {
            nsView.material = material
        }
        let targetAppearance = NSAppearance(named: colorScheme == .dark ? .darkAqua : .aqua)
        if nsView.appearance?.name != targetAppearance?.name {
            nsView.appearance = targetAppearance
        }
        if nsView.pointerX != pointerX {
            nsView.pointerX = pointerX
        }
    }

    final class RoundedVisualEffectView: NSVisualEffectView {
        var pointerX: CGFloat = 0 {
            didSet { needsLayout = true }
        }
        private var maskedSize: CGSize = .zero
        private var maskedX: CGFloat?

        override func layout() {
            super.layout()
            let size = bounds.size
            guard size.width > 0, size.height > 0, maskedSize != size || maskedX != pointerX else { return }
            maskedSize = size
            maskedX = pointerX
            let path = LGPanelBubble(pointerX: pointerX).path(in: CGRect(origin: .zero, size: size)).cgPath
            maskImage = NSImage(size: size, flipped: true) { _ in
                NSColor.black.setFill()
                NSBezierPath(cgPath: path).fill()
                return true
            }
        }
    }
}

struct LGPanelBubble: Shape {
    static let tipHeight: CGFloat = 10
    let pointerX: CGFloat

    func path(in rect: CGRect) -> Path {
        let body = rect.divided(atDistance: Self.tipHeight, from: .minYEdge).remainder
        let radius = LG.Radius.xxl
        let base = RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: body)
        let halfWidth: CGFloat = 12
        let x = min(max(rect.minX + pointerX, body.minX + radius + halfWidth), body.maxX - radius - halfWidth)
        let y = body.minY
        var tip = Path()
        tip.move(to: CGPoint(x: x - halfWidth, y: y))
        tip.addCurve(to: CGPoint(x: x - 2, y: rect.minY + 1),
                     control1: CGPoint(x: x - 9, y: y), control2: CGPoint(x: x - 5, y: y - 6))
        tip.addQuadCurve(to: CGPoint(x: x + 2, y: rect.minY + 1), control: CGPoint(x: x, y: rect.minY - 1))
        tip.addCurve(to: CGPoint(x: x + halfWidth, y: y),
                     control1: CGPoint(x: x + 5, y: y - 6), control2: CGPoint(x: x + 9, y: y))
        tip.closeSubpath()
        return base.union(tip)
    }
}

/// 菜单栏单面板纯净磨砂底座容器：
/// - 窗体后向磨砂底座（`NSVisualEffectView` `.behindWindow` + `.active`）隔绝背后杂乱文字
/// - 深/浅双模纯净通透底幕 + `0.75pt` 顶部受光外框
/// 外壳本身不施加 `.glassEffect`，确保前景导航与操作按钮可合法使用原生交互液态玻璃（零玻璃叠玻璃）
struct LGPanelShell<Content: View>: View {
    let pointerX: CGFloat
    let content: Content

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    init(
        pointerX: CGFloat,
        @ViewBuilder content: () -> Content
    ) {
        self.pointerX = pointerX
        self.content = content()
    }

    var body: some View {
        let shape = LGPanelBubble(pointerX: pointerX)

        ZStack {
            backdropLayers
                .allowsHitTesting(false)

            content
                .padding(.top, LGPanelBubble.tipHeight)
        }
        .clipShape(shape)
        .overlay {
            shape
                .stroke(topLitBorderGradient, lineWidth: 0.75)
                .allowsHitTesting(false)
        }
        .contentShape(shape)
    }

    @ViewBuilder
    private var backdropLayers: some View {
        ZStack {
            // 窗体磨砂底座（降低透明度时回退为实心底幕）
            if !reduceTransparency {
                LGVisualEffectBackdrop(
                    material: colorScheme == .dark ? .hudWindow : .popover,
                    colorScheme: colorScheme,
                    pointerX: pointerX
                )
            }

            // 纯净底幕渐变
            scrimLayer
        }
    }

    @ViewBuilder
    private var scrimLayer: some View {
        if colorScheme == .dark {
            LinearGradient(
                colors: [
                    Color(white: 0.062).opacity(reduceTransparency ? 0.98 : 0.82),
                    Color(white: 0.080).opacity(reduceTransparency ? 0.98 : 0.88)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        } else if reduceTransparency {
            Color(nsColor: .windowBackgroundColor)
        } else {
            LinearGradient(
                colors: [
                    Color(white: 0.98).opacity(0.60),
                    Color(white: 0.96).opacity(0.72)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    /// 0.75pt 顶部受光外框（深色严格对齐 `darkBorder.windowTopLitGradient`）
    private var topLitBorderGradient: LinearGradient {
        if colorScheme == .dark {
            if colorSchemeContrast == .increased {
                return LinearGradient(
                    stops: [
                        .init(color: Color.white.opacity(0.44), location: 0),
                        .init(color: Color.white.opacity(0.20), location: 0.45),
                        .init(color: Color.white.opacity(0.04), location: 1)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            return LinearGradient(
                stops: [
                    .init(color: Color.white.opacity(0.24), location: 0),
                    .init(color: Color.white.opacity(0.08), location: 0.45),
                    .init(color: Color.white.opacity(0.04), location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        } else {
            if colorSchemeContrast == .increased {
                return LinearGradient(
                    colors: [Color.black.opacity(0.28), Color.black.opacity(0.28)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            return LinearGradient(
                stops: [
                    .init(color: Color.white.opacity(0.88), location: 0),
                    .init(color: Color.black.opacity(0.08), location: 0.50),
                    .init(color: Color.black.opacity(0.12), location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }
}

// MARK: - 单层内嵌卡与发丝线

/// 玻璃壳体内部的单层内嵌卡（非玻璃材质，禁止玻璃叠玻璃），
/// 浅色模式采用通透浅白微浮起质感，深色模式采用低噪暗色内嵌面，支持语义柔光渐变
struct LGInsetCard<Content: View>: View {
    var cornerRadius: CGFloat
    var padding: CGFloat
    var accentTint: Color?
    let content: Content

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    init(
        cornerRadius: CGFloat = LG.Radius.lg,
        padding: CGFloat = 12,
        accentTint: Color? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.cornerRadius = cornerRadius
        self.padding = padding
        self.accentTint = accentTint
        self.content = content()
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                ZStack {
                    shape.fill(baseFillColor)
                    if let accentTint {
                        shape.fill(
                            LinearGradient(
                                stops: [
                                    .init(color: accentTint.opacity(colorScheme == .dark ? 0.26 : 0.15), location: 0),
                                    .init(color: accentTint.opacity(colorScheme == .dark ? 0.14 : 0.08), location: 0.48),
                                    .init(color: accentTint.opacity(colorScheme == .dark ? 0.08 : 0.04), location: 1)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    }
                }
            }
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(
                    borderColor,
                    lineWidth: colorSchemeContrast == .increased ? 0.75 : 0.5
                )
            }
            .shadow(
                color: cardShadowColor,
                radius: colorScheme == .dark ? 0 : 4,
                x: 0,
                y: colorScheme == .dark ? 0 : 1.5
            )
    }

    private var baseFillColor: Color {
        LG.Surface.insetCard(for: colorScheme, reduceTransparency: reduceTransparency)
    }

    private var borderColor: Color {
        if let accentTint {
            return accentTint.opacity(colorSchemeContrast == .increased ? 0.52 : 0.28)
        }
        return LG.Border.cardSubtle(for: colorScheme, contrast: colorSchemeContrast)
    }

    private var cardShadowColor: Color {
        guard !reduceTransparency, colorScheme == .light else { return .clear }
        return Color.black.opacity(0.045)
    }
}

/// 0.5pt 发丝分隔线，替代厚重系统 Divider
struct LGHairlineDivider: View {
    var inset: CGFloat

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    init(inset: CGFloat = LG.Space.smMd) {
        self.inset = inset
    }

    var body: some View {
        Rectangle()
            .fill(LG.Border.hairlineDivider(for: colorScheme, contrast: colorSchemeContrast))
            .frame(height: 0.5)
            .padding(.horizontal, inset)
    }
}

// MARK: - 状态圆点与延迟进度条

/// 柔和外发光语义状态点
struct LGStatusDot: View {
    let color: Color
    var size: CGFloat = 6

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
            .shadow(color: reduceTransparency ? .clear : color.opacity(0.65), radius: 3, x: 0, y: 0)
    }
}

/// 延迟水平进度条：按延迟非线性映射进度长度与语义色
struct LGLatencyBar: View {
    let delay: Int?
    var height: CGFloat = 4

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let color = LG.delayColor(for: delay)
        let progress = mappedProgress

        GeometryReader { proxy in
            let width = proxy.size.width
            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(trackColor)

                if progress > 0 {
                    Capsule(style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [color, color.opacity(0.82)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(height, width * progress))
                }
            }
        }
        .frame(height: height)
        .animation(reduceMotion ? nil : LG.Motion.disclosure, value: delay)
    }

    private var trackColor: Color {
        colorScheme == .dark ? Color.white.opacity(0.10) : Color.black.opacity(0.08)
    }

    private var mappedProgress: CGFloat {
        guard let delay else { return 0 }
        if delay == 0 {
            return 1.0
        }
        // 使用平方根曲线映射延迟到 [0.10, 1.0]，使低延迟差异更直观、高延迟不至于立即顶满
        let clamped = min(Double(max(1, delay)), 600.0)
        return CGFloat(min(1.0, max(0.10, pow(clamped / 600.0, 0.5))))
    }
}

// MARK: - 实时流量曲线图

/// 实时下行（翡翠绿平滑曲线 + 渐变面积填充）与上行（紫罗兰平滑虚线）趋势图
struct LGTrafficChart: View {
    let points: [(down: Int64, up: Int64)]

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Canvas { context, size in
                let width = size.width
                let height = size.height
                guard width > 4, height > 8 else { return }

                let topInset: CGFloat = 5
                let bottomInset: CGFloat = 4
                let plotHeight = max(1, height - topInset - bottomInset)
                let baselineY = height - bottomInset

                // 2 条极淡水平辅助参考线（1/3、2/3 高度）与 1 条微弱底线
                let gridColor = colorScheme == .dark
                    ? Color.white.opacity(0.06)
                    : Color.black.opacity(0.06)
                for ratio in [1.0 / 3.0, 2.0 / 3.0] as [CGFloat] {
                    let y = topInset + plotHeight * ratio
                    var grid = Path()
                    grid.move(to: CGPoint(x: 0, y: y))
                    grid.addLine(to: CGPoint(x: width, y: y))
                    context.stroke(grid, with: .color(gridColor), lineWidth: 0.5)
                }

                // 采样不足或全零时绘制一条干净的底部基准线，避免出现孤立 1px 尖刺
                let rawDown = points.map { Double(max(0, $0.down)) }
                let rawUp = points.map { Double(max(0, $0.up)) }
                let rawPeak = max(rawDown.max() ?? 0, rawUp.max() ?? 0)

                guard points.count >= 2, rawPeak > 0 else {
                    var flat = Path()
                    flat.move(to: CGPoint(x: 0, y: baselineY))
                    flat.addLine(to: CGPoint(x: width, y: baselineY))
                    context.stroke(
                        flat,
                        with: .color(LG.Accent.emerald.opacity(points.count >= 2 ? 0.58 : 0.30)),
                        style: StrokeStyle(lineWidth: 1.5, lineCap: .round)
                    )
                    return
                }

                // 轻度三点加权平滑，缓和瞬时脉冲尖刺同时保留趋势峰值
                let smoothDown = Self.lightlySmoothed(rawDown)
                let smoothUp = Self.lightlySmoothed(rawUp)

                let smoothedPeak = max(smoothDown.max() ?? 0, smoothUp.max() ?? 0)
                let maxScale = max(1024.0, smoothedPeak) * 1.14
                let stepX = width / CGFloat(points.count - 1)

                let downCoords = smoothDown.enumerated().map { index, value in
                    let ratio = min(1.0, max(0.0, value / maxScale))
                    return CGPoint(
                        x: CGFloat(index) * stepX,
                        y: baselineY - CGFloat(ratio) * plotHeight
                    )
                }
                let upCoords = smoothUp.enumerated().map { index, value in
                    let ratio = min(1.0, max(0.0, value / maxScale))
                    return CGPoint(
                        x: CGFloat(index) * stepX,
                        y: baselineY - CGFloat(ratio) * plotHeight
                    )
                }

                let downLine = Self.monotoneCubicPath(
                    points: downCoords,
                    minY: topInset,
                    maxY: baselineY
                )

                var downArea = downLine
                if let last = downCoords.last, let first = downCoords.first {
                    downArea.addLine(to: CGPoint(x: last.x, y: baselineY))
                    downArea.addLine(to: CGPoint(x: first.x, y: baselineY))
                    downArea.closeSubpath()
                }

                // 下行曲线底部纵向柔光渐变填充
                let areaGradient = Gradient(colors: [
                    LG.Accent.emerald.opacity(colorScheme == .dark ? 0.32 : 0.22),
                    LG.Accent.emerald.opacity(colorScheme == .dark ? 0.08 : 0.05),
                    LG.Accent.emerald.opacity(0.0)
                ])
                context.fill(
                    downArea,
                    with: .linearGradient(
                        areaGradient,
                        startPoint: CGPoint(x: 0, y: topInset),
                        endPoint: CGPoint(x: 0, y: baselineY)
                    )
                )

                // 上行紫罗兰平滑细虚线（存在非零上行数据时绘制，避免空载时干扰底部基准线）
                if (rawUp.max() ?? 0) > 0 {
                    let upLine = Self.monotoneCubicPath(
                        points: upCoords,
                        minY: topInset,
                        maxY: baselineY
                    )
                    context.stroke(
                        upLine,
                        with: .color(LG.Accent.violet.opacity(colorScheme == .dark ? 0.84 : 0.78)),
                        style: StrokeStyle(lineWidth: 1.35, lineCap: .round, lineJoin: .round, dash: [4, 3])
                    )
                }

                // 下行翡翠绿柔光与主曲线
                if !reduceTransparency {
                    context.stroke(
                        downLine,
                        with: .color(LG.Accent.emerald.opacity(colorScheme == .dark ? 0.28 : 0.22)),
                        style: StrokeStyle(lineWidth: 4.0, lineCap: .round, lineJoin: .round)
                    )
                }
                context.stroke(
                    downLine,
                    with: .color(LG.Accent.emerald),
                    style: StrokeStyle(lineWidth: 2.0, lineCap: .round, lineJoin: .round)
                )
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.22), value: points.count)

            if points.count < 2 {
                Text("Waiting for traffic…")
                    .font(LG.Typography.caption)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    /// 轻度三点加权平滑（[0.2, 0.6, 0.2]），保持首尾端点与零值区间稳定
    private static func lightlySmoothed(_ values: [Double]) -> [Double] {
        guard values.count >= 3 else { return values }
        var result = values
        for index in 1 ..< (values.count - 1) {
            result[index] = values[index - 1] * 0.2 + values[index] * 0.6 + values[index + 1] * 0.2
        }
        return result
    }

    /// Fritsch-Carlson 单调三次贝塞尔插值：平滑无锯齿且严格夹紧在 [minY, maxY] 内，防止过冲越过底线
    private static func monotoneCubicPath(points: [CGPoint], minY: CGFloat, maxY: CGFloat) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)

        let count = points.count
        guard count >= 2 else { return path }
        if count == 2 {
            path.addLine(to: points[1])
            return path
        }

        // 计算每段割线斜率 d_i
        var dx = [CGFloat](repeating: 0, count: count - 1)
        var dy = [CGFloat](repeating: 0, count: count - 1)
        var slope = [CGFloat](repeating: 0, count: count - 1)
        for i in 0 ..< (count - 1) {
            dx[i] = max(0.0001, points[i + 1].x - points[i].x)
            dy[i] = points[i + 1].y - points[i].y
            slope[i] = dy[i] / dx[i]
        }

        // 初始化各点切线斜率 m_i，在局部极值点归零以防过冲
        var tangent = [CGFloat](repeating: 0, count: count)
        tangent[0] = slope[0]
        tangent[count - 1] = slope[count - 2]
        for i in 1 ..< (count - 1) {
            if slope[i - 1] * slope[i] <= 0 {
                tangent[i] = 0
            } else {
                tangent[i] = (slope[i - 1] + slope[i]) * 0.5
            }
        }

        // Fritsch-Carlson 单调约束修正
        for i in 0 ..< (count - 1) {
            if abs(slope[i]) < 0.0001 {
                tangent[i] = 0
                tangent[i + 1] = 0
            } else {
                let alpha = tangent[i] / slope[i]
                let beta = tangent[i + 1] / slope[i]
                let normSquared = alpha * alpha + beta * beta
                if normSquared > 9 {
                    let tau = 3.0 / sqrt(normSquared)
                    tangent[i] = tau * alpha * slope[i]
                    tangent[i + 1] = tau * beta * slope[i]
                }
            }
        }

        // 输出三次贝塞尔曲线段并夹紧控制点 y 范围
        for i in 0 ..< (count - 1) {
            let p0 = points[i]
            let p1 = points[i + 1]
            let thirdDx = dx[i] / 3.0

            let c1y = min(maxY, max(minY, p0.y + tangent[i] * thirdDx))
            let c2y = min(maxY, max(minY, p1.y - tangent[i + 1] * thirdDx))
            let c1 = CGPoint(x: p0.x + thirdDx, y: c1y)
            let c2 = CGPoint(x: p1.x - thirdDx, y: c2y)
            path.addCurve(to: p1, control1: c1, control2: c2)
        }

        return path
    }
}

// MARK: - 胶囊/圆角按钮样式

struct LGPillMenuLabel: View {
    let title: Text
    var statusColor: Color? = nil

    var body: some View {
        HStack(spacing: LG.Space.xs) {
            if let statusColor {
                LGStatusDot(color: statusColor, size: 6)
            }
            title.font(LG.Typography.caption)
            Image(systemName: "chevron.down")
                .font(LG.Typography.micro)
                .foregroundStyle(.secondary)
        }
    }
}

/// 胶囊与圆角按钮样式：
/// - `usesNativeGlass = true`（卡片外顶栏/底栏与独立窗口前景操作）：在四层光学微极光底座之上将原生 `.glassEffect`
///   直接作用于前景内容本身（深色 `.clear` 清透玻璃，浅色 `.regular` 常规玻璃），严禁放入 `.background` 遮挡文字；
/// - `usesNativeGlass = false`（`LGInsetCard` 内嵌卡内部与降低透明度回退）：使用哑光半透明高对比填充，严守禁止玻璃叠玻璃。
struct LGGlassPillButtonStyle: ButtonStyle {
    var isProminent: Bool = false
    var tint: Color? = nil
    var height: CGFloat = LG.ControlHeight.sm
    var cornerRadius: CGFloat? = nil
    var horizontalPadding: CGFloat = 10
    var usesNativeGlass: Bool = false
    var isCircular: Bool = false
    var prominentForeground: Color? = nil

    func makeBody(configuration: Configuration) -> some View {
        PillButtonBody(
            configuration: configuration,
            isProminent: isProminent,
            tint: tint,
            height: height,
            cornerRadius: cornerRadius,
            horizontalPadding: horizontalPadding,
            usesNativeGlass: usesNativeGlass,
            isCircular: isCircular,
            prominentForeground: prominentForeground
        )
    }

    private struct PillButtonBody: View {
        let configuration: ButtonStyle.Configuration
        let isProminent: Bool
        let tint: Color?
        let height: CGFloat
        let cornerRadius: CGFloat?
        let horizontalPadding: CGFloat
        let usesNativeGlass: Bool
        let isCircular: Bool
        let prominentForeground: Color?

        @Environment(\.colorScheme) private var colorScheme
        @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
        @Environment(\.colorSchemeContrast) private var colorSchemeContrast
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @Environment(\.isEnabled) private var isEnabled
        @State private var isHovered = false

        var body: some View {
            let baseLabel = configuration.label
                .font(height >= LG.ControlHeight.md ? LG.Typography.body : LG.Typography.bodySmMedium)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .allowsTightening(true)
                .foregroundStyle(foregroundColor)

            Group {
                if isCircular {
                    styled(
                        baseLabel.frame(width: height, height: height),
                        shape: Circle()
                    )
                } else if let radius = cornerRadius {
                    let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
                    styled(
                        baseLabel
                            .padding(.horizontal, horizontalPadding)
                            .frame(height: height),
                        shape: shape
                    )
                } else {
                    let shape = Capsule(style: .continuous)
                    styled(
                        baseLabel
                            .padding(.horizontal, horizontalPadding)
                            .frame(height: height),
                        shape: shape
                    )
                }
            }
            .scaleEffect(scaleValue)
            .animation(reduceMotion ? nil : (isCircular ? LG.Motion.iconHover : LG.Motion.hover), value: isHovered)
            .animation(reduceMotion ? nil : (isCircular ? LG.Motion.iconPress : LG.Motion.press), value: configuration.isPressed)
            .onHover { hovering in
                isHovered = hovering
            }
        }

        @ViewBuilder
        private func styled<S: InsettableShape>(_ content: some View, shape: S) -> some View {
            if usesNativeGlass && !reduceTransparency {
                // 原生液态玻璃直接修饰前景内容本身，绝不在 .background 中放 Color.clear.glassEffect
                content
                    .contentShape(shape)
                    .glassEffect(resolvedGlass, in: shape)
                    .overlay {
                        if colorSchemeContrast == .increased {
                            shape.strokeBorder(LG.Border.highContrastStroke(for: colorScheme), lineWidth: 0.75)
                        }
                    }
            } else {
                content
                    .background {
                        pillSurfaceBackground(shape: shape)
                    }
                    .clipShape(shape)
                    .overlay {
                        shape.strokeBorder(
                            surfaceBorderColor,
                            lineWidth: colorSchemeContrast == .increased ? 0.75 : 0.5
                        )
                    }
                    .shadow(
                        color: pillShadowColor,
                        radius: isProminent ? 4 : 2,
                        x: 0,
                        y: isProminent ? 1.5 : 1
                    )
                    .contentShape(shape)
            }
        }

        @ViewBuilder
        private func pillSurfaceBackground<S: InsettableShape>(shape: S) -> some View {
            if isProminent {
                let baseTint = tint ?? LG.Accent.blue
                let topOpacity: Double = !isEnabled ? 0.36 : (configuration.isPressed ? 0.86 : (isHovered ? 1.0 : 0.96))
                let bottomOpacity: Double = !isEnabled ? 0.30 : (configuration.isPressed ? 0.76 : (isHovered ? 0.90 : 0.84))
                shape.fill(
                    LinearGradient(
                        colors: [baseTint.opacity(topOpacity), baseTint.opacity(bottomOpacity)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            } else {
                shape.fill(nonProminentFillColor)
            }
        }

        private var nonProminentFillColor: Color {
            if let tint {
                let opacity: Double
                if !isEnabled {
                    opacity = 0.06
                } else if colorScheme == .dark {
                    opacity = configuration.isPressed ? 0.28 : (isHovered ? 0.22 : 0.15)
                } else {
                    opacity = configuration.isPressed ? 0.22 : (isHovered ? 0.17 : 0.12)
                }
                return tint.opacity(opacity)
            } else if colorScheme == .dark {
                let opacity: Double
                if reduceTransparency {
                    opacity = configuration.isPressed ? 0.22 : (isHovered ? 0.18 : 0.13)
                } else {
                    opacity = configuration.isPressed ? 0.18 : (isHovered ? 0.15 : 0.10)
                }
                return Color.white.opacity(opacity)
            } else {
                let opacity: Double
                if reduceTransparency {
                    opacity = configuration.isPressed ? 0.82 : (isHovered ? 0.96 : 0.90)
                } else {
                    opacity = configuration.isPressed ? 0.54 : (isHovered ? 0.84 : 0.68)
                }
                return Color.white.opacity(opacity)
            }
        }

        private var resolvedGlass: Glass {
            if colorScheme == .dark {
                // 深色微极光底座使用 .clear 清透玻璃：折射感强、边缘高光锐利
                if isProminent {
                    let baseTint = tint ?? LG.Accent.blue
                    let opacity: Double = isEnabled
                        ? (configuration.isPressed ? 0.86 : (isHovered ? 0.94 : 0.80))
                        : 0.36
                    return .clear.tint(baseTint.opacity(opacity)).interactive(isEnabled)
                } else if let tint {
                    let opacity: Double = isEnabled
                        ? (configuration.isPressed ? 0.30 : (isHovered ? 0.22 : 0.15))
                        : 0.06
                    return .clear.tint(tint.opacity(opacity)).interactive(isEnabled)
                } else {
                    let opacity: Double = isEnabled
                        ? (configuration.isPressed ? 0.18 : (isHovered ? 0.12 : 0.06))
                        : 0.03
                    return .clear.tint(Color.white.opacity(opacity)).interactive(isEnabled)
                }
            } else {
                // 浅色微极光底座使用 .regular 常规玻璃：在淡彩光晕上折射鲜活、立体高光清晰
                if isProminent {
                    let baseTint = tint ?? LG.Accent.blue
                    let opacity: Double = isEnabled
                        ? (configuration.isPressed ? 0.88 : (isHovered ? 0.96 : 0.82))
                        : 0.38
                    return .regular.tint(baseTint.opacity(opacity)).interactive(isEnabled)
                } else if let tint {
                    let opacity: Double = isEnabled
                        ? (configuration.isPressed ? 0.28 : (isHovered ? 0.20 : 0.14))
                        : 0.06
                    return .regular.tint(tint.opacity(opacity)).interactive(isEnabled)
                } else if isEnabled && configuration.isPressed {
                    return .regular.tint(LG.Accent.blue.opacity(0.08)).interactive(true)
                } else if isEnabled && isHovered {
                    return .regular.tint(Color.white.opacity(0.16)).interactive(true)
                } else {
                    return .regular.interactive(isEnabled)
                }
            }
        }

        private var isLightPastelTint: Bool {
            guard let tint else { return false }
            return tint == LG.Accent.amber
                || tint == LG.Accent.cyan
                || tint == LG.Accent.emerald
        }

        private var foregroundColor: Color {
            if !isEnabled {
                if isProminent {
                    if let prominentForeground {
                        return prominentForeground.opacity(0.55)
                    }
                    return isLightPastelTint
                        ? LG.Accent.onLightAccentInk.opacity(0.55)
                        : Color.white.opacity(0.55)
                }
                if let tint { return tint.opacity(0.45) }
                if usesNativeGlass && !reduceTransparency && colorScheme == .dark {
                    return Color.white.opacity(0.40)
                }
                return Color.secondary.opacity(0.58)
            }
            if isProminent {
                if let prominentForeground {
                    return prominentForeground
                }
                return isLightPastelTint
                    ? LG.Accent.onLightAccentInk
                    : Color.white.opacity(0.98)
            }
            if let tint {
                return tint
            }
            if usesNativeGlass && !reduceTransparency && colorScheme == .dark {
                return Color.white.opacity(isHovered ? 0.98 : 0.88)
            }
            return .primary
        }

        private var surfaceBorderColor: Color {
            if isProminent {
                let baseTint = tint ?? LG.Accent.blue
                return colorSchemeContrast == .increased
                    ? Color.white.opacity(0.45)
                    : baseTint.opacity(0.32)
            }
            if let tint {
                return tint.opacity(colorSchemeContrast == .increased ? 0.52 : 0.24)
            }
            if colorSchemeContrast == .increased {
                return LG.Border.highContrastStroke(for: colorScheme)
            }
            if colorScheme == .dark {
                return Color.white.opacity(isHovered ? 0.18 : 0.11)
            } else {
                return Color.black.opacity(isHovered ? 0.14 : 0.09)
            }
        }

        private var pillShadowColor: Color {
            guard !reduceTransparency else { return .clear }
            if isProminent {
                let baseTint = tint ?? LG.Accent.blue
                return baseTint.opacity(isEnabled ? 0.28 : 0.0)
            }
            if colorScheme == .light && tint == nil {
                return Color.black.opacity(0.05)
            }
            return .clear
        }

        private var scaleValue: CGFloat {
            guard !reduceMotion, isEnabled else { return 1.0 }
            if isCircular {
                if configuration.isPressed { return 0.96 }
                if isHovered { return 1.04 }
                return 1.0
            }
            if configuration.isPressed { return 0.985 }
            if isHovered { return 1.01 }
            return 1.0
        }
    }
}

// MARK: - 卡片内行按钮样式

/// 单层内嵌卡内的行按钮样式：提供轻量悬停高亮与选中态染色（非玻璃材质）
struct LGCardRowButtonStyle: ButtonStyle {
    var isSelected: Bool = false
    var cornerRadius: CGFloat = LG.Radius.sm
    var horizontalPadding: CGFloat = 8
    var verticalPadding: CGFloat = 6
    var accentColor: Color = LG.Accent.blue
    var expandsWidth: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        CardRowBody(
            configuration: configuration,
            isSelected: isSelected,
            cornerRadius: cornerRadius,
            horizontalPadding: horizontalPadding,
            verticalPadding: verticalPadding,
            accentColor: accentColor,
            expandsWidth: expandsWidth
        )
    }

    private struct CardRowBody: View {
        let configuration: ButtonStyle.Configuration
        let isSelected: Bool
        let cornerRadius: CGFloat
        let horizontalPadding: CGFloat
        let verticalPadding: CGFloat
        let accentColor: Color
        let expandsWidth: Bool

        @Environment(\.colorScheme) private var colorScheme
        @Environment(\.colorSchemeContrast) private var colorSchemeContrast
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @Environment(\.isEnabled) private var isEnabled
        @State private var isHovered = false

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

            configuration.label
                .padding(.horizontal, horizontalPadding)
                .padding(.vertical, verticalPadding)
                .frame(maxWidth: expandsWidth ? .infinity : nil, alignment: expandsWidth ? .leading : .center)
                .background {
                    shape.fill(backgroundColor)
                }
                .overlay {
                    if isSelected {
                        shape.strokeBorder(
                            accentColor.opacity(colorSchemeContrast == .increased ? 0.55 : 0.34),
                            lineWidth: colorSchemeContrast == .increased ? 0.75 : 0.5
                        )
                    }
                }
                .contentShape(shape)
                .animation(reduceMotion ? nil : LG.Motion.iconHover, value: isHovered)
                .onHover { hovering in
                    isHovered = hovering
                }
        }

        private var backgroundColor: Color {
            if isSelected {
                if colorScheme == .dark {
                    return accentColor.opacity(isHovered && isEnabled ? 0.24 : 0.18)
                } else {
                    return accentColor.opacity(isHovered && isEnabled ? 0.18 : 0.13)
                }
            }
            guard isEnabled else { return .clear }
            if configuration.isPressed {
                return colorScheme == .dark ? Color.white.opacity(0.11) : Color.black.opacity(0.08)
            }
            if isHovered {
                return colorScheme == .dark ? Color.white.opacity(0.06) : Color.black.opacity(0.045)
            }
            return .clear
        }
    }
}

// MARK: - 凹槽轨道分段选择器（支持原生液态玻璃融合滑块）

/// 精致凹槽轨道分段选择器：
/// - `usesNativeGlass = true` 且未开启降低透明度时，外层以 `GlassEffectContainer` 编组，选中项前景视图本身直接应用
///   原生 `.glassEffect` + `.glassEffectID` 实现 macOS 26 液态胶囊融合滑移；
/// - `usesNativeGlass = false` 或降低透明度时，回退为哑光渐变胶囊滑块，避免内嵌卡内部玻璃叠玻璃。
struct LGSegmentedControl<Item: Hashable & Identifiable>: View {
    let items: [Item]
    @Binding var selection: Item
    var height: CGFloat
    var activeTint: Color
    var compact: Bool
    var equalWidth: Bool
    var usesNativeGlass: Bool
    let title: (Item) -> String
    var systemImage: ((Item) -> String?)?

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var segmentNamespace

    init(
        items: [Item],
        selection: Binding<Item>,
        height: CGFloat = LG.ControlHeight.sm,
        activeTint: Color = LG.Accent.blue,
        compact: Bool = false,
        equalWidth: Bool = false,
        usesNativeGlass: Bool = false,
        title: @escaping (Item) -> String,
        systemImage: ((Item) -> String?)? = nil
    ) {
        self.items = items
        self._selection = selection
        self.height = height
        self.activeTint = activeTint
        self.compact = compact
        self.equalWidth = equalWidth
        self.usesNativeGlass = usesNativeGlass
        self.title = title
        self.systemImage = systemImage
    }

    var body: some View {
        let trackShape = Capsule(style: .continuous)
        let expandsEqually = equalWidth || !compact
        let activeNativeGlass = usesNativeGlass && !reduceTransparency

        Group {
            if activeNativeGlass {
                GlassEffectContainer(spacing: LG.Space.xs) {
                    segmentRow(expandsEqually: expandsEqually, activeNativeGlass: true)
                }
            } else {
                segmentRow(expandsEqually: expandsEqually, activeNativeGlass: false)
            }
        }
        .padding(2)
        .frame(maxWidth: expandsEqually ? .infinity : nil)
        .frame(height: height)
        .background {
            trackShape.fill(LG.Surface.segmentTrack(for: colorScheme, reduceTransparency: reduceTransparency))
        }
        .overlay {
            trackShape.strokeBorder(
                LG.Border.cardSubtle(for: colorScheme, contrast: colorSchemeContrast),
                lineWidth: colorSchemeContrast == .increased ? 0.75 : 0.5
            )
        }
        .clipShape(trackShape)
    }

    private func segmentRow(expandsEqually: Bool, activeNativeGlass: Bool) -> some View {
        HStack(spacing: 2) {
            ForEach(items) { item in
                SegmentButton(
                    isSelected: selection == item,
                    title: title(item),
                    systemImage: systemImage?(item),
                    height: max(20, height - 4),
                    compact: compact,
                    expandsEqually: expandsEqually,
                    activeTint: activeTint,
                    activeNativeGlass: activeNativeGlass,
                    namespace: segmentNamespace,
                    reduceTransparency: reduceTransparency,
                    colorScheme: colorScheme,
                    colorSchemeContrast: colorSchemeContrast
                ) {
                    guard selection != item else { return }
                    if reduceMotion {
                        selection = item
                    } else {
                        withAnimation(LG.Motion.numericSpring) {
                            selection = item
                        }
                    }
                }
            }
        }
    }

    private struct SegmentButton: View {
        let isSelected: Bool
        let title: String
        let systemImage: String?
        let height: CGFloat
        let compact: Bool
        let expandsEqually: Bool
        let activeTint: Color
        let activeNativeGlass: Bool
        let namespace: Namespace.ID
        let reduceTransparency: Bool
        let colorScheme: ColorScheme
        let colorSchemeContrast: ColorSchemeContrast
        let action: () -> Void

        @State private var isHovered = false

        var body: some View {
            Button(action: action) {
                styledLabel
            }
            .buttonStyle(.plain)
            .onHover { hovering in
                isHovered = hovering
            }
        }

        @ViewBuilder
        private var styledLabel: some View {
            let thumbShape = Capsule(style: .continuous)
            let baseLabel = HStack(spacing: 4) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(compact ? LG.Typography.micro : LG.Typography.caption)
                }
                Text(title)
                    .font(compact ? LG.Typography.caption : LG.Typography.bodySmMedium)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .allowsTightening(true)
            }
            .foregroundStyle(foregroundColor)
            .padding(.horizontal, expandsEqually ? 6 : (compact ? 9 : 10))
            .frame(maxWidth: expandsEqually ? .infinity : nil)
            .frame(height: height)

            if activeNativeGlass {
                if isSelected {
                    // 原生液态玻璃直接修饰选中态前景视图本身（绝不放进 .background，防止遮挡文字）
                    let activeGlass: Glass = colorScheme == .dark
                        ? .clear.tint(activeTint.opacity(0.76)).interactive(true)
                        : .regular.tint(activeTint.opacity(0.84)).interactive(true)

                    baseLabel
                        .contentShape(thumbShape)
                        .glassEffect(activeGlass, in: thumbShape)
                        .glassEffectID("activeSegment", in: namespace)
                        .overlay {
                            if colorSchemeContrast == .increased {
                                thumbShape.strokeBorder(
                                    LG.Border.highContrastStroke(for: colorScheme),
                                    lineWidth: 0.75
                                )
                            }
                        }
                } else {
                    baseLabel
                        .background {
                            if isHovered {
                                thumbShape.fill(
                                    colorScheme == .dark ? Color.white.opacity(0.07) : Color.black.opacity(0.055)
                                )
                            }
                        }
                        .contentShape(thumbShape)
                }
            } else {
                baseLabel
                    .background {
                        if isSelected {
                            Group {
                                if reduceTransparency {
                                    thumbShape.fill(activeTint)
                                } else {
                                    thumbShape.fill(
                                        LinearGradient(
                                            colors: [activeTint, activeTint.opacity(0.86)],
                                            startPoint: .top,
                                            endPoint: .bottom
                                        )
                                    )
                                }
                            }
                            .shadow(
                                color: reduceTransparency ? .clear : activeTint.opacity(0.32),
                                radius: 4,
                                x: 0,
                                y: 1.5
                            )
                            .matchedGeometryEffect(id: "activeSegment", in: namespace)
                        } else if isHovered {
                            thumbShape.fill(
                                colorScheme == .dark ? Color.white.opacity(0.07) : Color.black.opacity(0.055)
                            )
                        }
                    }
                    .contentShape(thumbShape)
            }
        }

        private var isLightPastelActiveTint: Bool {
            activeTint == LG.Accent.amber
                || activeTint == LG.Accent.cyan
                || activeTint == LG.Accent.emerald
        }

        private var foregroundColor: Color {
            if isSelected {
                return isLightPastelActiveTint ? LG.Accent.onLightAccentInk : Color.white.opacity(0.98)
            }
            if colorScheme == .dark {
                return Color.white.opacity(isHovered ? 0.90 : 0.72)
            } else {
                return Color.primary.opacity(isHovered ? 0.92 : 0.75)
            }
        }
    }
}

// MARK: - 统一搜索框与输入聚焦描边

/// 统一 Liquid Glass 风格搜索框：使用 `LG.Surface.inputField` 底色与 `LG.Border.focusRing` 聚焦态，
/// 完整响应降低透明度、高对比度与减弱动态效果
struct LGSearchField: View {
    let placeholder: LocalizedStringKey
    @Binding var text: String
    var height: CGFloat
    var cornerRadius: CGFloat

    @FocusState private var isFocused: Bool
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        _ placeholder: LocalizedStringKey,
        text: Binding<String>,
        height: CGFloat = LG.ControlHeight.sm,
        cornerRadius: CGFloat = LG.Radius.sm
    ) {
        self.placeholder = placeholder
        self._text = text
        self.height = height
        self.cornerRadius = cornerRadius
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(LG.Typography.caption)
                .foregroundStyle(isFocused ? .primary : .secondary)

            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .font(LG.Typography.bodySm)
                .focused($isFocused)

            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(LG.Typography.caption)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, LG.Space.smMd)
        .frame(height: height)
        .background {
            shape.fill(LG.Surface.inputField(for: colorScheme, reduceTransparency: reduceTransparency))
        }
        .overlay {
            shape.strokeBorder(
                isFocused
                    ? LG.Border.focusRing(for: colorScheme)
                    : LG.Border.cardSubtle(for: colorScheme, contrast: colorSchemeContrast),
                lineWidth: isFocused ? 1 : (colorSchemeContrast == .increased ? 0.75 : 0.5)
            )
        }
        .clipShape(shape)
        .animation(reduceMotion ? nil : LG.Motion.hover, value: isFocused)
    }
}

private struct LGInputFocusBorderModifier: ViewModifier {
    let isFocused: Bool
    let cornerRadius: CGFloat

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        content
            .overlay {
                shape.strokeBorder(
                    isFocused ? LG.Border.focusRing(for: colorScheme) : .clear,
                    lineWidth: 1
                )
            }
            .animation(reduceMotion ? nil : LG.Motion.hover, value: isFocused)
    }
}

// MARK: - 视图修饰器

extension View {
    /// 为独立窗口单行输入行提供统一 `1pt LG.Border.focusRing` 聚焦态
    func lgInputFocusBorder(isFocused: Bool, cornerRadius: CGFloat = LG.Radius.sm) -> some View {
        modifier(LGInputFocusBorderModifier(isFocused: isFocused, cornerRadius: cornerRadius))
    }

    /// 为可滚动内容添加顶部与底部渐隐遮罩，提升边界过渡柔和度
    func lgScrollEdgeFade(top: CGFloat = 8, bottom: CGFloat = 14) -> some View {
        mask {
            VStack(spacing: 0) {
                if top > 0 {
                    LinearGradient(
                        colors: [.clear, .black],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: top)
                }
                Color.black
                if bottom > 0 {
                    LinearGradient(
                        colors: [.black, .clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: bottom)
                }
            }
        }
    }
}
