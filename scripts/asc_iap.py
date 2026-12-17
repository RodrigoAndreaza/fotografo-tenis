"""Configura a compra única do Smashot no App Store Connect pela API.

Uso: python3 scripts/asc_iap.py probe|create
Não imprime chaves nem dados da conta: o repositório é público e os logs também.
"""
import os, sys, time, json
import jwt, requests

BUNDLE = "com.rodrigoandreaza.smashot"
PRODUCT_ID = "com.rodrigoandreaza.smashot.acesso"
REF_NAME = "Smashot acesso completo"
PRICES = {"USA": "19.99", "BRA": "49.9", "ESP": "19.99"}
LOCS = {
    "pt-BR": ("Smashot Completo", "Fotos sem limite por sessão, para sempre."),
    "es-ES": ("Smashot Completo", "Fotos sin límite por sesión, para siempre."),
    "en-US": ("Smashot Full Access", "Unlimited photos per session, forever."),
    "es-MX": ("Smashot Completo", "Fotos sin límite por sesión, para siempre."),
}
API = "https://api.appstoreconnect.apple.com"


def token():
    key = open(os.environ["KEY_PATH"]).read()
    now = int(time.time())
    return jwt.encode({"iss": os.environ["ISSUER_ID"].strip(), "iat": now, "exp": now + 1100,
                       "aud": "appstoreconnect-v1"}, key, algorithm="ES256",
                      headers={"kid": os.environ["KEY_ID"].strip(), "typ": "JWT"})


S = requests.Session()
S.headers["Authorization"] = f"Bearer {token()}"


def call(method, path, **kw):
    r = S.request(method, API + path, **kw)
    if not r.ok:
        errs = [(e.get("code"), e.get("title"), e.get("detail")) for e in r.json().get("errors", [])] if r.content else []
        print(f"  {method} {path.split('?')[0]} -> {r.status_code} {errs}")
    return r


def pages(path, params=None):
    out, url, params = [], path, dict(params or {}, limit=200)
    while url:
        r = call("GET", url, params=params)
        r.raise_for_status()
        out += r.json()["data"]
        nxt = r.json().get("links", {}).get("next")
        url, params = (nxt.replace(API, ""), None) if nxt else (None, None)
    return out


def app_id():
    r = call("GET", "/v1/apps", params={"filter[bundleId]": BUNDLE})
    r.raise_for_status()
    return r.json()["data"][0]["id"]


def existing(aid):
    r = call("GET", f"/v1/apps/{aid}/inAppPurchasesV2", params={"limit": 200})
    iaps = r.json().get("data", []) if r.ok else []
    print("Compras dentro do app já cadastradas:", len(iaps))
    for i in iaps:
        a = i["attributes"]
        print("  -", a.get("productId"), a.get("inAppPurchaseType"), a.get("state"), "|", a.get("name"))
    r = call("GET", f"/v1/apps/{aid}/subscriptionGroups", params={"limit": 50, "include": "subscriptions"})
    if r.ok:
        groups = r.json().get("data", [])
        print("Grupos de assinatura:", len(groups))
        for g in groups:
            print("  - grupo:", g["attributes"].get("referenceName"))
        for s in r.json().get("included", []):
            a = s["attributes"]
            print("    assinatura:", a.get("productId"), a.get("state"), a.get("subscriptionPeriod"))
    return iaps


def probe():
    aid = app_id()
    print("App encontrado pelo bundle", BUNDLE)
    existing(aid)
    r = call("GET", "/v1/users", params={"limit": 1})
    print("Chave com papel de Admin:", "sim" if r.ok else f"não ({r.status_code})")
    r = call("GET", f"/v1/apps/{aid}/appStoreVersions", params={"limit": 5})
    if r.ok:
        for v in r.json()["data"]:
            a = v["attributes"]
            print("Versão na loja:", a.get("versionString"), a.get("appStoreState") or a.get("appVersionState"))
    for terr, price in PRICES.items():
        if True:
            vals = [p["attributes"]["customerPrice"] for p in pages(f"/v1/apps/{aid}/appPricePoints", {"filter[territory]": terr})]
            near = sorted(vals, key=lambda x: abs(float(x) - float(price)))[:4]
            print(f"Faixas de preço {terr} perto de {price}:", near, "| exata:", price in vals or f"{float(price):.2f}" in vals)


