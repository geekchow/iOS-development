# 5.3a — Sidebar: Deep Linking in Depth, and Why Apps Link Through `m.*` Domains

> **Where you are:** a companion to [5.3 — UIScene & SceneDelegate](03-scenes-and-scenedelegate.md). That file showed *where* a URL arrives (cold vs. warm). This one explains *what kinds* of links exist, how iOS decides to open your app instead of a web page, and why so many commercial apps share links like `https://m.example.com/item/123` instead of `https://www.example.com/...`.
> **What you'll know after this file:** the three kinds of deep link, how Universal Links are verified, the full set of entry points in code (including push notification taps), how to route a link safely through onboarding and login, and the engineering and product reasons behind a dedicated `m.*` (or other link-only) domain.

## Abbreviations

| Abbreviation | Full name | Meaning here |
|---|---|---|
| URL | Uniform Resource Locator | A web or app address such as `https://m.example.com/item/123` |
| AASA | apple-app-site-association | The JSON file on your domain that lists which app may open which paths |
| HTTPS | Hypertext Transfer Protocol Secure | Required for Universal Links and the AASA file |
| CDN | Content Delivery Network | Edge servers in front of a website; Apple also runs one that caches AASA files |
| DNS | Domain Name System | Maps a host name like `m.example.com` to servers |
| JSON | JavaScript Object Notation | The format of the AASA and `assetlinks.json` files |
| APNs | Apple Push Notification service | Apple's servers that deliver remote push notifications |
| SDK | Software Development Kit | Third-party libraries (attribution, link services) |
| UA | User Agent | The browser identification string a server sees |
| SEO | Search Engine Optimization | Making pages rank in search results |
| SPA | Single-Page Application | A web app that renders routes in JavaScript |
| UX | User Experience | How the flow feels to the user |

---

## 1. What a "deep link" is

A deep link is a link that opens an app **at a specific place** (a product, an order, a chat) instead of at its home screen. On iOS there are three families:

| Kind | Looks like | Who verifies it | If the app isn't installed |
|---|---|---|---|
| **Custom URL (Uniform Resource Locator) scheme** | `launchlab://lab`, `myshop://item/123` | Nobody. Any app can claim any scheme | Error ("Safari cannot open the page") or nothing |
| **Universal Link** | `https://m.example.com/item/123` | iOS, by fetching an AASA (apple-app-site-association) file from that exact host | The same URL opens as a normal web page |
| **Deferred deep link** | Any of the above, clicked *before* install | Your server or an attribution SDK (Software Development Kit) | User goes to the App Store, installs, and the first launch restores the original destination |

LaunchLab uses the first kind because it needs no server. Commercial apps rely on the second, and usually add the third for marketing campaigns.

### 1.1 Why custom schemes aren't enough

- **No ownership.** If two apps register `myshop://`, iOS picks one, and you can't control which. A malicious app can register your scheme and receive your links, including any tokens inside them.
- **No fallback.** When the app isn't installed, the link is dead. You can't print a custom-scheme URL in an email, a QR code, or a social post and expect it to work for everyone.
- **Friction.** Safari shows a confirmation alert ("Open in 'MyShop'?") before leaving the page.
- **Blocked by many in-app browsers and platforms.** Social apps and messengers often refuse to open arbitrary schemes from their web views.

Custom schemes are still fine for app-to-app calls you control (an OAuth callback, a companion app, the Simulator demo in this series). They are a poor choice for links that humans share.

### 1.2 Universal Links: an `https` URL that the app can claim

A Universal Link is an ordinary web URL. iOS opens it in your app **only if** the website and the app both agree:

1. **The app** lists the domain in its Associated Domains entitlement: `applinks:m.example.com`.
2. **The website** serves `https://m.example.com/.well-known/apple-app-site-association`, which names the app (Team ID + bundle ID) and the paths it may open.

Because only the domain owner can publish that file, and only the team that signs the app can ship that entitlement, nobody else can hijack the link. And because it's a real web URL, everyone without the app simply sees the web page.

---

