import AppKit
import SwiftUI

/// Bentuk notch: telinga cekung kecil di sudut atas supaya menyatu mulus dengan tepi layar,
/// dan sudut bawah membulat.
struct NotchShape: Shape {
    var ear: CGFloat
    var radius: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(ear, radius) }
        set { ear = newValue.first; radius = newValue.second }
    }

    func path(in rect: CGRect) -> Path {
        let e = ear
        let r = max(0, min(radius, rect.height - e, (rect.width - 2 * e) / 2))
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.minX + e, y: rect.minY + e),
                       control: CGPoint(x: rect.minX + e, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.minX + e, y: rect.maxY - r))
        p.addArc(tangent1End: CGPoint(x: rect.minX + e, y: rect.maxY),
                 tangent2End: CGPoint(x: rect.minX + e + r, y: rect.maxY), radius: r)
        p.addLine(to: CGPoint(x: rect.maxX - e - r, y: rect.maxY))
        p.addArc(tangent1End: CGPoint(x: rect.maxX - e, y: rect.maxY),
                 tangent2End: CGPoint(x: rect.maxX - e, y: rect.maxY - r), radius: r)
        p.addLine(to: CGPoint(x: rect.maxX - e, y: rect.minY + e))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY),
                       control: CGPoint(x: rect.maxX - e, y: rect.minY))
        p.closeSubpath()
        return p
    }
}

/// Pinggiran bergelombang khas gaya Poni, menggantung tepat di bawah strip notch.
struct FringeShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let step: CGFloat = 21, r: CGFloat = 9
        var x = rect.midX.truncatingRemainder(dividingBy: step) - step
        while x < rect.maxX + step {
            p.addEllipse(in: CGRect(x: x - r, y: rect.minY - r, width: 2 * r, height: 2 * r))
            x += step
        }
        return p
    }
}

/// Blur + fade (+ sedikit skala/geser) untuk konten yang muncul dari notch.
struct BlurFade: ViewModifier {
    var radius: CGFloat
    var opacity: Double
    var scale: CGFloat
    var y: CGFloat

    func body(content: Content) -> some View {
        content
            .blur(radius: radius)
            .opacity(opacity)
            .scaleEffect(scale, anchor: .top)
            .offset(y: y)
    }
}

extension AnyTransition {
    /// Pindah tab: isi lama cukup memudar cepat (tanpa blur, karena blur di area besar berat digambar),
    /// isi baru masuk dengan blur tipis.
    static var tabSwitch: AnyTransition {
        .asymmetric(
            insertion: .modifier(active: BlurFade(radius: 3, opacity: 0, scale: 0.99, y: 0),
                                 identity: BlurFade(radius: 0, opacity: 1, scale: 1, y: 0))
                .animation(.easeOut(duration: 0.22).delay(0.04)),
            removal: .opacity.animation(.easeIn(duration: 0.1))
        )
    }

    static func blurFade(scale: CGFloat = 0.97, y: CGFloat = -8, radius: CGFloat = 10) -> AnyTransition {
        .modifier(active: BlurFade(radius: radius, opacity: 0, scale: scale, y: y),
                  identity: BlurFade(radius: 0, opacity: 1, scale: 1, y: 0))
    }
}

/// Tombol yang mengecil sedikit saat ditekan, dengan pantulan pegas.
struct PressStyle: ButtonStyle {
    var scale: CGFloat = 0.88

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(.spring(duration: 0.28, bounce: 0.45), value: configuration.isPressed)
    }
}

/// Aktif hanya saat merender gambar preview README (`--render-previews`).
enum PreviewMode {
    static var active = false
}

/// ScrollView biasa; saat render preview diganti stack statis.
struct PoniScroll<Content: View>: View {
    var axis: Axis = .vertical
    @ViewBuilder var content: Content

    var body: some View {
        if PreviewMode.active {
            if axis == .vertical {
                VStack(spacing: 0) { content }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .clipped()
            } else {
                HStack(spacing: 0) { content }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .clipped()
            }
        } else {
            ScrollView(axis == .vertical ? .vertical : .horizontal, showsIndicators: false) { content }
        }
    }
}

