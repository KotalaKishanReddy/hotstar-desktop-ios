# JioHotstar Desktop (iOS)

Unofficial personal-use wrapper that opens jiohotstar.com in an in-app
browser (`WKWebView`) with a desktop Safari user-agent, so the desktop
site and its video play, while an injected viewport fix keeps the desktop
layout readable at phone width. Back/forward/home/reload, swipe-back,
persistent login cookies, inline + picture-in-picture video.

Not affiliated with JioStar, Disney, or Hotstar. Use your own account and
respect the service's terms.

## Ad blocking (built in, no extension needed)

uBlock Origin itself cannot run here: Safari extensions only run inside
Safari, never inside another app's web view, and there is no public API
to embed one. So the app carries a small dedicated equivalent with
uBlock's two main mechanisms:

- **Network blocking** — `blocker.json` (10,000 rules) compiled as a
  WebKit content-rule list: ad/tracker domains generated from EasyList +
  uBlock Origin's own filter list by `tools/generate_blocker.py`.
- **Cosmetic hiding** — `cosmetic.json` (500 generic selectors) injected
  as a stylesheet before page scripts run, hiding ad containers.

Limits, honestly: ads stitched into the video stream itself (same CDN as
the content) are not blocked, and there are no scriptlet/filter-list
features. If you need full uBlock, use Safari itself (where the installed
uBlock Origin Lite works) and tap aA → Request Desktop Website once.

Regenerate the lists any time (needs internet):

```sh
python3 tools/generate_blocker.py
```

## Install the .ipa

Releases on GitHub contain `HotstarWrapper.ipa`, built unsigned by CI
from this exact source. An unsigned IPA cannot install directly — you
sign it with your own free Apple ID using a sideloading tool, which is
the normal, legitimate path and needs no developer account:

1. Download `HotstarWrapper.ipa` from the GitHub Release (or the
   Actions artifact of a manual run).
2. Install with [AltStore](https://altstore.io) / SideStore /
   Sideloadly, signed in with your Apple ID. The tool re-signs the app
   on your phone / Mac.
3. Free-Apple-ID signing expires after **7 days** — re-install the same
   IPA to refresh. A paid developer account lasts 1 year.

There is no App Store listing and nothing is hidden: the IPA is built
in the open by GitHub Actions from this repository, uses no private
Apple APIs, and contains only this app — which is also why it is not
"flagged": it never goes through App Review at all.

## Build from source (Mac + Xcode)

1. Install Xcode 16+, sign in with your Apple ID.
2. Open `HotstarWrapper.xcodeproj`; on the target's Signing &
   Capabilities, select your team and change the bundle ID to something
   unique (e.g. `com.yourname.hotstarwrapper`).
3. Run on your iPhone (▶), or set destination **Any iOS Device (arm64)**
   → **Product → Archive → Distribute App → Development** to export an
   `.ipa` yourself.

## Known risks

Hotstar may refuse playback/login in a web view or with a desktop
user-agent, and DRM behaviour can differ from Safari. If video fails,
note the exact error shown. Login cookies persist between launches;
clearing the app's data logs you out.
