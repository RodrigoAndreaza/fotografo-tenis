import SwiftUI
import AVFoundation

final class PreviewView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    var rotationAngle: CGFloat = 0 { didSet { setNeedsLayout() } }

    override func layoutSubviews() {
        super.layoutSubviews()
        if let c = previewLayer.connection, c.isVideoRotationAngleSupported(rotationAngle) {
            c.videoRotationAngle = rotationAngle
        }
    }
}

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    var rotationAngle: CGFloat = 0

    func makeUIView(context: Context) -> PreviewView {
        let v = PreviewView()
        v.backgroundColor = .black
        v.previewLayer.session = session
        v.previewLayer.videoGravity = .resizeAspect
        return v
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {
        uiView.rotationAngle = rotationAngle
    }
}

/// Esqueleto, caixa do jogador e linhas dos terços sobre o preview.
struct OverlayView: View {
    let stats: LiveStats

    private static let bones: [(J, J)] = [
        (.leftShoulder, .rightShoulder), (.leftShoulder, .leftElbow), (.leftElbow, .leftWrist),
        (.rightShoulder, .rightElbow), (.rightElbow, .rightWrist),
        (.leftShoulder, .leftHip), (.rightShoulder, .rightHip), (.leftHip, .rightHip),
        (.leftHip, .leftKnee), (.leftKnee, .leftAnkle), (.rightHip, .rightKnee), (.rightKnee, .rightAnkle),
        (.neck, .nose)
    ]

    var body: some View {
        Canvas { ctx, size in
            guard stats.imageSize.width > 0 else { return }
            let rect = AVMakeRect(aspectRatio: stats.imageSize, insideRect: CGRect(origin: .zero, size: size))

            // Terços
            var thirds = Path()
            for k in 1...2 {
                let x = rect.minX + rect.width * CGFloat(k) / 3
                let y = rect.minY + rect.height * CGFloat(k) / 3
                thirds.move(to: CGPoint(x: x, y: rect.minY)); thirds.addLine(to: CGPoint(x: x, y: rect.maxY))
                thirds.move(to: CGPoint(x: rect.minX, y: y)); thirds.addLine(to: CGPoint(x: rect.maxX, y: y))
            }
            ctx.stroke(thirds, with: .color(.white.opacity(0.25)), lineWidth: 1)

            let color: Color = stats.breakdown.total >= stats.breakdown.threshold ? .yellow : .green
            for (a, b) in Self.bones {
                guard let pa = stats.joints[a], let pb = stats.joints[b] else { continue }
                var p = Path()
                p.move(to: CGPoint(x: rect.minX + pa.x * rect.width, y: rect.minY + (1 - pa.y) * rect.height))
                p.addLine(to: CGPoint(x: rect.minX + pb.x * rect.width, y: rect.minY + (1 - pb.y) * rect.height))
                ctx.stroke(p, with: .color(color), lineWidth: 3)
            }
            for (_, pt) in stats.joints {
                let c = CGPoint(x: rect.minX + pt.x * rect.width, y: rect.minY + (1 - pt.y) * rect.height)
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - 3, y: c.y - 3, width: 6, height: 6)), with: .color(color))
            }
            if let b = stats.bodyBox {
                let r = CGRect(x: rect.minX + b.minX * rect.width, y: rect.minY + b.minY * rect.height,
                               width: b.width * rect.width, height: b.height * rect.height)
                ctx.stroke(Path(r), with: .color(.yellow.opacity(0.7)), lineWidth: 1.5)
            }
        }
    }
}

/// Painel com as notas de cada regra.
struct ScoreHUD: View {
    let stats: LiveStats
    let shutter: Double

    var body: some View {
        let b = stats.breakdown
        VStack(alignment: .leading, spacing: 4) {
            Text(b.hasSubject ? b.category.label.uppercased() : String(localized: "SEM JOGADOR"))
                .font(.caption.bold())
            bar("Total", b.total, marker: b.threshold, tint: .yellow)
            bar("Qualidade", b.quality)
            bar("Momento", b.moment)
            Divider().background(Color.white.opacity(0.3))
            bar("Composição", b.composition)
            bar("Corpo inteiro", b.completeness)
            bar("Tamanho", b.size)
            bar("Rosto", b.face)
            bar("Extensão", b.extensionScore)
            bar("Vel. punho", b.speed)
            bar("Saque", b.serve)
            bar("Risco borrão", b.blurPenalty, tint: .red)
            Text("1/\(Int((1 / shutter).rounded())) s · ISO \(Int(stats.iso))")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .padding(8)
        .frame(width: 190)
        .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 10))
    }

    private func bar(_ label: LocalizedStringKey, _ v: Double, marker: Double? = nil, tint: Color = .green) -> some View {
        HStack(spacing: 6) {
            Text(label).font(.caption2).frame(width: 72, alignment: .leading)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.15))
                    Capsule().fill(tint).frame(width: g.size.width * CGFloat(clamp01(v)))
                    if let m = marker {
                        Rectangle().fill(Color.white).frame(width: 2)
                            .offset(x: g.size.width * CGFloat(clamp01(m)) - 1)
                    }
                }
            }
            .frame(height: 6)
            Text("\(Int(v * 100))").font(.caption2.monospacedDigit()).frame(width: 24, alignment: .trailing)
        }
    }
}