## 2. How iOS verifies a Universal Link

*What happens between installing the app and the first tap on a link?*

```mermaid
sequenceDiagram
  participant Dev as Your server<br/>(m.example.com)
  participant ACDN as Apple's AASA CDN
  participant iOS as iOS (swcd daemon)
  participant App as Your app
  Note over iOS: App installed or updated
  iOS->>ACDN: GET AASA for m.example.com
  ACDN->>Dev: fetch /.well-known/apple-app-site-association<br/>(HTTPS, no redirects)
  Dev-->>ACDN: JSON: appIDs + path rules
  ACDN-->>iOS: cached AASA
  iOS->>iOS: store "m.example.com/item/* → App"
  Note over iOS: Later: user taps https://m.example.com/item/123
  iOS->>iOS: match host + path locally
  iOS->>App: launch / resume with NSUserActivity<br/>(webpageURL = the link)
```

Key facts that shape every design decision later in this article:

- **Verification is per exact host.** `applinks:example.com` does not cover `www.example.com` or `m.example.com`. Wildcards (`applinks:*.example.com`) match subdomains, but each subdomain must still serve its own AASA file, and the wildcard does not match the bare `example.com`.
- **The file is fetched by Apple's CDN (Content Delivery Network)** (since iOS 14), not directly by the device. It must be publicly reachable over HTTPS (Hypertext Transfer Protocol Secure), return JSON (JavaScript Object Notation), and must **not redirect**. A `example.com → www.example.com` redirect is a classic reason links silently fail.
- **It's fetched at install/update time and cached.** Changing the file doesn't take effect instantly on devices.
- **Matching happens on device, before any network call.** That's why a Universal Link opens the app instantly, and why the server is never told about the tap.

### 2.1 A minimal AASA file

```json
{
  "applinks": {
    "details": [
      {
        "appIDs": ["ABCDE12345.com.example.shop"],
        "components": [
          { "/": "/item/*",   "comment": "product pages" },
          { "/": "/order/*",  "comment": "order details" },
          { "/": "/promo/*",  "?": { "src": "?*" } },
          { "/": "/account/logout", "exclude": true }
        ]
      }
    ]
  },
  "webcredentials": { "apps": ["ABCDE12345.com.example.shop"] }
}
```

And the matching entitlement (Xcode → Signing & Capabilities → Associated Domains):

```
applinks:m.example.com
webcredentials:m.example.com
```

During development, `applinks:m.example.com?mode=developer` (with Developer Mode on the device) makes iOS fetch the file directly from your server, bypassing Apple's CDN cache.

---

## 3. Where links arrive in code (the full table)

Section 5.3 showed URLs for custom schemes. Universal Links arrive through a **different** API (`NSUserActivity`), and each still has a cold and a warm path:

| Link kind | Cold (scene not connected) | Warm (scene connected) |
|---|---|---|
| Custom scheme | `connectionOptions.urlContexts` in `scene(_:willConnectTo:options:)` | `scene(_:openURLContexts:)` |
| Universal Link | `connectionOptions.userActivities` (type `NSUserActivityTypeBrowsingWeb`) | `scene(_:continue:)` |
| SwiftUI | `.onOpenURL` (custom scheme **and** Universal Links) | same |
| Legacy (no scenes) | `application(_:open:options:)`, `application(_:continue:restorationHandler:)` | same |

*How do all four entry points end up in one place?*

```mermaid
flowchart LR
  A["willConnectTo<br/>urlContexts"] --> N[normalize to URL]
  B["willConnectTo<br/>userActivities"] --> N
  C["openURLContexts"] --> N
  D["continue userActivity"] --> N
  E["notification tap<br/>payload deeplink"] --> N
  N --> P["DeepLinkParser<br/>URL → Route?"]
  P -->|nil| X[ignore or open home]
  P -->|Route| R["Router<br/>(waits for onboarding/login)"]
  R --> UI[select tab / push screen]
```

Extending LaunchLab's `SceneDelegate` for Universal Links would look like this:

