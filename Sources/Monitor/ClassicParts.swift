import SwiftUI
import AppKit

// Skeuomorphic building blocks for the "クラシック" theme: brushed aluminium,
// screwed-down plates, analog dials, a glass thermometer and a spinning fan.

enum Retro {
    static let ink = Color(red: 0.13, green: 0.12, blue: 0.10)
    static let faceLight = Color(red: 0.99, green: 0.97, blue: 0.90)
    static let faceDark = Color(red: 0.86, green: 0.82, blue: 0.71)
    static let needle = Color(red: 0.80, green: 0.11, blue: 0.07)
    static let lcdBG = Color(red: 0.04, green: 0.07, blue: 0.05)
    static let lcd = Color(red: 0.52, green: 1.0, blue: 0.62)
    static let amber = Color(red: 1.0, green: 0.70, blue: 0.22)
    static let ledGreen = Color(red: 0.30, green: 0.95, blue: 0.30)
    static let ledAmber = Color(red: 1.0, green: 0.72, blue: 0.10)
    static let ledRed = Color(red: 1.0, green: 0.20, blue: 0.15)
    static let chrome = AngularGradient(colors: [Color(white: 0.98), Color(white: 0.50), Color(white: 0.92),
                                                 Color(white: 0.42), Color(white: 0.98)], center: .center)
}

// MARK: - Brushed aluminium texture (rendered once)

enum BrushedMetal {
    static let image: NSImage = {
        let w = 720, h = 1600
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8,
                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        let ctx = NSGraphicsContext.current!.cgContext
        let base = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                              colors: [NSColor(white: 0.88, alpha: 1).cgColor, NSColor(white: 0.76, alpha: 1).cgColor] as CFArray,
                              locations: [0, 1])!
        ctx.drawLinearGradient(base, start: CGPoint(x: 0, y: h), end: .zero, options: [])
        // Deterministic noise so the texture is identical every launch.
        var seed: UInt64 = 0x9E37_79B9_7F4A_7C15
        func rnd() -> Double {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(seed >> 11) / Double(1 << 53)
        }
        for _ in 0..<9000 {
            let light = rnd() > 0.5
            ctx.setFillColor((light ? NSColor.white : NSColor.black).withAlphaComponent(0.012 + rnd() * 0.045).cgColor)
            ctx.fill(CGRect(x: rnd() * Double(w) - 150, y: rnd() * Double(h), width: 80 + rnd() * 600, height: 0.6 + rnd() * 1.2))
        }
        NSGraphicsContext.restoreGraphicsState()
        let img = NSImage(size: NSSize(width: w / 2, height: h / 2))
        img.addRepresentation(rep)
        return img
    }()
}

struct BrushedBackground: View {
    var tint: Double = 1
    var body: some View {
        Image(nsImage: BrushedMetal.image)
            .resizable()
            .colorMultiply(Color(white: tint))
    }
}

// MARK: - Plate, screws, engraved text

struct Screw: View {
    var angle: Double = 30
    var body: some View {
        ZStack {
            Circle().fill(LinearGradient(colors: [Color(white: 0.97), Color(white: 0.52)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
            Circle().strokeBorder(Color.black.opacity(0.35), lineWidth: 0.5)
            Capsule().fill(Color.black.opacity(0.55)).frame(width: 1.3).padding(1.6)
                .rotationEffect(.degrees(angle))
        }
        .frame(width: 8, height: 8)
        .shadow(color: .black.opacity(0.35), radius: 0.4, y: 0.6)
    }
}

/// Letterpress text: dark ink with a 1 px white highlight below.
struct Engraved: View {
    let text: String
    var size: CGFloat = 10
    var body: some View {
        Text(text)
            .font(.system(size: size, weight: .heavy))
            .kerning(1.2)
            .foregroundStyle(Color(white: 0.27))
            .shadow(color: .white.opacity(0.75), radius: 0, x: 0, y: 1)
    }
}

struct Plate<Content: View>: View {
    let title: String
    var subtitle: String? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 9) {
            HStack(spacing: 6) {
                Engraved(text: title, size: 11)
                if let subtitle { Engraved(text: subtitle, size: 8).opacity(0.75) }
            }
            content
        }
        .padding(.horizontal, 14).padding(.top, 9).padding(.bottom, 12)
        .frame(maxWidth: .infinity)
        .background(
            ZStack {
                BrushedBackground()
                LinearGradient(colors: [.white.opacity(0.18), .black.opacity(0.06)], startPoint: .top, endPoint: .bottom)
            }
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [.white.opacity(0.95), .black.opacity(0.35)],
                                                 startPoint: .top, endPoint: .bottom), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.45), radius: 2.5, y: 2)
        )
        .overlay(alignment: .topLeading) { Screw(angle: 25).padding(5) }
        .overlay(alignment: .topTrailing) { Screw(angle: 110).padding(5) }
        .overlay(alignment: .bottomLeading) { Screw(angle: 160).padding(5) }
        .overlay(alignment: .bottomTrailing) { Screw(angle: 70).padding(5) }
    }
}

