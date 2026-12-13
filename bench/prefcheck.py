#!/usr/bin/env python3
"""Load user.js in a real Firefox and check every pref in it.

For each pref it reports whether Firefox knows it (has a default value),
whether our value took effect, and whether it differs from the default.
It also prints the AI feature states and what Strict tracking protection
turned on, since those are set indirectly.

    python3 bench/prefcheck.py --firefox /path/to/firefox [--user-js user.js]

Exit status is 1 if any pref is unknown, not applied, or the same as the
default.
"""

import argparse
import json
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ffdriver  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
from userjs import parse_user_js  # noqa: E402

# Prefs Firefox reads with a fallback in code but never declares a default
# for. Checked by hand against the Firefox 162 source; the CI lint still
# checks the name appears in Firefox's code.
NO_DEFAULT_OK = {
    "extensions.getAddons.showPane",
    # Firefox writes this one itself on first run ("standard").
    "browser.contentblocking.category",
}

AI_STATE = """
const mods = {
  translations: ["chrome://global/content/translations/TranslationsFeature.sys.mjs", "TranslationsFeature"],
  speechRecognition: ["moz-src:///dom/media/webspeech/recognition/SpeechRecognitionFeature.sys.mjs", "SpeechRecognitionFeature"],
  generatedWidgets: ["moz-src:///browser/components/widgets/GeneratedWidgetsFeature.sys.mjs", "GeneratedWidgetsFeature"],
  pdfjsAltText: ["resource://pdf.js/PdfJsAIFeature.sys.mjs", "PdfJsGuessAltTextFeature"],
  smartTabGroups: ["moz-src:///browser/components/tabbrowser/SmartTabGrouping.sys.mjs", "SmartTabGroupingManager"],
  linkPreview: ["moz-src:///browser/components/genai/LinkPreview.sys.mjs", "LinkPreview"],
  chatbot: ["moz-src:///browser/components/genai/GenAI.sys.mjs", "GenAI"],
  smartWindow: ["moz-src:///browser/components/aiwindow/ui/modules/AIWindow.sys.mjs", "AIWindow"],
};
const out = {};
for (const [k, [url, name]] of Object.entries(mods)) {
  try {
    const cls = ChromeUtils.importESModule(url)[name];
    out[k] = "aiControlState" in cls ? cls.aiControlState
           : ("isBlocked" in cls ? (cls.isBlocked ? "blocked" : "not blocked") : "?");
  } catch (e) { out[k] = "error: " + e.message; }
}
return JSON.stringify(out);
"""

ETP_PREFS = [
    "network.cookie.cookieBehavior",
    "privacy.trackingprotection.enabled",
    "privacy.trackingprotection.socialtracking.enabled",
    "privacy.trackingprotection.cryptomining.enabled",
    "privacy.trackingprotection.fingerprinting.enabled",
    "privacy.fingerprintingProtection",
    "privacy.query_stripping.enabled",
    "privacy.query_stripping.enabled.pbmode",
    "network.http.referer.disallowCrossSiteRelaxingDefault.top_navigation",
    "privacy.annotate_channels.strict_list.enabled",
    "privacy.bounceTrackingProtection.mode",
]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--firefox", required=True)
    ap.add_argument("--user-js", default=os.path.join(ROOT, "user.js"))
    ap.add_argument("--settle", type=float, default=10.0)
    ap.add_argument("--headless", action="store_true")
    a = ap.parse_args()

    prefs = parse_user_js(open(a.user_js).read())
    names = [p.name for p in prefs]

    # Defaults from a stock profile, values from a Muzzle profile.
    results = {}
    for label, uj in (("stock", None), ("muzzle", a.user_js)):
        prof = ffdriver.make_profile(uj)
        ff = ffdriver.Firefox(a.firefox, prof, headless=a.headless)
        try:
            time.sleep(a.settle)  # let New Tab register its prefs
            results[label] = {
                "prefs": ff.read_prefs(names + ETP_PREFS),
                "ai": json.loads(ff.js(AI_STATE, chrome=True)),
                "version": ff.js("return Services.appinfo.version;", chrome=True),
            }
        finally:
            ff.quit()
            ffdriver.remove_profile(prof)

    stock, mz = results["stock"], results["muzzle"]
    print(f"Firefox {mz['version']}\n")
    bad = 0
    for p in prefs:
        s, m = stock["prefs"][p.name], mz["prefs"][p.name]
        if not s["hasDefault"] and p.name not in NO_DEFAULT_OK:
            status = "UNKNOWN"
        elif m["value"] != p.value:
            status = "NOT APPLIED"
        elif s["value"] == p.value:
            status = "SAME AS DEFAULT"
        else:
            status = "ok"
        if status != "ok":
            bad += 1
        print(f"{status:16} {p.name} = {json.dumps(p.value)}  (stock: {json.dumps(s['value'])})")

    print("\nStrict tracking protection, stock -> Muzzle:")
    for n in ETP_PREFS:
        s, m = stock["prefs"][n]["value"], mz["prefs"][n]["value"]
        mark = "" if s == m else "  *"
        print(f"  {n}: {json.dumps(s)} -> {json.dumps(m)}{mark}")

    print("\nAI features, stock -> Muzzle:")
    for k in mz["ai"]:
        print(f"  {k}: {stock['ai'][k]} -> {mz['ai'][k]}")

    print(f"\n{len(prefs)} prefs, {bad} problem(s).")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