```swift
// Cold: inside scene(_:willConnectTo:options:), after makeKeyAndVisible()
if let url = connectionOptions.urlContexts.first?.url {
    DeepLinkHandler.handle(url, in: window)
} else if let activity = connectionOptions.userActivities.first,
          activity.activityType == NSUserActivityTypeBrowsingWeb,
          let url = activity.webpageURL {
    DeepLinkHandler.handle(url, in: window)
}

// Warm: Universal Link while the scene is running
func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {
    guard userActivity.activityType == NSUserActivityTypeBrowsingWeb,
          let url = userActivity.webpageURL, let window else { return }
    DeepLinkHandler.handle(url, in: window)
}
```

### 3.1 Parse into a route, don't act on raw URLs

LaunchLab's handler switches on `url.host` directly, which is fine for a demo. Production apps put a parser in between, so that `myshop://item/123` and `https://m.example.com/item/123` produce the **same** route, and so that untrusted input is validated in one place:

```swift
enum Route: Equatable {
    case item(id: String)
    case order(id: String)
    case home
}

enum DeepLinkParser {
    static let webHosts: Set<String> = ["m.example.com"]

    static func route(for url: URL) -> Route? {
        let parts: [String]
        switch url.scheme {
        case "myshop":                                   // myshop://item/123
            parts = [url.host ?? ""] + url.pathComponents.filter { $0 != "/" }
        case "https" where webHosts.contains(url.host ?? ""):  // https://m.example.com/item/123
            parts = url.pathComponents.filter { $0 != "/" }
        default:
            return nil
        }
        switch (parts.first, parts.dropFirst().first) {
        case ("item", let id?)  where id.allSatisfy(\.isNumber): return .item(id: id)
        case ("order", let id?) where id.allSatisfy(\.isNumber): return .order(id: id)
        case (nil, _): return .home
        default: return nil
        }
    }
}
```

Treat every link as **untrusted input**: anyone can craft one. Never perform an action (pay, delete, follow, log in with a token) directly from a link without confirmation in the UI.

### 3.2 Is tapping a push notification a deep link?

**Functionally, yes. Technically, it's a different entry point.** The user taps something outside the app and lands on a specific screen, which is what a deep link is for. But iOS doesn't hand you a URL. It calls your notification delegate with the notification's payload, and what that payload means is up to you.

| | URL deep link (scheme / Universal Link) | Push notification tap |
|---|---|---|
| What iOS delivers | A `URL` or an `NSUserActivity` | A `UNNotificationResponse` with a `userInfo` dictionary |
| Delivered to | `SceneDelegate` (5.3) | `UNUserNotificationCenterDelegate`, usually set up in the AppDelegate (5.2) |
| Who can send it | Anyone (scheme) or any web page linking to you (Universal Link) | Only your server, through APNs (Apple Push Notification service) with your credentials; local notifications come from your own app |
| App installed? | Not necessarily: needs a web or App Store fallback | Always, since only an installed app can receive it |
| Verification (AASA, domains) | Needed for Universal Links | Not needed |

**The pattern most apps use: put a link in the payload.** Instead of inventing a separate `"type": "order", "id": 123` format, the server sends the same link it would put in an email or SMS:

```json
{
  "aps": { "alert": { "title": "Your order has shipped", "body": "Tap to track it" } },
  "deeplink": "https://m.example.com/order/123"
}
```

The app takes that string out of the payload, turns it into a `URL`, and passes it to the same `DeepLinkParser` and router as every other entry point (the diagram in section 3). The server team gets one link format for push, email, SMS, QR codes, and web, and the app keeps one parser.