def find_price_point(iap, terr, price):
    for p in pages(f"/v2/inAppPurchases/{iap}/pricePoints", {"filter[territory]": terr}):
        if float(p["attributes"]["customerPrice"]) == float(price):
            return p["id"]
    raise SystemExit(f"Sem faixa {price} em {terr}")


def create():
    probe()
    aid = app_id()
    iaps = existing(aid)
    match = [i for i in iaps if i["attributes"].get("productId") == PRODUCT_ID]
    if match:
        iap = match[0]["id"]
        print("Compra já existe; só completo o que faltar.")
    else:
        body = {"data": {"type": "inAppPurchases", "attributes": {
            "name": REF_NAME, "productId": PRODUCT_ID, "inAppPurchaseType": "NON_CONSUMABLE",
            "reviewNote": "Unlocks unlimited photos per session. Free users keep 5 photos per session."},
            "relationships": {"app": {"data": {"type": "apps", "id": aid}}}}}
        r = call("POST", "/v2/inAppPurchases", json=body)
        r.raise_for_status()
        iap = r.json()["data"]["id"]
        print("Compra criada:", PRODUCT_ID)

    r = call("GET", f"/v2/inAppPurchases/{iap}/inAppPurchaseLocalizations", params={"limit": 50})
    have = {l["attributes"]["locale"] for l in r.json().get("data", [])} if r.ok else set()
    for loc, (name, desc) in LOCS.items():
        if loc in have:
            continue
        r = call("POST", "/v1/inAppPurchaseLocalizations", json={"data": {"type": "inAppPurchaseLocalizations",
                 "attributes": {"locale": loc, "name": name, "description": desc},
                 "relationships": {"inAppPurchaseV2": {"data": {"type": "inAppPurchases", "id": iap}}}}})
        print("Texto", loc, "ok" if r.ok else "falhou")

    pp = {t: find_price_point(iap, t, p) for t, p in PRICES.items()}
    included, manual = [], []
    for n, (t, pid) in enumerate(pp.items()):
        ref = f"${{price{n}}}"
        manual.append({"type": "inAppPurchasePrices", "id": ref})
        included.append({"type": "inAppPurchasePrices", "id": ref, "attributes": {"startDate": None},
                         "relationships": {"inAppPurchasePricePoint": {"data": {"type": "inAppPurchasePricePoints", "id": pid}}}})
    r = call("POST", "/v1/inAppPurchasePriceSchedules", json={"data": {"type": "inAppPurchasePriceSchedules",
             "relationships": {"inAppPurchase": {"data": {"type": "inAppPurchases", "id": iap}},
                               "baseTerritory": {"data": {"type": "territories", "id": "USA"}},
                               "manualPrices": {"data": manual}}}, "included": included})
    print("Preços (EUA base, BR e ES fixos, demais pela Apple):", "ok" if r.ok else "falhou")

    terrs = [t["id"] for t in pages("/v1/territories")]
    r = call("POST", "/v1/inAppPurchaseAvailabilities", json={"data": {"type": "inAppPurchaseAvailabilities",
             "attributes": {"availableInNewTerritories": True},
             "relationships": {"inAppPurchase": {"data": {"type": "inAppPurchases", "id": iap}},
                               "availableTerritories": {"data": [{"type": "territories", "id": t} for t in terrs]}}}})
    print("Disponível em", len(terrs), "países:", "ok" if r.ok else "falhou")

    r = call("GET", f"/v2/inAppPurchases/{iap}")
    if r.ok:
        print("Estado final:", r.json()["data"]["attributes"].get("state"))


