import SwiftUI

/// Tela de venda da compra única.
struct PaywallView: View {
    @EnvironmentObject var purchases: Purchases
    @Environment(\.dismiss) private var dismiss
    var reachedLimit = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    Image(systemName: "camera.aperture")
                        .font(.system(size: 56, weight: .semibold))
                        .foregroundStyle(Color("BrandLime"))
                        .padding(.top, 24)
                    Text("Smashot Completo").font(.largeTitle.bold())
                    if reachedLimit {
                        Text("Você chegou às \(Purchases.freeLimit) fotos grátis desta sessão. As fotos já tiradas continuam na galeria.")
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.secondary)
                    }
                    VStack(alignment: .leading, spacing: 14) {
                        benefit("infinity", "Fotos e vídeos sem limite em todas as sessões")
                        benefit("checkmark.seal", "Pagamento único: sem mensalidade")
                        benefit("person.2", "Vale para seus aparelhos com o mesmo ID Apple")
                    }
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))

                    Button {
                        Task {
                            await purchases.buy()
                            if purchases.unlocked { dismiss() }
                        }
                    } label: {
                        Group {
                            if purchases.busy {
                                ProgressView()
                            } else if let p = purchases.product {
                                Text("Liberar por \(p.displayPrice)")
                            } else {
                                Text("Liberar acesso completo")
                            }
                        }
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 52)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color("BrandLime"))
                    .foregroundStyle(.black)
                    .disabled(purchases.busy)

                    Button("Restaurar compras") {
                        Task {
                            await purchases.restore()
                            if purchases.unlocked { dismiss() }
                        }
                    }
                    .disabled(purchases.busy)

                    Text("Sem a compra, cada sessão guarda até \(Purchases.freeLimit) fotos.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 24)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Agora não") { dismiss() } }
            }
            .alert("Smashot", isPresented: Binding(get: { purchases.errorMessage != nil },
                                                   set: { if !$0 { purchases.errorMessage = nil } })) {
                Button("OK", role: .cancel) { }
            } message: {
                Text(purchases.errorMessage ?? "")
            }
        }
        .task { if purchases.product == nil { await purchases.load() } }
    }

    private func benefit(_ icon: String, _ text: LocalizedStringKey) -> some View {
        Label {
            Text(text)
        } icon: {
            Image(systemName: icon).foregroundStyle(Color("BrandLime"))
        }
    }
}