/// A recessed dark window (for LEDs and LCD text).
struct Recess<Content: View>: View {
    var corner: CGFloat = 5
    @ViewBuilder var content: Content
    var body: some View {
        content
            .background(
                RoundedRectangle(cornerRadius: corner).fill(Retro.lcdBG)
                    .overlay(RoundedRectangle(cornerRadius: corner)
                        .strokeBorder(LinearGradient(colors: [.black.opacity(0.9), .white.opacity(0.7)],
                                                     startPoint: .top, endPoint: .bottom), lineWidth: 1.2))
            )
            .overlay(Scanlines().clipShape(RoundedRectangle(cornerRadius: corner)).allowsHitTesting(false))
            .overlay(
                LinearGradient(colors: [.white.opacity(0.07), .clear], startPoint: .top, endPoint: .center)
                    .clipShape(RoundedRectangle(cornerRadius: corner)).allowsHitTesting(false)
            )
    }
}

struct Scanlines: View {
    var body: some View {
        Canvas { ctx, size in
            var y: CGFloat = 0
            while y < size.height {
                ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1)), with: .color(.black.opacity(0.22)))
                y += 2
            }
        }
    }
}

// MARK: - LCD text

struct LCDText: View {
    let text: String
    var size: CGFloat = 12
    var color: Color = Retro.lcd
    var body: some View {
        Text(text)
            .font(.system(size: size, weight: .semibold, design: .monospaced))
            .foregroundStyle(color)
            .shadow(color: color.opacity(0.75), radius: 2.5)
            .lineLimit(1)
            .fixedSize()
    }
}

struct LCDReadout: View {
    let text: String
    var size: CGFloat = 12
    var color: Color = Retro.lcd
    var body: some View {
        Recess(corner: 3) {
            LCDText(text: text, size: size, color: color)
                .padding(.horizontal, 5).padding(.vertical, 2)
        }
    }
}

struct LCDScreen: View {
    let rows: [(String, String)]
    var color: Color = Retro.lcd
    var body: some View {
        Recess {
            VStack(spacing: 4) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    HStack(spacing: 8) {
                        Text(row.0).foregroundStyle(color.opacity(0.55)).lineLimit(1).truncationMode(.middle)
                        Spacer(minLength: 4)
                        Text(row.1).foregroundStyle(color).shadow(color: color.opacity(0.7), radius: 2).lineLimit(1)
                    }
                }
            }
            .font(.system(size: 11, weight: .medium, design: .monospaced))
            .padding(.horizontal, 9).padding(.vertical, 8)
        }
    }
}

// MARK: - Analog gauge

/// 270° dial with a cream face, red zone, gliding needle and a glass dome.
/// `second` draws a second (black) needle, for paired readings like ↓/↑.
struct AnalogGauge: View {
    let value: Double            // 0...1
    var second: Double? = nil
    let unit: String
    let ticks: [String]
    var redFrom: Double = 0.8
    let readout: String
    var size: CGFloat = 148
    /// Seconds the needle takes to travel to a new reading (≈ the sampling interval).
    var glide: Double = 2

    static func angle(_ v: Double) -> Double { -135 + 270 * min(max(v, 0), 1) }

