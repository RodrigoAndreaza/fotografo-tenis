import SwiftUI
import UIKit

/// Moldura fixa na proporção pedida; a imagem se move e amplia por baixo dela.
/// O que aparece dentro da moldura é exatamente o que será salvo.
final class CropContainerView: UIView, UIScrollViewDelegate {
    let scrollView = UIScrollView()
    let imageView = UIImageView()
    private let dimLayer = CAShapeLayer()
    private let frameLayer = CAShapeLayer()

    var aspect: CGFloat = 4.0 / 5.0
    var pendingRect: CGRect?
    var onChange: ((CGRect) -> Void)?

    var image: UIImage? {
        didSet {
            imageView.image = image
            configured = false
            setNeedsLayout()
        }
    }
    private var configured = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .black
        scrollView.delegate = self
        scrollView.clipsToBounds = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.alwaysBounceHorizontal = true
        scrollView.alwaysBounceVertical = true
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.decelerationRate = .fast
        addSubview(scrollView)
        scrollView.addSubview(imageView)

        dimLayer.fillRule = .evenOdd
        dimLayer.fillColor = UIColor.black.withAlphaComponent(0.6).cgColor
        layer.addSublayer(dimLayer)
        frameLayer.fillColor = UIColor.clear.cgColor
        frameLayer.strokeColor = UIColor.white.withAlphaComponent(0.9).cgColor
        frameLayer.lineWidth = 1
        layer.addSublayer(frameLayer)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) não usado") }

    /// Toques em qualquer ponto da tela movem a imagem, não só dentro da moldura.
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        bounds.contains(point) ? scrollView : nil
    }

    private func windowRect() -> CGRect {
        let avail = bounds.insetBy(dx: 16, dy: 16)
        guard avail.width > 0, avail.height > 0 else { return .zero }
        var h = avail.height
        var w = h * aspect
        if w > avail.width { w = avail.width; h = w / aspect }
        return CGRect(x: bounds.midX - w / 2, y: bounds.midY - h / 2, width: w, height: h).integral
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let window = windowRect()
        guard window.width > 0 else { return }

        let keep = configured ? currentRect() : nil
        if scrollView.frame != window || !configured {
            scrollView.frame = window
            configureZoom()
            if let r = pendingRect ?? keep { apply(r) }
            pendingRect = nil
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let dim = UIBezierPath(rect: bounds)
        dim.append(UIBezierPath(rect: window))
        dimLayer.path = dim.cgPath
        let f = UIBezierPath(rect: window)
        for k in 1...2 {
            let x = window.minX + window.width * CGFloat(k) / 3
            let y = window.minY + window.height * CGFloat(k) / 3
            f.move(to: CGPoint(x: x, y: window.minY)); f.addLine(to: CGPoint(x: x, y: window.maxY))
            f.move(to: CGPoint(x: window.minX, y: y)); f.addLine(to: CGPoint(x: window.maxX, y: y))
        }
        frameLayer.path = f.cgPath
        CATransaction.commit()
    }

    private func configureZoom() {
        guard let img = image, img.size.width > 0, img.size.height > 0 else { return }
        let window = scrollView.bounds.size
        scrollView.minimumZoomScale = 0.0001
        scrollView.zoomScale = 1
        imageView.frame = CGRect(origin: .zero, size: img.size)
        scrollView.contentSize = img.size
        let minScale = max(window.width / img.size.width, window.height / img.size.height)
        scrollView.minimumZoomScale = minScale
        scrollView.maximumZoomScale = minScale * 6
        scrollView.zoomScale = minScale
        configured = true
    }

    /// Posiciona a imagem para que a moldura mostre `r` (em pixels da imagem).
    func apply(_ r: CGRect) {
        guard configured, r.width > 0 else { pendingRect = r; setNeedsLayout(); return }
        let w = scrollView.bounds.width
        let scale = min(max(w / r.width, scrollView.minimumZoomScale), scrollView.maximumZoomScale)
        scrollView.zoomScale = scale
        let maxX = max(0, scrollView.contentSize.width - scrollView.bounds.width)
        let maxY = max(0, scrollView.contentSize.height - scrollView.bounds.height)
        scrollView.contentOffset = CGPoint(x: min(max(0, r.minX * scale), maxX),
                                           y: min(max(0, r.minY * scale), maxY))
        onChange?(currentRect())
    }

    /// Região visível na moldura, em pixels da imagem.
    func currentRect() -> CGRect {
        let s = max(scrollView.zoomScale, 0.0001)
        return CGRect(x: scrollView.contentOffset.x / s, y: scrollView.contentOffset.y / s,
                      width: scrollView.bounds.width / s, height: scrollView.bounds.height / s)
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }
    func scrollViewDidScroll(_ scrollView: UIScrollView) { if configured { onChange?(currentRect()) } }
    func scrollViewDidZoom(_ scrollView: UIScrollView) { if configured { onChange?(currentRect()) } }
}