/// Spinner kecil; saat render preview diganti ikon statis.
struct PoniSpinner: View {
    var body: some View {
        if PreviewMode.active {
            Image(systemName: "circle.dashed").font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary)
        } else {
            ProgressView().controlSize(.small).scaleEffect(0.7)
        }
    }
}

/// Toggle switch; saat render preview digambar manual.
struct PoniSwitch: View {
    @Binding var isOn: Bool
    var tint: Color

    var body: some View {
        if PreviewMode.active {
            Capsule()
                .fill(isOn ? tint : Color.gray.opacity(0.35))
                .frame(width: 32, height: 19)
                .overlay(alignment: isOn ? .trailing : .leading) {
                    Circle().fill(.white).padding(2).shadow(color: .black.opacity(0.2), radius: 1, y: 0.5)
                }
        } else {
            Toggle("", isOn: $isOn).labelsHidden().toggleStyle(.switch).controlSize(.small).tint(tint)
        }
    }
}

/// Visualizer gelombang suara. Gerakannya sintetis (tanpa izin rekam audio) dan dijalankan
/// Core Animation di render server, jadi hampir tidak memakai CPU Poni. Merata saat media dijeda.
struct Visualizer: View {
    var playing: Bool
    var color: Color
    var bars = 5
    var barWidth: CGFloat = 3
    var spacing: CGFloat = 2.5
    var height: CGFloat = 16

    var body: some View {
        if PreviewMode.active {
            HStack(spacing: spacing) {
                ForEach(0..<bars, id: \.self) { i in
                    Capsule().fill(color).frame(width: barWidth, height: height * [0.45, 0.9, 0.6, 1.0, 0.5, 0.75, 0.4][i % 7])
                }
            }
            .frame(height: height)
        } else {
            VisualizerLayer(playing: playing, color: color, bars: bars, barWidth: barWidth, spacing: spacing, height: height)
        }
    }
}

struct VisualizerLayer: NSViewRepresentable {
    var playing: Bool
    var color: Color
    var bars = 5
    var barWidth: CGFloat = 3
    var spacing: CGFloat = 2.5
    var height: CGFloat = 16

    func makeNSView(context: Context) -> BarsView {
        BarsView(bars: bars, barWidth: barWidth, spacing: spacing, height: height)
    }

    func updateNSView(_ view: BarsView, context: Context) {
        view.update(color: NSColor(color), playing: playing)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: BarsView, context: Context) -> CGSize? {
        CGSize(width: CGFloat(bars) * barWidth + CGFloat(bars - 1) * spacing, height: height)
    }

    final class BarsView: NSView {
        private let bars: [CALayer]
        private let barWidth: CGFloat
        private let spacing: CGFloat
        private let height: CGFloat
        private var playing: Bool?

        private static let durations: [Double] = [0.45, 0.36, 0.52, 0.41, 0.48, 0.39, 0.55]
        private static let peaks: [CGFloat] = [0.75, 1.0, 0.62, 0.9, 0.7, 0.95, 0.66]

        init(bars count: Int, barWidth: CGFloat, spacing: CGFloat, height: CGFloat) {
            self.barWidth = barWidth
            self.spacing = spacing
            self.height = height
            bars = (0..<count).map { _ in CALayer() }
            super.init(frame: CGRect(x: 0, y: 0, width: CGFloat(count) * barWidth + CGFloat(count - 1) * spacing, height: height))
            wantsLayer = true
            for bar in bars {
                bar.cornerRadius = barWidth / 2
                bar.anchorPoint = CGPoint(x: 0.5, y: 0.5)
                bar.transform = CATransform3DMakeScale(1, 0.2, 1)
                layer?.addSublayer(bar)
            }
            place()
        }

        required init?(coder: NSCoder) { nil }

        override func layout() {
            super.layout()
            place()
        }