    var body: some View {
        let r = size / 2
        ZStack {
            // Chrome bezel (the only shadowed layer, so moving needles don't re-blur it)
            Circle().fill(Retro.chrome)
                .shadow(color: .black.opacity(0.35), radius: 2, y: 2)
            Circle().strokeBorder(Color.black.opacity(0.4), lineWidth: 0.8)
            // Face
            Circle()
                .fill(RadialGradient(colors: [Retro.faceLight, Retro.faceDark], center: .init(x: 0.5, y: 0.4),
                                     startRadius: r * 0.1, endRadius: r))
                .padding(r * 0.08)
                .overlay(Circle().stroke(Color.black.opacity(0.35), lineWidth: 2).blur(radius: 1.5).padding(r * 0.08))
            GaugeDial(unit: unit, ticks: ticks, redFrom: redFrom)
                .padding(r * 0.08)
            LCDReadout(text: readout, size: r * 0.13)
                .offset(y: r * 0.64)
            // Needles live in Core Animation layers: the sweep runs in the render
            // server, so a moving needle doesn't make SwiftUI redraw the whole panel.
            if let second {
                needle(Self.angle(second), length: r * 0.66, color: Retro.ink)
            }
            needle(Self.angle(value), length: r * 0.70, color: Retro.needle)
            // Hub
            Circle().fill(Retro.chrome).frame(width: r * 0.17, height: r * 0.17)
                .shadow(color: .black.opacity(0.4), radius: 1, y: 1)
            // Glass dome
            Ellipse()
                .fill(LinearGradient(colors: [.white.opacity(0.55), .white.opacity(0)], startPoint: .top, endPoint: .bottom))
                .frame(width: r * 1.35, height: r * 0.8)
                .offset(y: -r * 0.42)
                .allowsHitTesting(false)
        }
        .frame(width: size, height: size)
    }
}

extension AnalogGauge {
    /// Offscreen rendering (`--render`) can't draw AppKit layers, so it gets a static SwiftUI needle.
    @ViewBuilder
    func needle(_ angle: Double, length: CGFloat, color: Color) -> some View {
        if OffscreenRender.active {
            ZStack {
                StaticNeedle(length: length).fill(Color.black.opacity(0.22)).offset(x: 1.5, y: 2)
                StaticNeedle(length: length).fill(color)
            }
            .rotationEffect(.degrees(angle))
        } else {
            NeedleLayer(angle: angle, length: length, color: NSColor(color), glide: glide)
        }
    }
}

enum OffscreenRender {
    nonisolated(unsafe) static var active = false
}

private struct StaticNeedle: Shape {
    let length: CGFloat
    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        var p = Path()
        p.move(to: CGPoint(x: c.x, y: c.y - length))
        p.addLine(to: CGPoint(x: c.x + 2.6, y: c.y))
        p.addLine(to: CGPoint(x: c.x + 1.8, y: c.y + length * 0.2))
        p.addLine(to: CGPoint(x: c.x - 1.8, y: c.y + length * 0.2))
        p.addLine(to: CGPoint(x: c.x - 2.6, y: c.y))
        p.closeSubpath()
        return p
    }
}

/// A gauge needle as a CAShapeLayer. Each new reading starts a smooth (cubic Hermite)
/// sweep from the needle's current position and speed, lasting about one sampling
/// interval, so the needle keeps moving without jerks (it trails the data by one sample).
struct NeedleLayer: NSViewRepresentable {
    let angle: Double      // degrees, 0 = up, clockwise positive
    let length: CGFloat
    let color: NSColor
    var glide: Double = 2

    func makeNSView(context: Context) -> NeedleView { NeedleView(length: length, color: color) }
    func updateNSView(_ v: NeedleView, context: Context) { v.point(to: angle, over: glide) }

    final class NeedleView: NSView {
        private let needle = CAShapeLayer()
        private let length: CGFloat
        private var target: Double?
        private static let rest = 135 * Double.pi / 180      // CA angle of the gauge's 0 position
        private var lastTarget = rest
        /// Current motion as a cubic Hermite segment (CA radians, seconds).
        private var seg: (start: CFTimeInterval, T: Double, p0: Double, v0: Double, p1: Double, v1: Double)?

        init(length: CGFloat, color: NSColor) {
            self.length = length
            super.init(frame: .zero)
            wantsLayer = true
            needle.fillColor = color.cgColor
            needle.shadowColor = NSColor.black.cgColor
            needle.shadowOpacity = 0.3
            needle.shadowRadius = 1
            needle.shadowOffset = CGSize(width: 1.5, height: -2)
            needle.setValue(Self.rest, forKeyPath: "transform.rotation.z")
            layer?.addSublayer(needle)
        }
        required init?(coder: NSCoder) { fatalError() }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func layout() {
            super.layout()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            needle.bounds = bounds
            needle.position = CGPoint(x: bounds.midX, y: bounds.midY)
            // Layer space is y-up: tip above the centre, short tail below.
            let c = CGPoint(x: bounds.midX, y: bounds.midY)
            let p = CGMutablePath()
            p.move(to: CGPoint(x: c.x, y: c.y + length))
            p.addLine(to: CGPoint(x: c.x + 2.6, y: c.y))
            p.addLine(to: CGPoint(x: c.x + 1.8, y: c.y - length * 0.2))
            p.addLine(to: CGPoint(x: c.x - 1.8, y: c.y - length * 0.2))
            p.addLine(to: CGPoint(x: c.x - 2.6, y: c.y))
            p.closeSubpath()
            needle.path = p
            needle.shadowPath = p
            CATransaction.commit()
        }