```swift
// AppDelegate: set the delegate in didFinishLaunching, before it returns,
// or a tap that cold-launches the app may be missed.
func application(_ application: UIApplication,
                 didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
    UNUserNotificationCenter.current().delegate = self
    return true
}

// Called when the user taps the notification: cold launch, background, or foreground.
func userNotificationCenter(_ center: UNUserNotificationCenter,
                            didReceive response: UNNotificationResponse,
                            withCompletionHandler completionHandler: @escaping () -> Void) {
    defer { completionHandler() }
    guard response.actionIdentifier == UNNotificationDefaultActionIdentifier,
          let link = response.notification.request.content.userInfo["deeplink"] as? String,
          let url = URL(string: link),
          let route = DeepLinkParser.route(for: url) else { return }
    AppRouter.shared.open(route)   // stores it as pending if the UI isn't ready (3.3)
}

// Optional: show the banner even when the app is in the foreground.
func userNotificationCenter(_ center: UNUserNotificationCenter,
                            willPresent notification: UNNotification,
                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
    completionHandler([.banner, .sound])
}
```

Points that differ from URL links:

- **One callback covers cold and warm.** `didReceive` fires whether the tap launched the app or resumed it, as long as the delegate was set during `didFinishLaunching`. With scenes, the same response is also exposed as `connectionOptions.notificationResponse` in `willConnectTo`. Handle it in **one** of the two places, or the user may be routed twice.
- **Timing matters even more.** On a cold launch, `didReceive` can arrive before `willConnectTo` has built the window. A router that keeps a pending route (3.3) is needed here, not optional.
- **Action buttons are separate.** If the notification has buttons (`UNNotificationAction`, for example "Reply" or "Mark as read"), `response.actionIdentifier` tells you which was tapped. Only the default action (a tap on the banner itself) should navigate. Other actions may run without opening any UI.
- **Still validate the payload.** It comes from your own server, but it passes through your backend's campaign tools and other people's code. Parse it through the same allow-list as any link, and never perform an action straight from it.

The same pattern covers other "tap outside, land inside" features: **widgets** (`widgetURL` / `Link`, which arrive as URLs through `openURLContexts`), **Live Activities** (also `widgetURL`), **home-screen quick actions** (`UIApplicationShortcutItem`, with a link in `userInfo`), **Spotlight results** (`NSUserActivity`), and **Handoff**. Each has its own callback, and all of them should end in the same parser and router.

### 3.3 Links that arrive before the app is ready

The commonest real bug isn't the cold/warm split, it's **timing**: the link arrives while onboarding, a login screen, a forced-update screen, or a splash animation is showing. LaunchLab cheats by skipping onboarding. A commercial app instead keeps a **pending route**:

*What does the router do with a link it can't show yet?*

```mermaid
stateDiagram-v2
  [*] --> Received: link parsed to Route
  Received --> Showing: UI ready and logged in
  Received --> Pending: onboarding / login / splash
  Pending --> Showing: root swapped to main UI
  Pending --> Dropped: user cancels login
  Showing --> [*]
  Dropped --> [*]
```

The router stores the route, finishes whatever gate is in front (5.4 covers the root swap), and then replays it. This is the same idea as LaunchLab's `RootRouter`, with one extra stored property.

---

## 4. Why commercial apps link through an `m.*` domain

Open the share sheet in many shopping, travel, video, or news apps and the copied link is often `https://m.brand.com/...` rather than `https://www.brand.com/...`. Some use another dedicated host instead (`link.brand.com`, `app.brand.com`, `go.brand.com`, or a short-link domain). The `m.` prefix is the most common because it usually **already existed** as the mobile website. The reasons stack up:

*Which constraints push a company toward a separate link domain?*

```mermaid
mindmap
  root((Why m.* for links))
    Fallback
      Same URL renders mobile web
      Works without the app
      Works on Android too
    iOS rules
      Same-domain taps stay in Safari
      AASA is per exact host
      No redirects on the AASA URL
      User opt-out is remembered per domain
    Ownership
      www owned by marketing CMS
      m owned by mobile team
      Independent deploys and CDN rules
    Control
      Precise path rules
      Smart banner and store redirect
      Attribution and deferred links
    Search and desktop
      www stays canonical for SEO
      Desktop users never see app pages
```

### 4.1 A good fallback when the app isn't installed

