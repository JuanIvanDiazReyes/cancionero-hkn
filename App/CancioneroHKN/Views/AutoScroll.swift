import Combine
import SwiftUI
import UIKit

/// Desplazamiento automático de la canción, para tocar sin usar las manos.
/// Mueve el `UIScrollView` que hay debajo del `ScrollView` de SwiftUI con un `CADisplayLink`.
/// Si el usuario arrastra la página, el avance se pausa mientras tiene el dedo encima y sigue desde ahí.
@MainActor
final class AutoScroller: ObservableObject {
    /// Velocidades: veces la velocidad normal.
    static let speeds: [Double] = [0.5, 0.75, 1, 1.25, 1.5, 2, 2.5, 3]
    /// Puntos por segundo a velocidad x1 con letra de 18 pt (unas 2 líneas de canción cada 3 segundos).
    static let baseSpeed = 30.0

    @Published private(set) var isActive = false
    @Published private(set) var isRunning = false
    @Published var speed: Double {
        didSet { UserDefaults.standard.set(speed, forKey: "autoScrollSpeed") }
    }

    weak var scrollView: UIScrollView?
    /// Tamaño de letra actual: con letra más grande avanza más rápido, para que el ritmo de líneas sea igual.
    var fontSize: Double = 18

    private var link: CADisplayLink?
    private var lastTime: CFTimeInterval?
    private var carry: CGFloat = 0

    init() {
        let saved = UserDefaults.standard.double(forKey: "autoScrollSpeed")
        speed = saved > 0 ? saved : 1
    }

    func start() {
        isActive = true
        resume()
    }

    func resume() {
        guard link == nil else { return }
        // Si ya está al final, vuelve a empezar desde arriba.
        if let sv = scrollView, sv.contentOffset.y >= maxOffset(sv) - 1 {
            sv.setContentOffset(CGPoint(x: sv.contentOffset.x, y: -sv.adjustedContentInset.top), animated: true)
        }
        lastTime = nil
        let link = CADisplayLink(target: self, selector: #selector(step(_:)))
        link.add(to: .main, forMode: .common)
        self.link = link
        isRunning = true
        UIApplication.shared.isIdleTimerDisabled = true
    }

    func pause() {
        link?.invalidate()
        link = nil
        isRunning = false
        UIApplication.shared.isIdleTimerDisabled = false
    }

    func stop() {
        pause()
        isActive = false
    }

    func toggle() { isRunning ? pause() : resume() }

    func faster() {
        if let next = Self.speeds.first(where: { $0 > speed + 0.001 }) { speed = next }
    }

    func slower() {
        if let previous = Self.speeds.last(where: { $0 < speed - 0.001 }) { speed = previous }
    }

    var speedLabel: String {
        let text = speed == speed.rounded() ? String(Int(speed)) : String(format: "%g", speed)
        return "x" + text.replacingOccurrences(of: ".", with: ",")
    }

    private func maxOffset(_ sv: UIScrollView) -> CGFloat {
        max(sv.contentSize.height + sv.adjustedContentInset.bottom - sv.bounds.height, -sv.adjustedContentInset.top)
    }

    @objc private func step(_ link: CADisplayLink) {
        defer { lastTime = link.timestamp }
        guard let sv = scrollView, let last = lastTime else { return }
        // Mientras el usuario arrastra o la página va por inercia, no se mueve sola.
        if sv.isTracking || sv.isDragging || sv.isDecelerating { carry = 0; return }
        let dt = min(link.timestamp - last, 0.1)
        carry += CGFloat(Self.baseSpeed * speed * fontSize / 18 * dt)
        // Solo puntos enteros (medios en pantallas Retina) para que el texto no tiemble.
        let scale = max(sv.traitCollection.displayScale, 1)
        let move = (carry * scale).rounded(.down) / scale
        guard move > 0 else { return }
        carry -= move
        let limit = maxOffset(sv)
        let y = min(sv.contentOffset.y + move, limit)
        sv.contentOffset.y = y
        if y >= limit { pause() }
    }
}

/// Encuentra el `UIScrollView` que contiene esta vista (va como fondo del contenido del `ScrollView`).
struct ScrollViewFinder: UIViewRepresentable {
    let onFind: (UIScrollView) -> Void

    func makeUIView(context: Context) -> FinderView {
        let view = FinderView()
        view.onFind = onFind
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: FinderView, context: Context) {
        view.onFind = onFind
    }

    final class FinderView: UIView {
        var onFind: ((UIScrollView) -> Void)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            DispatchQueue.main.async { [weak self] in
                var view = self?.superview
                while let v = view {
                    if let sv = v as? UIScrollView {
                        self?.onFind?(sv)
                        return
                    }
                    view = v.superview
                }
            }
        }
    }
}

/// Control flotante del desplazamiento: pausa, más lento, velocidad, más rápido y cerrar.
struct AutoScrollPill: View {
    @ObservedObject var scroller: AutoScroller

    var body: some View {
        HStack(spacing: 6) {
            Button(action: scroller.toggle) {
                Image(systemName: scroller.isRunning ? "pause.fill" : "play.fill")
                    .font(.footnote.weight(.bold))
                    .frame(width: 32, height: 32)
                    .background(Theme.accent, in: Circle())
                    .foregroundStyle(.white)
                    .contentTransition(.symbolEffect(.replace))
            }
            .accessibilityLabel(scroller.isRunning ? "Pausar desplazamiento" : "Seguir desplazamiento")
            Button(action: scroller.slower) {
                Image(systemName: "tortoise.fill")
                    .frame(width: 34, height: 32)
            }
            .disabled(scroller.speed <= AutoScroller.speeds.first!)
            .accessibilityLabel("Más lento")
            Text(scroller.speedLabel)
                .font(.footnote.weight(.semibold).monospacedDigit())
                .foregroundStyle(Theme.ink)
                .frame(minWidth: 40)
                .accessibilityLabel("Velocidad \(scroller.speedLabel)")
            Button(action: scroller.faster) {
                Image(systemName: "hare.fill")
                    .frame(width: 34, height: 32)
            }
            .disabled(scroller.speed >= AutoScroller.speeds.last!)
            .accessibilityLabel("Más rápido")
            Button(action: scroller.stop) {
                Image(systemName: "xmark")
                    .font(.footnote.weight(.bold))
                    .frame(width: 30, height: 30)
                    .foregroundStyle(Theme.secondaryInk)
            }
            .accessibilityLabel("Quitar desplazamiento automático")
        }
        .font(.subheadline)
        .foregroundStyle(Theme.accent)
        .buttonStyle(.plain)
        .padding(.leading, 6)
        .padding(.trailing, 6)
        .padding(.vertical, 5)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.hairline))
        .shadow(color: .black.opacity(0.10), radius: 10, y: 3)
    }
}