        func point(to angle: Double, over glide: Double) {
            guard target != angle else { return }
            target = angle
            let to = -angle * Double.pi / 180   // CA rotates counter-clockwise for positive values
            let now = CACurrentMediaTime()

            // Start from where the needle is now, at the speed it's moving now.
            let (p0, v0) = state(at: now)
            // Arrive with a speed that follows the data's trend (damped), so the next
            // segment continues smoothly instead of the needle braking at every sample.
            let v1 = 0.5 * (to - lastTarget) / max(glide, 0.1)
            lastTarget = to
            // Slightly longer than the interval so timer jitter never leaves it parked.
            let T = max(0.3, glide * 1.25)
            seg = (now, T, p0, v0, to, v1)

            let n = 48
            let lo = -Self.rest, hi = Self.rest
            let values: [Double] = (0...n).map { i in
                min(max(Self.hermite(Double(i) / Double(n), T, p0, v0, to, v1).p, lo), hi)
            }
            let sweep = CAKeyframeAnimation(keyPath: "transform.rotation.z")
            sweep.values = values
            sweep.duration = T
            sweep.calculationMode = .linear
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            needle.setValue(values.last ?? to, forKeyPath: "transform.rotation.z")
            CATransaction.commit()
            needle.add(sweep, forKey: "sweep")
        }

        /// Position and angular velocity of the running segment at time `t`.
        private func state(at t: CFTimeInterval) -> (Double, Double) {
            guard let seg else { return ((needle.value(forKeyPath: "transform.rotation.z") as? Double) ?? Self.rest, 0) }
            let u = (t - seg.start) / seg.T
            if u >= 1 { return (seg.p1, 0) }
            let h = Self.hermite(max(u, 0), seg.T, seg.p0, seg.v0, seg.p1, seg.v1)
            return (h.p, h.v)
        }

        /// Cubic Hermite interpolation: position and velocity at normalized time s ∈ [0, 1].
        private static func hermite(_ s: Double, _ T: Double, _ p0: Double, _ v0: Double,
                                    _ p1: Double, _ v1: Double) -> (p: Double, v: Double) {
            let s2 = s * s, s3 = s2 * s
            let p = (2 * s3 - 3 * s2 + 1) * p0 + (s3 - 2 * s2 + s) * T * v0
                  + (-2 * s3 + 3 * s2) * p1 + (s3 - s2) * T * v1
            let v = ((6 * s2 - 6 * s) * p0 + (3 * s2 - 4 * s + 1) * T * v0
                  + (-6 * s2 + 6 * s) * p1 + (3 * s2 - 2 * s) * T * v1) / T
            return (p, v)
        }
    }
}

private struct GaugeDial: View {
    let unit: String
    let ticks: [String]
    let redFrom: Double

    var body: some View {
        Canvas { ctx, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let r = size.width / 2
            func canvasAngle(_ v: Double) -> Double { (AnalogGauge.angle(v) - 90) * .pi / 180 }
            func point(_ v: Double, _ radius: CGFloat) -> CGPoint {
                CGPoint(x: c.x + radius * cos(canvasAngle(v)), y: c.y + radius * sin(canvasAngle(v)))
            }
            // Red zone
            var arc = Path()
            arc.addArc(center: c, radius: r * 0.82, startAngle: .radians(canvasAngle(redFrom)),
                       endAngle: .radians(canvasAngle(1)), clockwise: false)
            ctx.stroke(arc, with: .color(Retro.needle.opacity(0.8)), lineWidth: r * 0.08)
            // Ticks
            for i in 0...40 {
                let v = Double(i) / 40
                let major = i % 10 == 0, mid = i % 5 == 0
                var t = Path()
                t.move(to: point(v, r * (major ? 0.70 : mid ? 0.76 : 0.80)))
                t.addLine(to: point(v, r * 0.88))
                ctx.stroke(t, with: .color(Retro.ink), lineWidth: major ? 1.8 : 0.8)
            }
            // Numbers
            for (i, label) in ticks.enumerated() {
                let v = ticks.count > 1 ? Double(i) / Double(ticks.count - 1) : 0
                ctx.draw(Text(label).font(.system(size: r * 0.15, weight: .semibold)).foregroundColor(Retro.ink),
                         at: point(v, r * 0.55))
            }
            ctx.draw(Text(unit).font(.system(size: r * 0.105, weight: .bold)).foregroundColor(Retro.ink.opacity(0.75)),
                     at: CGPoint(x: c.x, y: c.y + r * 0.24))
        }
    }
}