A Universal Link that the device doesn't claim simply loads in the browser. So the link must point at a page that **works on a phone** and ideally mirrors the in-app screen. A mobile site (`m.*`) is exactly that: same product page, same order page, laid out for a small screen, often with an "Open in app" banner and an App Store button. The desktop site (`www.*`) is a poor fallback on a phone, and a link to it shared into a chat is a poor experience for whoever opens it.

The same URL also works on Android, where App Links use an analogous file (`/.well-known/assetlinks.json`) on the same host. One `m.*` host can serve both files, so one shared link works on iOS, Android, and the web.

### 4.2 iOS keeps same-domain taps in Safari

This is the most practical reason, and the least known. Apple's rule: if the user is **already on a web page of domain X** in Safari and taps a Universal Link **to the same domain X**, iOS assumes they want to stay on the web and opens it in Safari, not the app. A link to a **different** domain opens the app.

*What happens when a web page links into the app?*

```mermaid
flowchart TB
  S["User browsing<br/>www.example.com in Safari"] --> T1["Taps www.example.com/item/123"]
  S --> T2["Taps m.example.com/item/123"]
  T1 --> R1["Same domain:<br/>stays in Safari"]
  T2 --> R2["Different domain:<br/>opens the app"]
```

So if your marketing site lives on `www` and your app links live on `m`, every "Open in app" button and product link on `www` reliably opens the app. If both lived on `www`, those buttons would quietly keep the user on the website. A separate host turns "which links should open the app?" into a deliberate decision.

### 4.3 The AASA file must be served correctly, and `www` often can't

The main website is frequently the hardest place to host an AASA file:

| Constraint | Typical problem on `www` | Why `m.*` (or `link.*`) helps |
|---|---|---|
| Must be at `/.well-known/apple-app-site-association` with no redirect | Root domain redirects to `www`, `www` redirects to a locale path (`/en-us/`), or HTTP→HTTPS chains | Dedicated host has no redirects |
| Must return JSON, publicly, over HTTPS | Bot protection, geo-blocking, cookie walls, or login interstitials in front of the site; Apple's CDN gets an HTML challenge page instead of JSON | Simple config, allow-list Apple's fetcher |
| Owned by someone who can deploy it | `www` belongs to a marketing CMS (Content Management System), an agency, or a hosting vendor | Owned and deployed by the mobile/platform team |
| Path rules must match the app's screens | The web URL structure is designed for SEO and changes with redesigns | URL structure designed for the app's routes and kept stable |

### 4.4 Precise and safe path control

On `www`, many paths must **never** open the app: checkout flows, help center, careers, legal pages, password reset, payment callbacks. Each one needs an exclusion in the AASA, and a forgotten exclusion breaks a web flow on every iPhone with the app installed. On a host built for links, **every** path is meant to open the app, so the AASA can be a broad `"/*"` and the fallback pages can be built to match.

### 4.5 A user's "Open in Safari" choice is remembered per domain

When a Universal Link opens the app, iOS shows a small breadcrumb (the domain name) in the status bar. Tapping it, or long-pressing a link and choosing to open it in the browser, tells iOS that the user prefers the web for that domain, and iOS remembers it. From then on links to that domain open in Safari until the user reverses it (by long-pressing a link and choosing "Open in app", or through a smart app banner). Splitting domains limits the damage: a user who wanted to read the help center on the web doesn't accidentally turn off all your product links.

### 4.6 Smart routing, store redirect, and deferred deep links

Because the mobile team controls the `m.*` server, it can do things the desktop site wouldn't:

- Detect the UA (User Agent) and show an "Open in app" page, or redirect to the App Store when the app clearly isn't installed.
- Record the click (campaign, referrer, item) so that after install the first launch can fetch "where was this user going?" and route there: a **deferred deep link**. This replaces third-party services like Firebase Dynamic Links, which Google shut down in August 2025, and is the same thing branded link SDKs (Branch, AppsFlyer OneLink, Adjust) sell.
- Measure link performance independently of the website's analytics.

Note the limit: a Universal Link that opens the app **never reaches the server**. Any click tracking for opens has to happen in the app (log the incoming URL), or by wrapping links in a redirecting tracker URL, which itself must be a domain the app doesn't claim, or the redirect breaks the Universal Link.