def verify():
    aid = app_id()
    iap = [i for i in existing(aid) if i["attributes"].get("productId") == PRODUCT_ID][0]["id"]
    for l in pages(f"/v2/inAppPurchases/{iap}/inAppPurchaseLocalizations"):
        a = l["attributes"]
        print("Texto", a["locale"], "|", a["name"], "|", a["description"], "|", a.get("state"))
    r = call("GET", f"/v1/inAppPurchasePriceSchedules/{iap}/manualPrices",
             params={"include": "inAppPurchasePricePoint,territory", "limit": 50})
    if r.ok:
        pts = {x["id"]: x for x in r.json().get("included", []) if x["type"] == "inAppPurchasePricePoints"}
        for m in r.json()["data"]:
            pp = pts.get(m["relationships"]["inAppPurchasePricePoint"]["data"]["id"], {})
            t = m["relationships"]["territory"]["data"]["id"]
            print("Preço manual", t, pp.get("attributes", {}).get("customerPrice"), "| início", m["attributes"].get("startDate"))
    r = call("GET", f"/v1/inAppPurchasePriceSchedules/{iap}/baseTerritory")
    if r.ok:
        print("País base:", r.json()["data"]["id"])
    r = call("GET", f"/v2/inAppPurchases/{iap}/appStoreReviewScreenshot")
    print("Captura para a revisão:", "sim" if r.ok and r.json().get("data") else "falta")
    print("Estado:", call("GET", f"/v2/inAppPurchases/{iap}").json()["data"]["attributes"].get("state"))