// MARK: - Thermometer

/// Glass tube thermometer on an enamel plate, 20–110 °C.
struct Thermometer: View {
    let celsius: Double?
    let label: String
    static let lo = 20.0, hi = 110.0
    static let width: CGFloat = 56, height: CGFloat = 186
    static let top: CGFloat = 16, bottom: CGFloat = 146   // y of hi / lo
    static let tubeX: CGFloat = 34, bulbY: CGFloat = 162

    static func y(_ t: Double) -> CGFloat {
        let f = (min(max(t, lo), hi) - lo) / (hi - lo)
        return bottom - CGFloat(f) * (bottom - top)
    }

    var body: some View {
        VStack(spacing: 5) {
            ZStack {
                ThermometerScale()
                    .shadow(color: .black.opacity(0.35), radius: 1.5, y: 1.5)
                MercuryColumn(top: Self.y(celsius ?? Self.lo))
                    .fill(LinearGradient(colors: [Color(red: 0.62, green: 0.02, blue: 0.02), Color(red: 0.95, green: 0.18, blue: 0.12),
                                                  Color(red: 0.62, green: 0.02, blue: 0.02)], startPoint: .leading, endPoint: .trailing))
                ThermometerGlass()
            }
            .frame(width: Self.width, height: Self.height)
            Engraved(text: label, size: 9)
            LCDReadout(text: celsius.map { String(format: "%.0f°C", $0) } ?? "--", size: 10,
                       color: (celsius ?? 0) >= 80 ? Retro.amber : Retro.lcd)
        }
    }
}

private struct MercuryColumn: Shape {
    var top: CGFloat
    var animatableData: CGFloat {
        get { top }
        set { top = newValue }
    }
    func path(in rect: CGRect) -> Path {
        let x = Thermometer.tubeX
        var p = Path(roundedRect: CGRect(x: x - 2.2, y: top, width: 4.4, height: Thermometer.bulbY - top),
                     cornerRadius: 2.2)
        p.addEllipse(in: CGRect(x: x - 8.5, y: Thermometer.bulbY - 8.5, width: 17, height: 17))
        return p
    }
}

private struct ThermometerScale: View {
    var body: some View {
        Canvas { ctx, size in
            // Enamel plate
            let plate = Path(roundedRect: CGRect(origin: .zero, size: size).insetBy(dx: 0.5, dy: 0.5), cornerRadius: 8)
            ctx.fill(plate, with: .linearGradient(Gradient(colors: [Retro.faceLight, Retro.faceDark]),
                                                  startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)))
            ctx.stroke(plate, with: .color(.black.opacity(0.35)), lineWidth: 1)
            // Ticks every 5 °C, labels every 20
            var t = Thermometer.lo
            while t <= Thermometer.hi {
                let y = Thermometer.y(t)
                let major = Int(t) % 10 == 0
                var p = Path()
                p.move(to: CGPoint(x: Thermometer.tubeX - 6 - (major ? 5 : 2), y: y))
                p.addLine(to: CGPoint(x: Thermometer.tubeX - 6, y: y))
                p.move(to: CGPoint(x: Thermometer.tubeX + 6, y: y))
                p.addLine(to: CGPoint(x: Thermometer.tubeX + 6 + (major ? 5 : 2), y: y))
                ctx.stroke(p, with: .color(Retro.ink), lineWidth: major ? 1 : 0.6)
                if Int(t) % 20 == 0 {
                    ctx.draw(Text("\(Int(t))").font(.system(size: 7.5, weight: .semibold)).foregroundColor(Retro.ink),
                             at: CGPoint(x: 11, y: y))
                }
                t += 5
            }
            // Danger band
            let band = CGRect(x: Thermometer.tubeX + 13, y: Thermometer.y(110), width: 3, height: Thermometer.y(90) - Thermometer.y(110))
            ctx.fill(Path(band), with: .color(Retro.needle.opacity(0.75)))
            ctx.draw(Text("°C").font(.system(size: 7, weight: .bold)).foregroundColor(Retro.ink.opacity(0.7)),
                     at: CGPoint(x: 11, y: Thermometer.bulbY))
        }
    }
}

