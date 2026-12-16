import SwiftUI

/// Abertura animada: continua exatamente de onde a tela de lançamento estática para
/// (mesmo fundo, mesmo logo, mesmo tamanho) e "dispara" como um obturador.
/// A cada disparo a bola do centro troca: tênis, beach tennis, pickleball, squash e ping-pong.
struct SplashView: View {
    var portrait: Bool = false
    var onFinished: () -> Void

    @State private var logoScale: CGFloat = 1.0
    @State private var logoOffset: CGFloat = 0
    @State private var spin: Double = 0
    @State private var flash = 0.0
    @State private var textOpacity = 0.0
    @State private var textOffset: CGFloat = 12
    @State private var ballIndex = 0

    /// Bolas que cobrem a do logo, na ordem da troca. `nil` = a bola de tênis do próprio logo.
    private let balls: [String?] = [nil, "SplashBallBeachTennis", "SplashBallPickleball",
                                    "SplashBallSquash", "SplashBallPingPong"]
    /// Tempo que cada bola fica parada e duração de cada disparo (fecha + abre), em segundos.
    private let hold = 0.32
    private let shot = 0.21

    var body: some View {
        ZStack {
            Color("LaunchBackground").ignoresSafeArea()
            RadialGradient(colors: [Color("BrandLime").opacity(0.18), .clear],
                           center: .center, startRadius: 10, endRadius: 360)
                .ignoresSafeArea()

            let layout = portrait ? AnyLayout(VStackLayout(spacing: 22)) : AnyLayout(HStackLayout(spacing: 28))
            layout {
                ZStack {
                    Image("LaunchLogo")
                        .resizable()
                    if let ball = balls[ballIndex] {
                        Image(ball)
                            .resizable()
                    }
                }
                .frame(width: 200, height: 200)
                .rotationEffect(.degrees(spin))
                .scaleEffect(logoScale)
                .offset(x: logoOffset)

                VStack(alignment: portrait ? .center : .leading, spacing: 6) {
                    Text("Smashot")
                        .font(.system(size: 54, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                    Text("Seu fotógrafo na quadra")
                        .font(.system(size: 20, weight: .medium, design: .rounded))
                        .foregroundStyle(Color("BrandLime"))
                }
                .opacity(textOpacity)
                .offset(y: textOffset)
                .frame(width: portrait || textOpacity > 0 ? nil : 0, alignment: .leading)
            }

            Color.white.opacity(flash).ignoresSafeArea().allowsHitTesting(false)
        }
        .onAppear(perform: run)
    }

    private func run() {
        let half = shot / 2
        // Um disparo por troca de bola: o obturador gira e fecha, a bola troca com um
        // clarão rápido e o obturador volta ao tamanho normal.
        for i in 1..<balls.count {
            let start = hold + Double(i - 1) * (hold + shot)
            DispatchQueue.main.asyncAfter(deadline: .now() + start) {
                withAnimation(.easeIn(duration: half)) {
                    spin += 30
                    logoScale = 0.88
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + start + half) {
                ballIndex = i
                withAnimation(.easeOut(duration: 0.05)) { flash = 0.35 }
                withAnimation(.easeIn(duration: 0.2).delay(0.05)) { flash = 0 }
                withAnimation(.easeOut(duration: half)) { spin += 30 }
                withAnimation(.spring(response: 0.3, dampingFraction: 0.65)) { logoScale = 1.0 }
            }
        }
        // Nome e frase entram logo depois do primeiro disparo
        DispatchQueue.main.asyncAfter(deadline: .now() + hold + shot) {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) {
                textOpacity = 1
                textOffset = 0
            }
        }
        // Sai para a câmera um pouco depois da última bola
        let lastShot = hold + Double(balls.count - 2) * (hold + shot) + shot
        DispatchQueue.main.asyncAfter(deadline: .now() + lastShot + 0.6) { onFinished() }
    }
}
