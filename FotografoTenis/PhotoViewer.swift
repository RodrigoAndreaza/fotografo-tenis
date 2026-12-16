import SwiftUI
import UIKit
import AVFoundation

// MARK: - Imagem com zoom (pinça, toque duplo e arrastar)

final class ZoomScrollView: UIScrollView, UIScrollViewDelegate {
    let imageView = UIImageView()
    var onSingleTap: (() -> Void)?
    private var lastSize: CGSize = .zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        delegate = self
        backgroundColor = .black
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        decelerationRate = .fast
        bouncesZoom = true
        minimumZoomScale = 1
        maximumZoomScale = 8
        imageView.contentMode = .scaleAspectFit
        addSubview(imageView)

        let double = UITapGestureRecognizer(target: self, action: #selector(handleDouble(_:)))
        double.numberOfTapsRequired = 2
        addGestureRecognizer(double)
        let single = UITapGestureRecognizer(target: self, action: #selector(handleSingle))
        single.require(toFail: double)
        addGestureRecognizer(single)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) não usado") }

    func setImage(_ img: UIImage?) {
        guard imageView.image !== img else { return }
        let old = imageView.image
        imageView.image = img
        // Troca da miniatura pela versão em alta: mantém o zoom se a proporção é a mesma.
        if let o = old, let n = img, o.size.width > 0, n.size.width > 0,
           abs(o.size.height / o.size.width - n.size.height / n.size.width) < 0.01 {
            return
        }
        lastSize = .zero
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let img = imageView.image, bounds.width > 0, bounds.height > 0,
              img.size.width > 0, img.size.height > 0 else { return }
        if lastSize != bounds.size {
            lastSize = bounds.size
            zoomScale = 1
            let fit = AVMakeRect(aspectRatio: img.size, insideRect: CGRect(origin: .zero, size: bounds.size))
            imageView.frame = CGRect(origin: .zero, size: fit.size)
            contentSize = fit.size
        }
        centerContent()
    }

    private func centerContent() {
        let ox = max((bounds.width - contentSize.width) / 2, 0)
        let oy = max((bounds.height - contentSize.height) / 2, 0)
        let inset = UIEdgeInsets(top: oy, left: ox, bottom: oy, right: ox)
        if contentInset != inset { contentInset = inset }
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

    func scrollViewDidZoom(_ scrollView: UIScrollView) { centerContent() }

    @objc private func handleDouble(_ g: UITapGestureRecognizer) {
        if zoomScale > minimumZoomScale + 0.01 {
            setZoomScale(minimumZoomScale, animated: true)
        } else {
            let p = g.location(in: imageView)
            let s: CGFloat = 2.5
            let w = bounds.width / s, h = bounds.height / s
            zoom(to: CGRect(x: p.x - w / 2, y: p.y - h / 2, width: w, height: h), animated: true)
        }
    }

    @objc private func handleSingle() { onSingleTap?() }
}

struct ZoomableImageView: UIViewRepresentable {
    let image: UIImage?
    var onSingleTap: (() -> Void)? = nil

    func makeUIView(context: Context) -> ZoomScrollView { ZoomScrollView(frame: .zero) }

    func updateUIView(_ uiView: ZoomScrollView, context: Context) {
        uiView.onSingleTap = onSingleTap
        uiView.setImage(image)
    }
}

// MARK: - Visualizador em tela cheia: deslizar entre fotos

struct PhotoPagerView: View {
    @ObservedObject var store: PhotoStore
    let items: [PhotoRecord]
    @State var selection: UUID
    @State private var showChrome = true
    @State private var cropRecord: PhotoRecord?
    @State private var message: String?
    @State private var slowMotion = false
    @Environment(\.dismiss) private var dismiss

    private var currentIndex: Int { items.firstIndex(where: { $0.id == selection }) ?? 0 }
    private var current: PhotoRecord? { items.first(where: { $0.id == selection }) }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            TabView(selection: $selection) {
                ForEach(items) { r in
                    Group {
                        if let v = store.videoURL(for: r) {
                            VideoPage(url: v, slow: slowMotion, isCurrent: r.id == selection) {
                                withAnimation(.easeInOut(duration: 0.2)) { showChrome.toggle() }
                            }
                        } else {
                            PhotoPage(store: store, record: r) {
                                withAnimation(.easeInOut(duration: 0.2)) { showChrome.toggle() }
                            }
                        }
                    }
                    .tag(r.id)
                    .ignoresSafeArea()
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .ignoresSafeArea()

            if showChrome, let r = current {
                chrome(r).transition(.opacity)
            } else if current == nil {
                VStack(spacing: 12) {
                    Text("Foto indisponível").foregroundStyle(.white)
                    Button("Voltar") { dismiss() }.buttonStyle(.borderedProminent)
                }
            }
        }
        .statusBarHidden(true)
        .fullScreenCover(item: $cropRecord) { r in
            CropScreen(store: store, record: r)
        }
        .onChange(of: selection) { _, _ in message = nil }
    }

    /// "Vídeo · Golpe" ou só "Golpe", já na língua do aparelho.
    private func kindLabel(_ r: PhotoRecord) -> String {
        r.isVideo ? String(localized: "Vídeo") + " · " + r.category.label : r.category.label
    }

    /// Hora e resolução (quando houver), separadas por " · ".
    private func detailLabel(_ r: PhotoRecord) -> String {
        let time = r.date.formatted(date: .omitted, time: .shortened)
        guard let res = r.resolutionLabel else { return time }
        return time + " · " + res
    }

    @ViewBuilder
    private func chrome(_ r: PhotoRecord) -> some View {
        VStack {
            HStack(spacing: 16) {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left").font(.title3.bold()).frame(width: 44, height: 44)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(currentIndex + 1) de \(items.count) · \(kindLabel(r))").font(.subheadline.bold())
                    Text("Nota \(Int(r.score * 100)) · \(detailLabel(r))")
                        .font(.caption).foregroundStyle(.white.opacity(0.7))
                }
                Spacer()
                Button { store.toggleFavorite(r.id) } label: {
                    Image(systemName: store.isFavorite(r.id) ? "star.fill" : "star")
                        .font(.title3).foregroundStyle(.yellow).frame(width: 44, height: 44)
                }
                ShareLink(item: store.shareURL(for: r)) {
                    Image(systemName: "square.and.arrow.up").font(.title3).frame(width: 44, height: 44)
                }
            }
            .padding(.horizontal)
            .padding(.top, 8)
            .background(LinearGradient(colors: [.black.opacity(0.7), .clear], startPoint: .top, endPoint: .bottom))

            Spacer()

            HStack(spacing: 14) {
                if let m = message {
                    Text(m).font(.caption.bold()).foregroundStyle(.green)
                }
                Spacer()
                if r.isVideo {
                    Button { slowMotion.toggle() } label: {
                        Label(slowMotion ? String(localized: "Velocidade normal") : String(localized: "Câmera lenta"),
                              systemImage: slowMotion ? "hare" : "tortoise")
                    }
                    .buttonStyle(.bordered)
                    Button {
                        message = String(localized: "Salvando…")
                        store.exportVideo(r) { ok in
                            message = ok ? String(localized: "Vídeo salvo na galeria ✓") : String(localized: "Não foi possível salvar (permita acesso às Fotos).")
                        }
                    } label: {
                        Label("Salvar vídeo", systemImage: "square.and.arrow.down")
                    }
                    .buttonStyle(.borderedProminent)
                } else {
                    Button {
                        message = String(localized: "Salvando…")
                        store.exportToPhotos(r, cropped: false) { ok in
                            message = ok ? String(localized: "Original salva na galeria ✓") : String(localized: "Não foi possível salvar (permita acesso às Fotos).")
                        }
                    } label: {
                        Label("Salvar original", systemImage: "square.and.arrow.down")
                    }
                    .buttonStyle(.bordered)
                    Button { cropRecord = r } label: {
                        Label("Recortar 4:5", systemImage: "crop")
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .padding(.horizontal)
            .padding(.bottom, 10)
            .background(LinearGradient(colors: [.clear, .black.opacity(0.7)], startPoint: .top, endPoint: .bottom))
        }
        .foregroundStyle(.white)
    }
}

/// Uma página: carrega primeiro uma versão leve e depois a de alta resolução para o zoom.
struct PhotoPage: View {
    let store: PhotoStore
    let record: PhotoRecord
    let onTap: () -> Void
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            ZoomableImageView(image: image, onSingleTap: onTap)
            if image == nil { ProgressView().tint(.white) }
        }
        .task(id: record.id) {
            if image == nil { image = await store.thumbnail(for: record, maxPixel: 1400) }
            if let full = await store.thumbnail(for: record, maxPixel: 4100) { image = full }
        }
    }
}

// MARK: - Vídeo em loop, sem controles (toque mostra/esconde os botões)

final class PlayerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}

struct PlayerLayerView: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> PlayerView {
        let v = PlayerView()
        v.backgroundColor = .black
        v.playerLayer.videoGravity = .resizeAspect
        v.playerLayer.player = player
        return v
    }

    func updateUIView(_ uiView: PlayerView, context: Context) {
        if uiView.playerLayer.player !== player { uiView.playerLayer.player = player }
    }
}

struct VideoPage: View {
    let url: URL
    let slow: Bool
    let isCurrent: Bool
    let onTap: () -> Void
    @State private var player = AVQueuePlayer()
    @State private var looper: AVPlayerLooper?

    var body: some View {
        PlayerLayerView(player: player)
            .contentShape(Rectangle())
            .onTapGesture { onTap() }
            .onAppear {
                if looper == nil {
                    player.isMuted = true
                    looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
                }
                update()
            }
            .onDisappear { player.pause() }
            .onChange(of: isCurrent) { _, _ in update() }
            .onChange(of: slow) { _, _ in update() }
    }

    private func update() {
        let rate: Float = slow ? 0.5 : 1.0
        player.defaultRate = rate
        if isCurrent { player.rate = rate } else { player.pause() }
    }
}