private struct ThermometerGlass: View {
    var body: some View {
        Canvas { ctx, _ in
            let x = Thermometer.tubeX
            // Tube
            let tube = Path(roundedRect: CGRect(x: x - 4.5, y: 8, width: 9, height: Thermometer.bulbY - 8), cornerRadius: 4.5)
            ctx.stroke(tube, with: .color(.black.opacity(0.28)), lineWidth: 0.8)
            ctx.fill(Path(roundedRect: CGRect(x: x - 3, y: 10, width: 1.6, height: Thermometer.bulbY - 22), cornerRadius: 0.8),
                     with: .color(.white.opacity(0.75)))
            // Bulb outline and highlight
            let bulb = Path(ellipseIn: CGRect(x: x - 10, y: Thermometer.bulbY - 10, width: 20, height: 20))
            ctx.stroke(bulb, with: .color(.black.opacity(0.35)), lineWidth: 0.8)
            ctx.fill(Path(ellipseIn: CGRect(x: x - 6, y: Thermometer.bulbY - 7, width: 5, height: 4)), with: .color(.white.opacity(0.7)))
        }
    }
}

// MARK: - Fan

/// A case fan whose rotor really spins. Real fans run at ~2000–6500 rpm, far
/// above what a display can show, so speed is mapped to 0.8–3.4 rev/s and the
/// blades pick up motion blur as they speed up.
struct SpinningFan: View {
    let rpm: Double
    let maxRPM: Double
    var animate: Bool
    var size: CGFloat = 132

    private var ratio: Double { maxRPM > 0 ? min(rpm / maxRPM, 1) : 0 }
    private var revsPerSecond: Double { rpm < 1 ? 0 : 0.8 + 2.6 * ratio }

    var body: some View {
        ZStack {
            FanHousing()
                .shadow(color: .black.opacity(0.45), radius: 2.5, y: 2)
            // Rotation runs as a Core Animation animation in the render server:
            // no per-frame work in this process while the fan spins.
            let rotor = RotorImages.image(blurLevel: RotorImages.level(for: ratio))
            Group {
                if animate {
                    RotorLayer(image: rotor, revsPerSecond: revsPerSecond)
                } else {
                    Image(nsImage: rotor).resizable() // hidden panel / offscreen render
                }
            }
            .padding(size * 0.11)
            FanHub().frame(width: size * 0.26, height: size * 0.26)
            FanGrille().padding(size * 0.08)
        }
        .frame(width: size, height: size)
    }
}

/// Pre-rendered rotor bitmaps, one per speed bucket (more blur and motion trails when faster).
@MainActor
enum RotorImages {
    static let levels = 5
    private static var cache: [Int: NSImage] = [:]

    static func level(for ratio: Double) -> Int { Int((ratio * Double(levels - 1)).rounded()) }

    static func image(blurLevel: Int) -> NSImage {
        if let hit = cache[blurLevel] { return hit }
        let t = Double(blurLevel) / Double(levels - 1)
        let view = ZStack {
            if t > 0 {
                FanRotor().opacity(0.22 * t).rotationEffect(.degrees(14))
                FanRotor().opacity(0.35 * t).rotationEffect(.degrees(7))
            }
            FanRotor().opacity(1 - 0.45 * t)
        }
        .blur(radius: 0.4 + 1.2 * t)
        .frame(width: 120, height: 120)
        .padding(4)
        let r = ImageRenderer(content: view)
        r.scale = 2
        let img = r.nsImage ?? NSImage()
        cache[blurLevel] = img
        return img
    }
}

/// A CALayer that spins its contents forever; only re-timed when the speed changes.
struct RotorLayer: NSViewRepresentable {
    let image: NSImage
    let revsPerSecond: Double