struct CropEditorView: UIViewRepresentable {
    let image: UIImage
    let initialRect: CGRect
    let resetToken: Int
    let onChange: (CGRect) -> Void

    final class Coordinator { var token = 0 }
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> CropContainerView {
        let v = CropContainerView(frame: .zero)
        v.onChange = onChange
        v.pendingRect = initialRect
        v.image = image
        context.coordinator.token = resetToken
        return v
    }

    func updateUIView(_ v: CropContainerView, context: Context) {
        v.onChange = onChange
        if context.coordinator.token != resetToken {
            context.coordinator.token = resetToken
            UIView.animate(withDuration: 0.25) { v.apply(initialRect) }
        }
    }
}

/// Guarda o recorte atual sem redesenhar a tela a cada movimento.
final class RectBox { var rect: CGRect = .zero }

struct CropScreen: View {
    @ObservedObject var store: PhotoStore
    let record: PhotoRecord
    @Environment(\.dismiss) private var dismiss
    @State private var image: UIImage?
    @State private var initial: CGRect = .zero
    @State private var token = 0
    @State private var box = RectBox()
    @State private var message: String?
    @State private var saving = false
    @State private var outSize: CGSize = .zero

    var body: some View {
        HStack(spacing: 0) {
            ZStack {
                Color.black
                if let image = image {
                    CropEditorView(image: image, initialRect: initial, resetToken: token) { r in
                        box.rect = r
                        // Atualiza o rótulo só quando muda de verdade (evita redesenhar a cada frame).
                        if abs(r.width - outSize.width) > 15 { outSize = r.size }
                    }
                } else {
                    ProgressView().tint(.white)
                }
            }
            .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 14) {
                Text("Recorte 4:5").font(.headline)
                Text("Arraste para posicionar. Use dois dedos para aproximar ou afastar. O que está dentro da moldura é o que será salvo.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if outSize.width > 0 {
                    let w = Int(outSize.width), h = Int(outSize.height)
                    let mp = Double(w * h) / 1_000_000
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Saída: \(w)×\(h) px (\(mp.formatted(.number.precision(.fractionLength(1)))) MP)")
                            .font(.caption.bold().monospacedDigit())
                            .foregroundStyle(w >= 1080 ? .green : .orange)
                        if w < 1080 {
                            Text("Abaixo de 1080 px de largura (ideal do Instagram). Afaste com a pinça para ganhar resolução.")
                                .font(.caption2).foregroundStyle(.orange)
                        }
                        if let img = image {
                            Text("Foto original: \(Int(img.size.width))×\(Int(img.size.height))")
                                .font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                }
                Button {
                    save()
                } label: {
                    Label(saving ? String(localized: "Salvando…") : String(localized: "Salvar recorte"), systemImage: "square.and.arrow.down")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(image == nil || saving)

                Button {
                    token += 1
                } label: {
                    Label("Voltar à sugestão", systemImage: "arrow.uturn.backward").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(image == nil)

                if let m = message {
                    Text(m).font(.caption.bold()).foregroundStyle(m.contains("✓") ? .green : .orange)
                }
                Spacer()
                Button("Fechar") { dismiss() }
                    .frame(maxWidth: .infinity)
            }
            .padding()
            .frame(width: 230)
            .background(Color(white: 0.08))
        }
        .preferredColorScheme(.dark)
        .statusBarHidden(true)
        .task {
            guard image == nil else { return }
            let s = store, r = record
            let loaded: UIImage? = await withCheckedContinuation { cont in
                DispatchQueue.global(qos: .userInitiated).async { cont.resume(returning: s.loadUpright(r)) }
            }
            if let img = loaded {
                initial = store.suggestedCropRect(record, imageSize: img.size)
                box.rect = initial
                outSize = initial.size
                image = img
            } else {
                message = String(localized: "Não foi possível abrir a foto.")
            }
        }
    }

    private func save() {
        guard let img = image else { return }
        saving = true
        message = nil
        store.exportCrop(image: img, rect: box.rect) { ok in
            saving = false
            message = ok ? String(localized: "Recorte salvo na galeria ✓") : String(localized: "Não foi possível salvar (permita acesso às Fotos).")
        }
    }
}
