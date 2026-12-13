import CancioneroCore
import SwiftUI

/// Icono de un instrumento: su emoji o, si no hay emoji que le quede, un dibujo propio.
struct InstrumentIcon: View {
    let instrument: Instrument
    var size: CGFloat = 20

    var body: some View {
        switch instrument.art {
        case .cajon:
            CajonArt().frame(width: size * 1.05, height: size * 1.15)
        case .shakers:
            ShakersArt().frame(width: size * 1.2, height: size * 1.1)
        case nil:
            Text(instrument.emoji).font(.system(size: size))
        }
    }
}

/// Cajón peruano: caja de madera vista de tres cuartos, con la tapa clavada y la boca redonda.
private struct CajonArt: View {
    private let wood = Color(hex: 0xC98A4B)
    private let woodLight = Color(hex: 0xE2AC6E)
    private let woodDark = Color(hex: 0x8A5428)
    private let edge = Color(hex: 0x5C3518)

    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            let depth = w * 0.18
            let front = CGRect(x: 0, y: depth * 0.9, width: w - depth, height: h - depth * 0.9)
            let line = max(w * 0.045, 0.8)

            // Costado derecho y tapa superior (dan volumen).
            var side = Path()
            side.move(to: CGPoint(x: front.maxX, y: front.minY))
            side.addLine(to: CGPoint(x: w, y: 0))
            side.addLine(to: CGPoint(x: w, y: h - depth * 0.9))
            side.addLine(to: CGPoint(x: front.maxX, y: front.maxY))
            side.closeSubpath()
            ctx.fill(side, with: .color(woodDark))
            ctx.stroke(side, with: .color(edge), lineWidth: line)

            var top = Path()
            top.move(to: CGPoint(x: front.minX, y: front.minY))
            top.addLine(to: CGPoint(x: depth, y: 0))
            top.addLine(to: CGPoint(x: w, y: 0))
            top.addLine(to: CGPoint(x: front.maxX, y: front.minY))
            top.closeSubpath()
            ctx.fill(top, with: .color(woodLight))
            ctx.stroke(top, with: .color(edge), lineWidth: line)

            // Frente con veta y la tapa (marco interior).
            let frontPath = Path(roundedRect: front, cornerRadius: w * 0.05)
            ctx.fill(frontPath, with: .linearGradient(Gradient(colors: [woodLight, wood]),
                                                      startPoint: CGPoint(x: front.minX, y: front.minY),
                                                      endPoint: CGPoint(x: front.maxX, y: front.maxY)))
            for i in 1...3 {
                var grain = Path()
                let x = front.minX + front.width * CGFloat(i) / 4
                grain.move(to: CGPoint(x: x, y: front.minY + front.height * 0.08))
                grain.addQuadCurve(to: CGPoint(x: x, y: front.maxY - front.height * 0.08),
                                   control: CGPoint(x: x + front.width * 0.06, y: front.midY))
                ctx.stroke(grain, with: .color(woodDark.opacity(0.35)), lineWidth: line * 0.6)
            }
            let inset = front.insetBy(dx: front.width * 0.1, dy: front.height * 0.07)
            ctx.stroke(Path(roundedRect: inset, cornerRadius: w * 0.03), with: .color(edge.opacity(0.55)),
                       lineWidth: line * 0.7)
            // Clavos de las esquinas.
            let r = max(w * 0.035, 0.7)
            for p in [CGPoint(x: inset.minX + r * 2, y: inset.minY + r * 2), CGPoint(x: inset.maxX - r * 2, y: inset.minY + r * 2),
                      CGPoint(x: inset.minX + r * 2, y: inset.maxY - r * 2), CGPoint(x: inset.maxX - r * 2, y: inset.maxY - r * 2)] {
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color(edge))
            }
            // Boca.
            let hole = front.width * 0.36
            let holeRect = CGRect(x: front.midX - hole / 2, y: front.minY + front.height * 0.24, width: hole, height: hole)
            ctx.fill(Path(ellipseIn: holeRect), with: .color(Color(hex: 0x2B1708)))
            ctx.stroke(Path(roundedRect: front, cornerRadius: w * 0.05), with: .color(edge), lineWidth: line)
        }
        .accessibilityHidden(true)
    }
}

/// Dos shakers en forma de huevo, de colores, con su brillo.
private struct ShakersArt: View {
    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            egg(ctx, center: CGPoint(x: w * 0.34, y: h * 0.56), size: CGSize(width: w * 0.48, height: h * 0.66),
                angle: -18, color: Color(hex: 0xF2B705), shade: Color(hex: 0xC98A00))
            egg(ctx, center: CGPoint(x: w * 0.68, y: h * 0.46), size: CGSize(width: w * 0.48, height: h * 0.66),
                angle: 16, color: Color(hex: 0xE4572E), shade: Color(hex: 0xA8361A))
            // Líneas de movimiento.
            let line = max(w * 0.04, 0.8)
            for (i, y) in [h * 0.14, h * 0.26].enumerated() {
                var p = Path()
                p.move(to: CGPoint(x: w * (0.06 + Double(i) * 0.04), y: y))
                p.addLine(to: CGPoint(x: w * (0.18 + Double(i) * 0.04), y: y + h * 0.04))
                ctx.stroke(p, with: .color(Theme.secondaryInk.opacity(0.7)), style: StrokeStyle(lineWidth: line, lineCap: .round))
            }
        }
        .accessibilityHidden(true)
    }

    private func egg(_ ctx: GraphicsContext, center: CGPoint, size: CGSize, angle: Double,
                     color: Color, shade: Color) {
        var c = ctx
        c.translateBy(x: center.x, y: center.y)
        c.rotate(by: .degrees(angle))
        let rx = size.width / 2, ry = size.height / 2
        // Huevo: más angosto arriba que abajo.
        var path = Path()
        path.move(to: CGPoint(x: 0, y: -ry))
        path.addCurve(to: CGPoint(x: rx, y: ry * 0.2), control1: CGPoint(x: rx * 0.62, y: -ry),
                      control2: CGPoint(x: rx, y: -ry * 0.35))
        path.addCurve(to: CGPoint(x: 0, y: ry), control1: CGPoint(x: rx, y: ry * 0.75),
                      control2: CGPoint(x: rx * 0.55, y: ry))
        path.addCurve(to: CGPoint(x: -rx, y: ry * 0.2), control1: CGPoint(x: -rx * 0.55, y: ry),
                      control2: CGPoint(x: -rx, y: ry * 0.75))
        path.addCurve(to: CGPoint(x: 0, y: -ry), control1: CGPoint(x: -rx, y: -ry * 0.35),
                      control2: CGPoint(x: -rx * 0.62, y: -ry))
        c.fill(path, with: .radialGradient(Gradient(colors: [color, shade]),
                                           center: CGPoint(x: -rx * 0.3, y: -ry * 0.3),
                                           startRadius: 0, endRadius: max(rx, ry) * 1.4))
        c.stroke(path, with: .color(shade.opacity(0.9)), lineWidth: max(rx * 0.08, 0.6))
        // Brillo.
        let glint = CGRect(x: -rx * 0.5, y: -ry * 0.55, width: rx * 0.35, height: ry * 0.32)
        c.fill(Path(ellipseIn: glint), with: .color(.white.opacity(0.75)))
    }
}

#Preview {
    HStack(spacing: 20) {
        ForEach(Instrument.all) { InstrumentIcon(instrument: $0, size: 28) }
    }
    .padding()
}