    func makeNSView(context: Context) -> RotorView { RotorView() }
    func updateNSView(_ v: RotorView, context: Context) { v.update(image: image, rps: revsPerSecond) }

    final class RotorView: NSView {
        private let rotor = CALayer()
        private var rps = -1.0
        private weak var currentImage: NSImage?

        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            rotor.contentsGravity = .resizeAspect
            layer?.addSublayer(rotor)
        }
        required init?(coder: NSCoder) { fatalError() }

        override func layout() {
            super.layout()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            rotor.bounds = bounds
            rotor.position = CGPoint(x: bounds.midX, y: bounds.midY)
            CATransaction.commit()
        }

        override func viewDidChangeBackingProperties() {
            super.viewDidChangeBackingProperties()
            rotor.contentsScale = window?.backingScaleFactor ?? 2
        }

        func update(image: NSImage, rps newRPS: Double) {
            if currentImage !== image {
                currentImage = image
                rotor.contents = image
            }
            guard abs(newRPS - rps) > 0.01 else { return }
            rps = newRPS
            // Continue from wherever the blades are now, so speed changes don't jump.
            let angle = (rotor.presentation()?.value(forKeyPath: "transform.rotation.z") as? Double) ?? 0
            rotor.removeAnimation(forKey: "spin")
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            rotor.setValue(angle, forKeyPath: "transform.rotation.z")
            CATransaction.commit()
            guard newRPS > 0 else { return }
            let spin = CABasicAnimation(keyPath: "transform.rotation.z")
            spin.fromValue = angle
            spin.toValue = angle - 2 * Double.pi   // clockwise
            spin.duration = 1 / newRPS
            spin.repeatCount = .infinity
            rotor.add(spin, forKey: "spin")
        }
    }
}

private struct FanHousing: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.30), Color(white: 0.14)], startPoint: .top, endPoint: .bottom))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [.white.opacity(0.35), .black.opacity(0.6)],
                                                 startPoint: .top, endPoint: .bottom), lineWidth: 1))
            Circle()
                .fill(RadialGradient(colors: [Color(white: 0.04), Color(white: 0.10)], center: .center, startRadius: 10, endRadius: 70))
                .overlay(Circle().strokeBorder(LinearGradient(colors: [.black.opacity(0.8), .white.opacity(0.25)],
                                                              startPoint: .top, endPoint: .bottom), lineWidth: 1.5))
                .padding(7)
        }
        .overlay(alignment: .topLeading) { Screw(angle: 40).padding(4) }
        .overlay(alignment: .topTrailing) { Screw(angle: 130).padding(4) }
        .overlay(alignment: .bottomLeading) { Screw(angle: 10).padding(4) }
        .overlay(alignment: .bottomTrailing) { Screw(angle: 95).padding(4) }
    }
}

private struct FanRotor: View {
    static let blades = 7
    var body: some View {
        ZStack {
            ForEach(0..<Self.blades, id: \.self) { i in
                BladeShape()
                    .fill(LinearGradient(colors: [Color(white: 0.52), Color(white: 0.24)], startPoint: .top, endPoint: .bottom))
                    .overlay(BladeShape().stroke(Color.white.opacity(0.22), lineWidth: 0.6))
                    .rotationEffect(.degrees(Double(i) * 360 / Double(Self.blades)))
            }
        }
    }
}

/// One swept blade, pointing up, defined in polar coordinates around the centre.
private struct BladeShape: Shape {
    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let R = min(rect.width, rect.height) / 2
        func pt(_ radius: CGFloat, _ deg: Double) -> CGPoint {
            let a = (deg - 90) * .pi / 180
            return CGPoint(x: c.x + radius * cos(a), y: c.y + radius * sin(a))
        }
        var p = Path()
        p.move(to: pt(R * 0.26, -16))
        p.addQuadCurve(to: pt(R * 0.97, 8), control: pt(R * 0.66, -22))   // leading edge
        p.addQuadCurve(to: pt(R * 0.95, 38), control: pt(R * 1.02, 24))   // tip
        p.addQuadCurve(to: pt(R * 0.26, 24), control: pt(R * 0.55, 18))   // trailing edge
        p.closeSubpath()
        return p
    }
}