def screenshot():
    import hashlib
    path = os.path.join(os.path.dirname(__file__), "review", "tela-de-venda.png")
    data = open(path, "rb").read()
    aid = app_id()
    iap = [i for i in existing(aid) if i["attributes"].get("productId") == PRODUCT_ID][0]["id"]
    r = call("GET", f"/v2/inAppPurchases/{iap}/appStoreReviewScreenshot")
    if r.ok and r.json().get("data"):
        old = r.json()["data"]["id"]
        call("DELETE", f"/v1/inAppPurchaseAppStoreReviewScreenshots/{old}")
        print("Captura anterior substituída")
    r = call("POST", "/v1/inAppPurchaseAppStoreReviewScreenshots", json={"data": {
        "type": "inAppPurchaseAppStoreReviewScreenshots",
        "attributes": {"fileName": "tela-de-venda.png", "fileSize": len(data)},
        "relationships": {"inAppPurchaseV2": {"data": {"type": "inAppPurchases", "id": iap}}}}})
    r.raise_for_status()
    shot = r.json()["data"]
    for op in shot["attributes"]["uploadOperations"]:
        chunk = data[op["offset"]:op["offset"] + op["length"]]
        headers = {h["name"]: h["value"] for h in op.get("requestHeaders", [])}
        u = requests.request(op["method"], op["url"], headers=headers, data=chunk)
        print("Parte enviada:", u.status_code)
        u.raise_for_status()
    r = call("PATCH", f"/v1/inAppPurchaseAppStoreReviewScreenshots/{shot['id']}", json={"data": {
        "type": "inAppPurchaseAppStoreReviewScreenshots", "id": shot["id"],
        "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}})
    print("Captura confirmada:", "ok" if r.ok else "falhou")
    for _ in range(10):
        time.sleep(6)
        r = call("GET", f"/v1/inAppPurchaseAppStoreReviewScreenshots/{shot['id']}")
        st = r.json()["data"]["attributes"].get("assetDeliveryState", {}) if r.ok else {}
        if st.get("state") in ("COMPLETE", "FAILED"):
            break
    print("Processamento da captura:", st.get("state"), st.get("errors") or "")
    verify()


def latam():
    """Adiciona os textos que faltarem (es-MX) e mostra onde o app e a compra estão à venda."""
    aid = app_id()
    iap = [i for i in existing(aid) if i["attributes"].get("productId") == PRODUCT_ID][0]["id"]
    r = call("GET", f"/v2/inAppPurchases/{iap}/inAppPurchaseLocalizations", params={"limit": 50})
    have = {l["attributes"]["locale"] for l in r.json().get("data", [])} if r.ok else set()
    for loc, (name, desc) in LOCS.items():
        if loc in have:
            continue
        r = call("POST", "/v1/inAppPurchaseLocalizations", json={"data": {"type": "inAppPurchaseLocalizations",
                 "attributes": {"locale": loc, "name": name, "description": desc},
                 "relationships": {"inAppPurchaseV2": {"data": {"type": "inAppPurchases", "id": iap}}}}})
        print("Texto novo", loc, "ok" if r.ok else "falhou")
    verify()
    watch = ["BRA", "USA", "MEX", "ARG", "CHL", "COL", "PER", "URY", "ESP", "DEU", "FRA", "CHN"]
    r = call("GET", f"/v2/inAppPurchases/{iap}/inAppPurchaseAvailability")
    if r.ok:
        av = r.json()["data"]["id"]
        ts = {t["id"] for t in pages(f"/v1/inAppPurchaseAvailabilities/{av}/availableTerritories")}
        print("Compra à venda em", len(ts), "países;", {w: (w in ts) for w in watch})
    r = call("GET", f"/v1/apps/{aid}/appAvailabilityV2")
    if r.ok:
        av = r.json()["data"]["id"]
        rows = pages(f"/v2/appAvailabilities/{av}/territoryAvailabilities", {"include": "territory"})
        on = {x["relationships"]["territory"]["data"]["id"] for x in rows if x["attributes"].get("available")}
        print("App à venda em", len(on), "países;", {w: (w in on) for w in watch})
    else:
        print("Disponibilidade do app ainda não definida")
    r = call("GET", f"/v1/apps/{aid}/appStoreVersions", params={"limit": 5, "include": "build"})
    if r.ok:
        for v in r.json()["data"]:
            a = v["attributes"]
            b = v["relationships"].get("build", {}).get("data")
            print("Versão", a.get("versionString"), a.get("appStoreState"), "| build ligada:", "sim" if b else "não")
    r = call("GET", f"/v1/apps/{aid}/builds", params={"limit": 3, "sort": "-uploadedDate"})
    if r.ok:
        for b in r.json()["data"]:
            a = b["attributes"]
            print("Build", a.get("version"), a.get("processingState"), "| expirada:", a.get("expired"))


SELL = ["BRA", "USA", "MEX", "ARG", "CHL", "COL", "PER", "URY", "PRY", "BOL", "ECU", "VEN",
        "CRI", "PAN", "GTM", "HND", "SLV", "NIC", "DOM"]


def vender():
    """App grátis (preço 0, EUA como base) e à venda só no Brasil, EUA e América Latina."""
    aid = app_id()
    pts = pages(f"/v1/apps/{aid}/appPricePoints", {"filter[territory]": "USA"})
    free = [p for p in pts if float(p["attributes"].get("customerPrice") or 0) == 0][0]["id"]
    r = call("POST", "/v1/appPriceSchedules", json={"data": {"type": "appPriceSchedules", "relationships": {
        "app": {"data": {"type": "apps", "id": aid}},
        "baseTerritory": {"data": {"type": "territories", "id": "USA"}},
        "manualPrices": {"data": [{"type": "appPrices", "id": "${free}"}]}}},
        "included": [{"type": "appPrices", "id": "${free}", "attributes": {"startDate": None},
                      "relationships": {"appPricePoint": {"data": {"type": "appPricePoints", "id": free}}}}]})
    print("Preço do app grátis:", "ok" if r.ok else "falhou")
    terrs = [t["id"] for t in pages("/v1/territories")]
    missing = [t for t in SELL if t not in terrs]
    if missing:
        print("Países fora da lista da Apple:", missing)
    refs, inc = [], []
    for n, t in enumerate(terrs):
        ref = f"${{t{n}}}"
        refs.append({"type": "territoryAvailabilities", "id": ref})
        inc.append({"type": "territoryAvailabilities", "id": ref,
                    "attributes": {"available": t in SELL, "releaseDate": None, "preOrderEnabled": False},
                    "relationships": {"territory": {"data": {"type": "territories", "id": t}}}})
    r = call("POST", "/v2/appAvailabilities", json={"data": {"type": "appAvailabilities",
             "attributes": {"availableInNewTerritories": False},
             "relationships": {"app": {"data": {"type": "apps", "id": aid}},
                               "territoryAvailabilities": {"data": refs}}}, "included": inc})
    print("Países do app:", "ok" if r.ok else "falhou")
    r = call("GET", f"/v1/apps/{aid}/appPriceSchedule/manualPrices", params={"include": "appPricePoint,territory"})
    if r.ok:
        pp = {x["id"]: x for x in r.json().get("included", []) if x["type"] == "appPricePoints"}
        for m in r.json()["data"]:
            print("Preço do app", m["relationships"]["territory"]["data"]["id"] if m["relationships"].get("territory", {}).get("data") else "?",
                  pp.get(m["relationships"]["appPricePoint"]["data"]["id"], {}).get("attributes", {}).get("customerPrice"))
    latam()


if __name__ == "__main__":
    {"probe": probe, "create": create, "verify": verify, "screenshot": screenshot, "latam": latam, "vender": vender}[sys.argv[1]]()
