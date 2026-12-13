// Muzzle: a privacy-focused, lightweight user.js for Firefox.
// Private by default. Light by design.
//
// https://github.com/audixdev/Muzzle
// Version: 1.0.1, checked against Firefox 162.
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
//
// Each pref says what it does and what it costs you. To change one, put
// your own user_pref line in user-overrides.js rather than editing this
// file; the install script appends it after this one, and the last value
// wins.
//
// What Muzzle never touches: site isolation (Fission), the sandbox, Safe
// Browsing, and updates.

/*** 1. TELEMETRY *********************************************************/

// Master switch for sending any data to Mozilla. Settings > Privacy has no
// checkbox for it; the ones below are what that page shows.
// Cost: Mozilla gets no data from you to fix bugs with.
user_pref("datareporting.policy.dataSubmissionEnabled", false);

// "Allow Firefox to send technical and interaction data to Mozilla."
// Turning it off also asks Mozilla to delete what it already has.
// Cost: none for you.
user_pref("datareporting.healthreport.uploadEnabled", false);

// "Send daily usage ping": a small ping that counts active users.
// Cost: none for you.
user_pref("datareporting.usage.uploadEnabled", false);

// Collect only the reduced "release" set of telemetry, and keep no local
// archive of pings in the profile. Upload is already off above; this cuts
// what gets gathered in the first place.
// Cost: about:telemetry shows less.
user_pref("toolkit.telemetry.unified", false);
user_pref("toolkit.telemetry.archive.enabled", false);

// Point the telemetry server at nothing, in case something still tries.
// Cost: none.
user_pref("toolkit.telemetry.server", "data:,");

// Individual pings that run on their own schedule: the one sent for a new
// profile, the one sent on shutdown (and the helper process that sends
// it), and the hang report ("background hang reporter").
// Cost: none for you.
user_pref("toolkit.telemetry.newProfilePing.enabled", false);
user_pref("toolkit.telemetry.firstShutdownPing.enabled", false);
user_pref("toolkit.telemetry.shutdownPingSender.enabled", false);
user_pref("toolkit.telemetry.bhrPing.enabled", false);

// New Tab page telemetry, including its separate "private" ping.
// Cost: none for you.
user_pref("browser.newtabpage.activity-stream.telemetry", false);
user_pref("browser.newtabpage.activity-stream.feeds.telemetry", false);
user_pref("browser.newtabpage.activity-stream.telemetry.privatePing.enabled", false);

// Sorting the search result pages you visit into topics and reporting the
// counts.
// Cost: none for you.
user_pref("browser.search.serpEventTelemetryCategorization.enabled", false);

/*** 2. STUDIES ***********************************************************/

// "Allow Firefox to install and run studies". Nimbus, the system that runs
// studies, enrolls you only if this and the technical-data upload above
// are both on, so either one keeps you out. (Normandy, the old study
// service, is an empty shell in Firefox 162 and gone in 163, so its prefs
// are left out.)
// Cost: you won't be enrolled in experiments. Bug fixes and updates still
// arrive normally.
user_pref("app.shield.optoutstudies.enabled", false);

/*** 3. CRASH REPORTS *****************************************************/

// Don't send a report when a tab crashes, and don't link crash IDs to
// Mozilla's crash site.
// Cost: crashes you hit won't reach the people who fix them. Reports
// still pile up in about:crashes; submit one by hand if you like
// (re-enable the URL first in user-overrides.js).
user_pref("browser.tabs.crashReporting.sendReport", false);
user_pref("breakpad.reportURL", "");

/*** 4. SPONSORED CONTENT AND RECOMMENDATIONS ****************************/

// Sponsored stories and sponsored shortcuts on the New Tab page, and the
// service that serves sponsored shortcuts.
// Cost: none. Your own shortcuts stay.
user_pref("browser.newtabpage.activity-stream.showSponsored", false);
user_pref("browser.newtabpage.activity-stream.showSponsoredTopSites", false);
user_pref("browser.topsites.contile.enabled", false);

// Recommended stories on New Tab. They're fetched from Mozilla's servers
// whether you look at them or not.
// Cost: no stories. Shortcuts and search stay.
user_pref("browser.newtabpage.activity-stream.feeds.section.topstories", false);

// The weather widget on New Tab. It looks up your location by IP.
// Cost: no weather.
user_pref("browser.newtabpage.activity-stream.showWeather", false);

