import SwiftUI

/// Abertura animada: continua exatamente de onde a tela de lançamento estática para
/// (mesmo fundo, mesmo logo, mesmo tamanho) e "dispara" como um obturador.
struct SplashView: View {
    var portrait: Bool = false
    var onFinished: () -> Void

    @State private var logoScale: CGFloat = 1.0
    @State private var logoOffset: CGFloat = 0
    @State private var spin: Double = 0
    @State private var flash = 0.0
    @State private var textOpacity = 0.0
    @State private var textOffset: CGFloat = 12

    var body: some View {
        ZStack {
            Color("LaunchBackground").ignoresSafeArea()
            RadialGradient(colors: [Color("BrandLime").opacity(0.18), .clear],
                           center: .center, startRadius: 10, endRadius: 360)
                .ignoresSafeArea()

            let layout = portrait ? AnyLayout(VStackLayout(spacing: 22)) : AnyLayout(HStackLayout(spacing: 28))
            layout {
                Image("LaunchLogo")
                    .resizable()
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
        // 1. "Mira": o obturador gira um pouco e fecha
        withAnimation(.easeInOut(duration: 0.35)) {
            spin = 60
            logoScale = 0.88
        }
        // 2. Disparo: clarão rápido
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            withAnimation(.easeOut(duration: 0.08)) { flash = 0.55 }
            withAnimation(.easeIn(duration: 0.3).delay(0.08)) { flash = 0 }
            withAnimation(.spring(response: 0.45, dampingFraction: 0.65)) { logoScale = 1.0 }
        }
        // 3. Nome e frase entram
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) {
                textOpacity = 1
                textOffset = 0
            }
        }
        // 4. Sai para a câmera
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.7) { onFinished() }
    }
}
