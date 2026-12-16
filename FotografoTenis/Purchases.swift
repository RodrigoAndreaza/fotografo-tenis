import Foundation
import StoreKit

/// Compra única (não consumível) que libera o Smashot Completo.
/// Sem a compra, cada sessão guarda até `freeLimit` fotos (ou clipes, no modo só vídeo).
@MainActor
final class Purchases: ObservableObject {
    nonisolated static let productID = "com.rodrigoandreaza.smashot.acesso"
    nonisolated static let freeLimit = 5

    @Published private(set) var unlocked: Bool
    @Published private(set) var product: Product?
    @Published private(set) var busy = false
    @Published var errorMessage: String?

    private var updates: Task<Void, Never>?   // vive enquanto o app estiver aberto

    init() {
        // Cache local para o app abrir liberado mesmo sem rede; o StoreKit confirma em seguida.
        unlocked = UserDefaults.standard.bool(forKey: "smashotUnlocked")
        updates = Task { [weak self] in
            for await result in Transaction.updates {
                if case .verified(let t) = result {
                    await t.finish()
                    await self?.refresh()
                }
            }
        }
        Task { await load() }
    }

    func load() async {
        do {
            product = try await Product.products(for: [Self.productID]).first
        } catch {
            product = nil
        }
        await refresh()
    }

    /// Confere as compras válidas no aparelho (inclui reembolso revogado).
    func refresh() async {
        var has = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let t) = result, t.productID == Self.productID, t.revocationDate == nil {
                has = true
            }
        }
        setUnlocked(has)
    }

    func buy() async {
        if product == nil { await load() }
        guard let product else {
            errorMessage = String(localized: "A loja não respondeu. Tente de novo em instantes.")
            return
        }
        busy = true
        defer { busy = false }
        do {
            switch try await product.purchase() {
            case .success(let result):
                if case .verified(let t) = result {
                    await t.finish()
                    setUnlocked(true)
                } else {
                    errorMessage = String(localized: "Não foi possível confirmar a compra.")
                }
            case .pending:
                errorMessage = String(localized: "A compra está aguardando aprovação.")
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            errorMessage = String(localized: "A compra não foi concluída. Tente de novo.")
        }
    }

    func restore() async {
        busy = true
        defer { busy = false }
        do { try await AppStore.sync() } catch { }
        await refresh()
        if !unlocked { errorMessage = String(localized: "Nenhuma compra encontrada para este ID Apple.") }
    }

    private func setUnlocked(_ v: Bool) {
        unlocked = v
        UserDefaults.standard.set(v, forKey: "smashotUnlocked")
    }
}