// Firefox Suggest: sponsored and other suggestions from Mozilla in the
// address bar.
// Cost: no Suggest results. History, bookmarks and open tabs still show.
user_pref("browser.urlbar.quicksuggest.enabled", false);
user_pref("browser.urlbar.suggest.quicksuggest.sponsored", false);

// Extension and feature recommendations: in the Add-ons Manager, its
// "Recommendations" pane, as pop-ups while you browse ("CFR"), and in the
// "More from Mozilla" settings page.
// Cost: you'll find add-ons yourself.
user_pref("extensions.htmlaboutaddons.recommendations.enabled", false);
user_pref("extensions.getAddons.showPane", false);
user_pref("browser.discovery.enabled", false);
user_pref("browser.newtabpage.activity-stream.asrouter.userprefs.cfr.addons", false);
user_pref("browser.newtabpage.activity-stream.asrouter.userprefs.cfr.features", false);
user_pref("browser.preferences.moreFromMozilla", false);

// Mozilla VPN promotions (for example in private windows).
// Cost: none.
user_pref("browser.vpn_promo.enabled", false);

/*** 5. SEARCH SUGGESTIONS ************************************************/

// Send what you type in the address bar to your search engine to get
// suggestions, including "trending searches" on an empty address bar.
// Cost: no suggestions while typing. Search itself works as before.
user_pref("browser.search.suggest.enabled", false);
user_pref("browser.urlbar.suggest.trending", false);

/*** 6. TRACKING PROTECTION AND HTTPS *************************************/

// Enhanced Tracking Protection: Strict. Blocks trackers in all windows,
// cross-site cookies, cryptominers, fingerprinters and more. Firefox
// fills in the individual prefs itself.
// Cost: some sites break, mostly embedded videos, comment widgets and
// "log in with" buttons. Click the shield in the address bar to turn it
// off for one site.
user_pref("browser.contentblocking.category", "strict");

// HTTPS-Only Mode in all windows: upgrade every connection to HTTPS.
// Cost: sites without HTTPS show a warning page first; you can continue.
user_pref("dom.security.https_only_mode", true);

/*** 7. PREFETCHING *******************************************************/

// Don't fetch, resolve or connect to things you haven't asked for: links
// a page marks as "prefetch", DNS lookups for links on the page, and early
// connections when you hover a link or type in the address bar.
// Cost: pages can load a little slower. The benchmark measures it.
user_pref("network.prefetch-next", false);
user_pref("network.dns.disablePrefetch", true);
user_pref("network.dns.disablePrefetchFromHTTPS", true);
user_pref("network.http.speculative-parallel-limit", 0);
user_pref("browser.urlbar.speculativeConnect.enabled", false);
user_pref("browser.places.speculativeConnect.enabled", false);

/*** 8. AI FEATURES *******************************************************/

// Settings > AI Controls > "Block AI enhancements". Features left on
// "default" follow this, which covers the Smart Window, speech
// recognition and generated widgets. Translations has its own switch and
// stays on: it runs on your machine and sends nothing.
// Cost: no AI features until you pick them one by one in AI Controls.
user_pref("browser.ai.control.default", "blocked");

// The features that read their own pref rather than the control above:
// the AI chatbot sidebar, AI key points in link previews, and suggested
// tab groups (tab groups themselves still work).
// Cost: those features are gone.
user_pref("browser.ml.chat.enabled", false);
user_pref("browser.ml.linkPreview.enabled", false);
user_pref("browser.tabs.groups.smart.enabled", false);

// The local machine-learning engine behind the features above. With it
// off, Firefox never downloads models or starts its inference process.
// Translations uses its own engine and keeps working.
// Cost: none once the features are off. PDF alt-text guessing goes too.
user_pref("browser.ml.enable", false);

/*** 9. MEMORY ************************************************************/

// Unload background tabs when the system runs low on memory. On Linux
// this is off by default. When it's on, Firefox checks /proc/meminfo, and
// once available memory drops to 5% of RAM or 200 MB, it unloads the tab
// you haven't used for longest (only tabs idle for 10 minutes or more)
// and repeats while memory stays low. In our test it freed about 800 MB
// with 12 tabs open (see README, Benchmarks).
// Cost: an unloaded tab reloads when you click it, and may lose what you
// typed into it or where a video was.
user_pref("browser.tabs.unloadOnLowMemory", true);

// Other memory tweaks were tested and left out: fewer processes per site,
// a smaller back/forward cache, smaller memory and image caches, and no
// preloaded New Tab page. None clearly helped. bench/README.md explains.