private struct FanHub: View {
    var body: some View {
        ZStack {
            Circle().fill(LinearGradient(colors: [Color(white: 0.34), Color(white: 0.12)], startPoint: .top, endPoint: .bottom))
            Circle().fill(RadialGradient(colors: [Retro.faceLight, Retro.faceDark], center: .center, startRadius: 1, endRadius: 14))
                .padding(5)
            Circle().strokeBorder(Retro.ink.opacity(0.4), lineWidth: 0.6).padding(8)
        }
        .shadow(color: .black.opacity(0.5), radius: 1.5, y: 1)
    }
}

/// Wire finger guard in front of the rotor.
private struct FanGrille: View {
    var body: some View {
        Canvas { ctx, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let r = size.width / 2
            var wires = Path()
            for f in [0.42, 0.66, 0.9] {
                wires.addEllipse(in: CGRect(x: c.x - r * f, y: c.y - r * f, width: 2 * r * f, height: 2 * r * f))
            }
            for i in 0..<4 {
                let a = Double(i) * .pi / 2 + .pi / 4
                wires.move(to: CGPoint(x: c.x + r * 0.15 * cos(a), y: c.y + r * 0.15 * sin(a)))
                wires.addLine(to: CGPoint(x: c.x + r * 0.95 * cos(a), y: c.y + r * 0.95 * sin(a)))
            }
            ctx.stroke(wires, with: .color(.black.opacity(0.7)), lineWidth: 2.2)
            ctx.stroke(wires, with: .color(Color(white: 0.62)), lineWidth: 1.1)
        }
        .allowsHitTesting(false)
    }
}

// MARK: - LED bar meter

struct LEDColumn: View {
    let value: Double
    var segments = 10
    var body: some View {
        VStack(spacing: 2) {
            ForEach((0..<segments).reversed(), id: \.self) { i in
                let lit = value * Double(segments) >= Double(i) + 0.5 || (i == 0 && value > 0.02)
                let color = i >= segments - 2 ? Retro.ledRed : (i >= segments - 4 ? Retro.ledAmber : Retro.ledGreen)
                RoundedRectangle(cornerRadius: 1.2)
                    .fill(lit ? color : color.opacity(0.13))
                    .frame(height: 4)
                    .shadow(color: lit ? color.opacity(0.9) : .clear, radius: 2)
            }
        }
    }
}

/// Horizontal fuel-gauge style LED strip: lit from the left by `value` (0...1),
/// red when nearly empty, amber when low.
struct LEDBar: View {
    let value: Double
    var segments = 20
    var body: some View {
        let color = value < 0.1 ? Retro.ledRed : (value < 0.2 ? Retro.ledAmber : Retro.ledGreen)
        HStack(spacing: 2) {
            ForEach(0..<segments, id: \.self) { i in
                let lit = value * Double(segments) >= Double(i) + 0.5 || (i == 0 && value > 0.01)
                RoundedRectangle(cornerRadius: 1.2)
                    .fill(lit ? color : color.opacity(0.13))
                    .frame(height: 12)
                    .shadow(color: lit ? color.opacity(0.9) : .clear, radius: 2)
            }
        }
    }
}

// MARK: - Battery

struct RetroBattery: View {
    let percent: Int
    let charging: Bool
    var body: some View {
        let f = Double(min(max(percent, 0), 100)) / 100
        let color = percent <= 15 ? Retro.ledRed : (percent <= 30 ? Retro.ledAmber : Retro.ledGreen)
        HStack(spacing: 0) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 7).fill(Color(white: 0.12))
                    .shadow(color: .black.opacity(0.4), radius: 2, y: 2)
                GeometryReader { g in
                    RoundedRectangle(cornerRadius: 4)
                        .fill(LinearGradient(colors: [color.opacity(0.75), color, color.opacity(0.6)], startPoint: .top, endPoint: .bottom))
                        .frame(width: max(4, (g.size.width - 8) * f))
                        .padding(4)
                        .shadow(color: color.opacity(0.6), radius: 3)
                }
                if charging {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.7), radius: 1, y: 1)
                        .frame(maxWidth: .infinity)
                }
                // Gloss
                RoundedRectangle(cornerRadius: 7)
                    .fill(LinearGradient(colors: [.white.opacity(0.45), .white.opacity(0.05), .clear], startPoint: .top, endPoint: .bottom))
                    .padding(1)
                RoundedRectangle(cornerRadius: 7).strokeBorder(Retro.chrome, lineWidth: 2)
            }
            RoundedRectangle(cornerRadius: 2).fill(Retro.chrome).frame(width: 5, height: 16)
        }
        .frame(width: 118, height: 46)
    }
}
