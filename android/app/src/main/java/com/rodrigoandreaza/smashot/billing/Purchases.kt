package com.rodrigoandreaza.smashot.billing

import android.app.Activity
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.android.billingclient.api.AcknowledgePurchaseParams
import com.android.billingclient.api.BillingClient
import com.android.billingclient.api.BillingClientStateListener
import com.android.billingclient.api.BillingFlowParams
import com.android.billingclient.api.BillingResult
import com.android.billingclient.api.PendingPurchasesParams
import com.android.billingclient.api.ProductDetails
import com.android.billingclient.api.Purchase
import com.android.billingclient.api.QueryProductDetailsParams
import com.android.billingclient.api.QueryPurchasesParams
import com.rodrigoandreaza.smashot.Prefs
import com.rodrigoandreaza.smashot.R

/**
 * Compra única (produto não consumível) que libera o Smashot Completo, pela Google Play.
 * Sem a compra, cada sessão guarda até [FREE_LIMIT] fotos.
 */
class Purchases(private val context: Context, private val prefs: Prefs) {
    private val main = Handler(Looper.getMainLooper())

    // Cache local para o app abrir liberado mesmo sem rede; a Play confirma em seguida.
    var unlocked by mutableStateOf(prefs.unlocked)
        private set
    var price by mutableStateOf<String?>(null)
        private set
    var busy by mutableStateOf(false)
        private set
    var errorMessage by mutableStateOf<String?>(null)

    private var product: ProductDetails? = null
    private var restoring = false

    private val client: BillingClient = BillingClient.newBuilder(context)
        .setListener { result, purchases -> main.post { onPurchasesUpdated(result, purchases) } }
        .enablePendingPurchases(PendingPurchasesParams.newBuilder().enableOneTimeProducts().build())
        .build()

    init {
        connect { load(); refresh() }
    }

    private fun connect(then: () -> Unit) {
        if (client.isReady) return then()
        client.startConnection(object : BillingClientStateListener {
            override fun onBillingSetupFinished(result: BillingResult) {
                main.post {
                    if (result.responseCode == BillingClient.BillingResponseCode.OK) then()
                    else Log.w(TAG, "Play indisponível: ${result.debugMessage}")
                }
            }

            override fun onBillingServiceDisconnected() {}
        })
    }

    fun load() {
        val params = QueryProductDetailsParams.newBuilder()
            .setProductList(
                listOf(
                    QueryProductDetailsParams.Product.newBuilder()
                        .setProductId(PRODUCT_ID)
                        .setProductType(BillingClient.ProductType.INAPP)
                        .build()
                )
            ).build()
        client.queryProductDetailsAsync(params) { _, result ->
            val p = result.productDetailsList.firstOrNull()
            main.post {
                product = p
                price = p?.oneTimePurchaseOfferDetails?.formattedPrice
            }
        }
    }

    /** Confere as compras válidas desta conta Google (inclui reembolso, que some da lista). */
    fun refresh() {
        val params = QueryPurchasesParams.newBuilder().setProductType(BillingClient.ProductType.INAPP).build()
        client.queryPurchasesAsync(params) { result, list ->
            main.post {
                if (result.responseCode != BillingClient.BillingResponseCode.OK) {
                    if (restoring) fail(R.string.store_no_response)
                    return@post
                }
                val owned = list.filter { PRODUCT_ID in it.products && it.purchaseState == Purchase.PurchaseState.PURCHASED }
                owned.forEach { acknowledge(it) }
                markUnlocked(owned.isNotEmpty())
                if (restoring && owned.isEmpty()) fail(R.string.store_none_found)
                restoring = false
                busy = false
            }
        }
    }

    fun buy(activity: Activity) {
        val p = product
        if (p == null) {
            connect { load() }
            fail(R.string.store_no_response)
            return
        }
        busy = true
        val params = BillingFlowParams.newBuilder()
            .setProductDetailsParamsList(listOf(BillingFlowParams.ProductDetailsParams.newBuilder().setProductDetails(p).build()))
            .build()
        val r = client.launchBillingFlow(activity, params)
        if (r.responseCode != BillingClient.BillingResponseCode.OK) {
            busy = false
            fail(R.string.store_not_completed)
        }
    }

    fun restore() {
        busy = true
        restoring = true
        connect { refresh() }
    }

    private fun onPurchasesUpdated(result: BillingResult, purchases: List<Purchase>?) {
        busy = false
        when (result.responseCode) {
            BillingClient.BillingResponseCode.OK -> {
                for (p in purchases.orEmpty()) {
                    if (PRODUCT_ID !in p.products) continue
                    when (p.purchaseState) {
                        Purchase.PurchaseState.PURCHASED -> { acknowledge(p); markUnlocked(true) }
                        Purchase.PurchaseState.PENDING -> fail(R.string.store_pending)
                        else -> {}
                    }
                }
            }
            BillingClient.BillingResponseCode.ITEM_ALREADY_OWNED -> refresh()
            BillingClient.BillingResponseCode.USER_CANCELED -> {}
            else -> fail(R.string.store_not_completed)
        }
    }

    /** A Play devolve o dinheiro se a compra não for confirmada em 3 dias. */
    private fun acknowledge(p: Purchase) {
        if (p.isAcknowledged) return
        val params = AcknowledgePurchaseParams.newBuilder().setPurchaseToken(p.purchaseToken).build()
        client.acknowledgePurchase(params) { r ->
            if (r.responseCode != BillingClient.BillingResponseCode.OK) Log.w(TAG, "Confirmação pendente: ${r.debugMessage}")
        }
    }

    private fun markUnlocked(v: Boolean) {
        unlocked = v
        prefs.unlocked = v
    }

    private fun fail(res: Int) {
        busy = false
        restoring = false
        errorMessage = context.getString(res)
    }

    fun close() = client.endConnection()

    companion object {
        const val PRODUCT_ID = "com.rodrigoandreaza.smashot.acesso"
        const val FREE_LIMIT = 5
        private const val TAG = "SmashotBilling"
    }
}
