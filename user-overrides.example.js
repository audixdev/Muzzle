// Muzzle overrides: your changes on top of Muzzle.
//
// Copy this file to user-overrides.js and uncomment what you want.
// install.sh appends user-overrides.js after Muzzle's user.js, and the
// last value wins. The Home Manager module takes the same lines through
// programs.muzzle.overrides.
//
// user-overrides.js is ignored by git, so updating Muzzle never touches it.

/*** Undo some of Muzzle ***/

// Search suggestions while typing.
// user_pref("browser.search.suggest.enabled", true);

// Standard tracking protection instead of Strict, if too many sites break.
// user_pref("browser.contentblocking.category", "standard");

// Plain HTTP without the warning page.
// user_pref("dom.security.https_only_mode", false);

// Send crash reports (and let about:crashes link to them).
// user_pref("browser.tabs.crashReporting.sendReport", true);
// user_pref("breakpad.reportURL", "https://crash-stats.mozilla.org/report/index/");

// Recommended stories on New Tab.
// user_pref("browser.newtabpage.activity-stream.feeds.section.topstories", true);

// AI features, one at a time (or all of them: "available").
// user_pref("browser.ai.control.default", "available");
// user_pref("browser.ml.enable", true);
// user_pref("browser.ml.chat.enabled", true);

/*** Go further ***/

// Blank page instead of New Tab. Saves a little memory and loads nothing.
// Cost: no shortcuts or search box on new tabs.
// user_pref("browser.newtabpage.enabled", false);
// user_pref("browser.startup.homepage", "about:blank");

// Turn off Translations too. It runs on your machine and sends nothing,
// but downloads language models when you first use a language.
// user_pref("browser.translations.enable", false);

// Ask websites not to sell or share your data (Global Privacy Control).
// Cost: none; most sites ignore it.
// user_pref("privacy.globalprivacycontrol.enabled", true);