        /// Pakai bounds + position, bukan frame: frame ikut terdistorsi oleh transform skala bar.
        private func place() {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            let total = CGFloat(bars.count) * barWidth + CGFloat(bars.count - 1) * spacing
            let x0 = (bounds.width - total) / 2
            for (i, bar) in bars.enumerated() {
                bar.bounds = CGRect(x: 0, y: 0, width: barWidth, height: height)
                bar.position = CGPoint(x: x0 + CGFloat(i) * (barWidth + spacing) + barWidth / 2, y: bounds.midY)
            }
            CATransaction.commit()
        }

        func update(color: NSColor, playing: Bool) {
            CATransaction.begin()
            CATransaction.setAnimationDuration(0.3)
            bars.forEach { $0.backgroundColor = color.cgColor }
            CATransaction.commit()
            guard playing != self.playing else { return }
            self.playing = playing
            for (i, bar) in bars.enumerated() {
                bar.removeAnimation(forKey: "wave")
                if playing {
                    let k = i % Self.durations.count
                    let wave = CABasicAnimation(keyPath: "transform.scale.y")
                    wave.fromValue = 0.22
                    wave.toValue = Self.peaks[k]
                    wave.duration = Self.durations[k]
                    wave.autoreverses = true
                    wave.repeatCount = .infinity
                    wave.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                    wave.timeOffset = Double(i) * 0.13
                    bar.add(wave, forKey: "wave")
                } else {
                    let settle = CABasicAnimation(keyPath: "transform.scale.y")
                    settle.fromValue = bar.presentation()?.value(forKeyPath: "transform.scale.y") ?? 0.5
                    settle.toValue = 0.2
                    settle.duration = 0.25
                    bar.add(settle, forKey: "settle")
                }
                bar.transform = CATransform3DMakeScale(1, 0.2, 1)
            }
        }
    }
}

/// Hitam pekat di strip notch yang memudar ke kaca dengan kurva kosinus,
/// supaya tidak ada "garis" (Mach band) di awal maupun akhir gradasi.
struct EasedFade: View {
    var solid: CGFloat
    var fade: CGFloat

    private static let stops: [Gradient.Stop] = (0...16).map { i in
        let t = Double(i) / 16
        return Gradient.Stop(color: .black.opacity(0.5 * (1 + cos(.pi * t))), location: t)
    }

    var body: some View {
        VStack(spacing: 0) {
            Color.black.frame(height: solid)
            LinearGradient(stops: Self.stops, startPoint: .top, endPoint: .bottom).frame(height: fade)
            Spacer(minLength: 0)
        }
    }
}

/// Kaca blur di belakang jendela. Saat render preview diganti lapisan tembus pandang
/// (blur jendela butuh window server, tidak bisa digambar ImageRenderer).
struct GlassBackground: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if PreviewMode.active {
            scheme == .dark ? Color.black.opacity(0.18) : Color.white.opacity(0.35)
        } else {
            VisualEffectBlur()
        }
    }
}

private struct VisualEffectBlur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .hudWindow
        v.blendingMode = .behindWindow
        v.state = .active
        return v
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

/// Sampul album, atau pengganti bergradasi saat sampul tidak tersedia.
struct Cover: View {
    var image: NSImage?
    var tint: Color
    var radius: CGFloat

    var body: some View {
        // Gambar diletakkan sebagai overlay di kanvas kosong supaya ukuran ditentukan frame dari luar,
        // lalu dipotong ke tengah. Sampul video 16:9 tidak lagi meluber.
        Color.clear
            .overlay {
                content
            }
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }

    @ViewBuilder
    private var content: some View {
        ZStack {
            if let image {
                Image(nsImage: image).resizable().interpolation(.high).scaledToFill()
            } else {
                LinearGradient(colors: [tint.opacity(0.9), tint.opacity(0.35)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                Image(systemName: "music.note")
                    .font(.system(size: radius > 10 ? 34 : 10, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
            }
        }
    }
}
