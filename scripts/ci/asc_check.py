"""Prints what App Store Connect holds for the app's versions (locales, text lengths, screenshots)."""
import sys
sys.path.insert(0, __file__.rsplit("/", 1)[0])
from asc_metadata import call, BUNDLE_ID

app = call("GET", f"/apps?filter[bundleId]={BUNDLE_ID}")["data"][0]
print("App", app["id"], app["attributes"].get("name"), "primaryLocale:", app["attributes"].get("primaryLocale"))
for v in call("GET", f"/apps/{app['id']}/appStoreVersions?limit=10")["data"]:
    a = v["attributes"]
    print("Version", v["id"], a["platform"], a["versionString"], a["appStoreState"])
    for l in call("GET", f"/appStoreVersions/{v['id']}/appStoreVersionLocalizations?limit=50")["data"]:
        la = l["attributes"]
        sets = call("GET", f"/appStoreVersionLocalizations/{l['id']}/appScreenshotSets?limit=50")["data"]
        counts = {s["attributes"]["screenshotDisplayType"]: len(call("GET", f"/appScreenshotSets/{s['id']}/appScreenshots?limit=50")["data"]) for s in sets}
        print("  ", la["locale"], "desc", len(la.get("description") or ""), "kw", len(la.get("keywords") or ""), counts)
for i in call("GET", f"/apps/{app['id']}/appInfos")["data"]:
    print("AppInfo", i["id"], i["attributes"])
    for l in call("GET", f"/appInfos/{i['id']}/appInfoLocalizations?limit=50")["data"]:
        print("  ", l["attributes"]["locale"], l["attributes"].get("name"), "|", l["attributes"].get("subtitle"))

# In-app purchases and subscriptions: are they ready for TestFlight (status READY_TO_SUBMIT or later)?
for p in call("GET", f"/apps/{app['id']}/inAppPurchasesV2?limit=50").get("data", []):
    a = p["attributes"]
    print("IAP", a.get("productId"), a.get("inAppPurchaseType"), a.get("state"), "familySharable:", a.get("familySharable"))
for g in call("GET", f"/apps/{app['id']}/subscriptionGroups?limit=10").get("data", []):
    print("Subscription group", g["attributes"].get("referenceName"))
    for s in call("GET", f"/subscriptionGroups/{g['id']}/subscriptions?limit=10").get("data", []):
        a = s["attributes"]
        locs = call("GET", f"/subscriptions/{s['id']}/subscriptionLocalizations?limit=10").get("data", [])
        print("  SUB", a.get("productId"), a.get("subscriptionPeriod"), a.get("state"), "locales:", [l["attributes"].get("locale") for l in locs])
        # Why it may be "Missing Metadata": each piece Apple needs.
        def safe(path):
            try:
                return call("GET", path)
            except Exception as e:  # noqa: BLE001
                return {"error": str(e)[:120]}
        shot = safe(f"/subscriptions/{s['id']}/appStoreReviewScreenshot")
        prices = safe(f"/subscriptions/{s['id']}/prices?limit=1")
        avail = safe(f"/subscriptions/{s['id']}/subscriptionAvailability")
        print("    review screenshot:", "yes" if (shot.get("data") or {}).get("id") else "NO", (shot.get("data") or {}).get("attributes", {}).get("assetDeliveryState") if shot.get("data") else shot.get("error", ""))
        print("    prices (territories):", (prices.get("meta") or {}).get("paging", {}).get("total", prices.get("error", "?")))
        print("    availability:", (avail.get("data") or {}).get("attributes") if avail.get("data") else ("NOT SET " + avail.get("error", "")))
        print("    review note / name:", a.get("reviewNote") is not None, a.get("name"), "familySharable:", a.get("familySharable"))
    glocs = call("GET", f"/subscriptionGroups/{g['id']}/subscriptionGroupLocalizations?limit=10").get("data", [])
    print("  group localizations:", [(l["attributes"].get("locale"), l["attributes"].get("name")) for l in glocs] or "NONE")

# TestFlight crash reports (sent from the device after a crash) and their logs.
import os as _os
def _get(path):
    try:
        return call("GET", path)
    except Exception as e:  # noqa: BLE001
        return {"error": str(e)[:200]}
crashes = _get(f"/apps/{app['id']}/betaFeedbackCrashSubmissions?limit=10&sort=-createdDate")
print("Crash reports:", len(crashes.get("data", [])), crashes.get("error", ""))
_os.makedirs("crashlogs", exist_ok=True)
for c in crashes.get("data", []):
    a = c["attributes"]
    print("CRASH", a.get("createdDate"), a.get("deviceModel"), a.get("osVersion"), "build:", a.get("appPlatform"), a.get("comment"))
    log = _get(f"/betaFeedbackCrashSubmissions/{c['id']}/crashLog")
    text = ((log.get("data") or {}).get("attributes") or {}).get("logText") or log.get("error", "")
    with open(f"crashlogs/{a.get('createdDate','x').replace(':','-')}.txt", "w") as f:
        f.write(text)
    print("   log bytes:", len(text))