### 4.7 Keep `www` clean for search and desktop

SEO (Search Engine Optimization) teams want one canonical URL per page, usually on `www`, with `m.*` pages pointing to it via `<link rel="canonical">`. Keeping app links on `m.*` keeps app-specific parameters (`?src=share&uid=...`) out of the canonical URLs, and desktop users who receive a link still land on a usable page (the `m.*` server can redirect desktop browsers to `www`).

### 4.8 Platform reality: some in-app browsers block Universal Links

Several large messaging and social apps (WeChat is the best-known example in China) don't hand Universal Links to iOS from their built-in browsers, so tapping a link inside the chat stays in the chat's web view. Companies that depend on sharing through those apps need a fallback page that tells the user to "open in Safari" or offers a copy-and-paste token (the "口令" pattern common in Chinese e-commerce), and the `m.*` mobile page is where that logic lives. That's one more reason the link target must be a real, phone-friendly page you control.

### 4.9 It isn't required

Nothing in iOS requires an `m.` prefix. Plenty of apps use Universal Links on their main domain successfully, especially responsive sites where `www` already works on phones. The `m.*` pattern is the result of the constraints above, not a rule. If you start fresh, choose by asking:

| Question | If yes |
|---|---|
| Does `www` redirect, sit behind bot protection, or belong to another team? | Use a separate host |
| Do pages on your website need to link into the app? | Use a separate host (4.2) |
| Do many `www` paths need to stay on the web? | Use a separate host, or maintain careful exclusions |
| Is the site responsive, owned by you, and simple? | Main domain is fine |

---

## 5. Testing and debugging

| Goal | How |
|---|---|
| Fire a custom scheme in the Simulator | `xcrun simctl openurl booted launchlab://lab` |
| Fire a Universal Link in the Simulator | `xcrun simctl openurl booted https://m.example.com/item/123` (needs the entitlement and a reachable AASA) |
| Check what Apple's CDN has cached | `curl -s https://app-site-association.cdn-apple.com/a/v1/m.example.com` |
| Check your own server's file | `curl -sI https://m.example.com/.well-known/apple-app-site-association` (expect `200`, JSON, no `30x`) |
| Bypass the CDN during development | `applinks:m.example.com?mode=developer` + Developer Mode on the device |
| Realistic tap | Paste the link into Notes or Messages and tap it. Typing it into Safari's address bar **does not** trigger a Universal Link |
| Inspect on device | Settings → Developer → Universal Links → Diagnostics (iOS 16+) |

Testing from Safari's address bar, or from a page on the same domain (4.2), are the two classic "Universal Links don't work" false alarms.

---

## Conclusions

- There are three kinds of deep link: **custom schemes** (simple, unverified, dead without the app), **Universal Links** (verified `https` URLs that fall back to the web), and **deferred deep links** (survive an App Store install).
- Universal Links are verified **per exact host** through an AASA file fetched via Apple's CDN, with **no redirects** allowed. Most "it doesn't work" bugs are here.
- In code there are **four** URL entry points with scenes (cold/warm × URL/user activity), plus push notifications, widgets, quick actions, and Spotlight. A notification tap is a deep link in everything but API: put a link in its payload and route it like any other. Normalize them to one URL, parse it into a `Route`, validate it, and let a router hold it until onboarding or login is done.
- Commercial apps link through `m.*` (or `link.*`, `app.*`) because: the mobile site is the natural fallback for users without the app, **same-domain taps stay in Safari**, the main site is often unable to serve a clean AASA, path control and user opt-outs are safer on a dedicated host, and the mobile team gets a server for store redirects, attribution, and deferred links.
- It's a pattern, not a requirement. A responsive, simple, self-owned main domain can carry Universal Links on its own.

---
← [5.3 — UIScene & SceneDelegate](03-scenes-and-scenedelegate.md) · Next → [5.4 — Window & Root VC](04-window-and-root-view-controller.md) · [Concept map](../03-concept-map.md)
