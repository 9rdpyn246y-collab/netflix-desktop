// Netflix Desktop — une fenêtre dédiée pour regarder Netflix sur Mac.
// Construit avec AppKit + WebKit (le même moteur que Safari, qui gère la protection FairPlay de Netflix).
import Cocoa
import WebKit
import Security

let startURL = URL(string: "https://www.netflix.com/browse")!

let appName = "Netflix Desktop"

// Dépôt GitHub qui publie les mises à jour (clé NAUpdateRepo dans Info.plist, ex. "marc/netflix-desktop").
let updateRepo = (Bundle.main.object(forInfoDictionaryKey: "NAUpdateRepo") as? String) ?? ""
var currentVersion: String {
    (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "0"
}
/// Empreinte du commit (SHA) à partir duquel cette copie de l'app a été construite.
let buildSHA = (Bundle.main.object(forInfoDictionaryKey: "NABuildSHA") as? String) ?? ""
func short(_ sha: String) -> String { String(sha.prefix(7)) }

/// Vrai si la version a est plus récente que b ("1.10" > "1.9").
func isNewer(_ a: String, than b: String) -> Bool {
    let pa = a.split(separator: ".").map { Int($0) ?? 0 }
    let pb = b.split(separator: ".").map { Int($0) ?? 0 }
    for i in 0..<max(pa.count, pb.count) {
        let x = i < pa.count ? pa[i] : 0
        let y = i < pb.count ? pb[i] : 0
        if x != y { return x > y }
    }
    return false
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, WKNavigationDelegate, WKUIDelegate {
    var window: NSWindow!
    var webView: WKWebView!
    var floatingItem: NSMenuItem!
    /// Mode flottant : la fenêtre reste au-dessus de toutes les autres, en petit, sur tous les Bureaux.
    var isFloating = false
    /// Taille et position de la fenêtre avant le mode flottant (pour la remettre comme avant).
    var normalFrame: NSRect?
    /// Le mode flottant attend la fin de la sortie du plein écran.
    var floatAfterFullScreen = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()               // garde la connexion entre deux lancements
        config.mediaTypesRequiringUserActionForPlayback = []
        config.preferences.javaScriptCanOpenWindowsAutomatically = true
        if #available(macOS 12.3, *) {
            config.preferences.isElementFullscreenEnabled = true // bouton plein écran du lecteur
        }

        webView = WKWebView(frame: .zero, configuration: config)
        // Netflix vérifie le navigateur : on se présente comme Safari.
        webView.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.2 Safari/605.1.15"
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true

        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1280, height: 800),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable],
                          backing: .buffered, defer: false)
        window.title = ""
        window.titleVisibility = .hidden // pas de nom en haut de la fenêtre
        window.titlebarAppearsTransparent = true // barre noire, sans nom, qui sert à déplacer la fenêtre
        window.backgroundColor = .black
        window.appearance = NSAppearance(named: .darkAqua)   // barre sombre, boutons ronds bien visibles
        // Barre du haut plus haute (comme Musique, Notes…) : on l'attrape pour déplacer la fenêtre.
        let toolbar = NSToolbar(identifier: "NetflixDesktopToolbar")
        toolbar.displayMode = .iconOnly
        window.toolbar = toolbar
        if #available(macOS 11.0, *) { window.toolbarStyle = .unified }
        window.isMovableByWindowBackground = true
        window.minSize = NSSize(width: 640, height: 400)
        window.collectionBehavior = [.fullScreenPrimary]
        window.delegate = self // pour cacher la barre du haut en plein écran
        let container = NSView()
        container.wantsLayer = true
        container.layer?.backgroundColor = NSColor.black.cgColor
        webView.autoresizingMask = [.width, .height]
        container.addSubview(webView)
        window.contentView = container
        webView.frame = container.bounds
        window.center()
        window.setFrameAutosaveName("NetflixDesktopMainWindow") // se souvient de la taille et de la position
        window.makeKeyAndOrderFront(nil)

        // Intro « Marc APP » pendant que Netflix charge derrière.
        MarcIntro.play(in: container, appName: "\(appName)  ·  v\(currentVersion)")

        buildMenu()
        webView.load(URLRequest(url: startURL))
        NSApp.activate(ignoringOtherApps: true)

        // Vérifie discrètement les mises à jour au lancement (ne dit rien s'il n'y en a pas).
        DispatchQueue.main.asyncAfter(deadline: .now() + MarcIntro.duration + 1) { self.checkForUpdates(userInitiated: false) }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    // En quittant en mode flottant, on remet la grande fenêtre : c'est elle qu'on retrouve au prochain lancement.
    func applicationWillTerminate(_ notification: Notification) {
        if isFloating { setFloating(false) }
    }

    // MARK: - Mode flottant
    // Cmd + Maj + F (menu Fenêtre) : la fenêtre devient petite (16:9), se met dans un coin de l'écran
    // et reste au-dessus de toutes les autres apps, sur tous les Bureaux, même par-dessus une app en plein écran.
    // On peut la déplacer par sa barre du haut et la redimensionner. Même raccourci pour revenir à la normale.

    let floatingFrameKey = "NAFloatingFrame"

    @objc func toggleFloating() {
        if window.styleMask.contains(.fullScreen) {
            // Il faut d'abord sortir du plein écran ; le mode flottant s'active ensuite.
            floatAfterFullScreen = true
            window.toggleFullScreen(nil)
            return
        }
        setFloating(!isFloating)
    }

    /// Plein écran depuis le menu : quitte d'abord le mode flottant.
    @objc func toggleFullScreenFromMenu() {
        if isFloating { setFloating(false) }
        window.toggleFullScreen(nil)
    }

    func setFloating(_ on: Bool) {
        guard on != isFloating else { return }
        isFloating = on
        floatingItem?.state = on ? .on : .off
        if on {
            normalFrame = window.frame
            window.level = .floating
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            window.hidesOnDeactivate = false
            if #available(macOS 11.0, *) { window.toolbarStyle = .unifiedCompact } // barre du haut plus fine
            window.minSize = NSSize(width: 320, height: 200)
            window.contentAspectRatio = NSSize(width: 16, height: 9)
            window.setFrame(floatingFrame(), display: true, animate: true)
        } else {
            // On garde la place de la petite fenêtre pour la prochaine fois.
            UserDefaults.standard.set(NSStringFromRect(window.frame), forKey: floatingFrameKey)
            window.level = .normal
            window.collectionBehavior = [.fullScreenPrimary]
            window.contentResizeIncrements = NSSize(width: 1, height: 1) // annule le format 16:9 imposé
            if #available(macOS 11.0, *) { window.toolbarStyle = .unified }
            window.minSize = NSSize(width: 640, height: 400)
            if let f = normalFrame { window.setFrame(f, display: true, animate: true) }
            normalFrame = nil
        }
    }

    /// Petite fenêtre en bas à droite de l'écran (ou là où on l'avait laissée la dernière fois).
    func floatingFrame() -> NSRect {
        let screen = window.screen ?? NSScreen.main
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        if let saved = UserDefaults.standard.string(forKey: floatingFrameKey) {
            let f = NSRectFromString(saved)
            if f.width >= 320, NSScreen.screens.contains(where: { $0.visibleFrame.intersects(f) }) { return f }
        }
        let width: CGFloat = 480
        let titleBar = window.frame.height - window.contentLayoutRect.height
        let height = (width * 9 / 16 + titleBar).rounded()
        let margin: CGFloat = 20
        return NSRect(x: visible.maxX - width - margin, y: visible.minY + margin, width: width, height: height)
    }

    // MARK: - Plein écran : plus de barre du haut
    // En plein écran, la barre du haut (celle qui sert à déplacer la fenêtre) disparaît : Netflix prend tout l'écran.
    // Elle revient quand on sort du plein écran. Les boutons ronds et le menu restent accessibles en amenant
    // la souris tout en haut de l'écran, comme dans les autres apps du Mac.

    func windowWillEnterFullScreen(_ notification: Notification) {
        window.toolbar?.isVisible = false
        if isFloating { setFloating(false) }
    }

    func windowDidExitFullScreen(_ notification: Notification) {
        window.toolbar?.isVisible = true
        if floatAfterFullScreen {
            floatAfterFullScreen = false
            setFloating(true)
        }
    }

    func windowDidFailToEnterFullScreen(_ window: NSWindow) {
        window.toolbar?.isVisible = true
    }

    // Liens externes (aide, réseaux sociaux…) : ouverts dans le navigateur habituel.
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if let url = action.request.url, action.targetFrame?.isMainFrame ?? true,
           let host = url.host, !isNetflixHost(host), url.scheme?.hasPrefix("http") == true {
            NSWorkspace.shared.open(url)
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }

    // Liens "nouvelle fenêtre" : on reste dans la même fenêtre (ou navigateur si externe).
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = action.request.url {
            if let host = url.host, isNetflixHost(host) { webView.load(URLRequest(url: url)) }
            else { NSWorkspace.shared.open(url) }
        }
        return nil
    }

    // MARK: - Clé de chiffrement de WebKit (évite la demande de mot de passe du trousseau)
    // Sans ça, WebKit range sa clé dans le trousseau, et macOS redemande le mot de passe du Mac
    // à chaque nouvelle version de l'app. On fournit nous-mêmes une clé stable, gardée dans les réglages de l'app.

    func webCryptoMasterKey() -> Data {
        let key = "NAWebCryptoMasterKey"
        if let saved = UserDefaults.standard.data(forKey: key), saved.count == 16 { return saved }
        var bytes = [UInt8](repeating: 0, count: 16)
        if SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) != errSecSuccess {
            bytes = (0..<16).map { _ in UInt8.random(in: 0...255) }
        }
        let data = Data(bytes)
        UserDefaults.standard.set(data, forKey: key)
        return data
    }

    @objc(_webCryptoMasterKeyForWebView:)
    func _webCryptoMasterKey(for webView: WKWebView) -> NSData? {
        webCryptoMasterKey() as NSData
    }

    @objc(_webCryptoMasterKeyForWebView:completionHandler:)
    func _webCryptoMasterKey(for webView: WKWebView, completionHandler: @escaping (NSData?) -> Void) {
        completionHandler(webCryptoMasterKey() as NSData)
    }

    func isNetflixHost(_ host: String) -> Bool {
        let h = host.lowercased()
        return ["netflix.com", "nflxext.com", "nflximg.net", "nflxvideo.net", "nflxso.net"]
            .contains { h == $0 || h.hasSuffix("." + $0) }
    }

    @objc func goHome() { webView.load(URLRequest(url: startURL)) }
    @objc func goBack() { webView.goBack() }
    @objc func goForward() { webView.goForward() }
    @objc func reload() { webView.reload() }

    // MARK: - Mises à jour (via les « Releases » GitHub)

    @objc func checkForUpdatesManually() { checkForUpdates(userInitiated: true) }

    func showAlert(_ title: String, _ text: String) {
        let a = NSAlert()
        a.messageText = title
        a.informativeText = text
        a.runModal()
    }

    /// Lit une adresse de l'API GitHub et rend le JSON (ou nil).
    func githubJSON(_ path: String, _ done: @escaping ([String: Any]?) -> Void) {
        guard let url = URL(string: "https://api.github.com/repos/\(updateRepo)/\(path)") else { done(nil); return }
        var req = URLRequest(url: url)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.cachePolicy = .reloadIgnoringLocalCacheData
        URLSession.shared.dataTask(with: req) { data, response, _ in
            let ok = ((response as? HTTPURLResponse)?.statusCode ?? 0) == 200
            let json = ok ? data.flatMap { (try? JSONSerialization.jsonObject(with: $0)) as? [String: Any] } : nil
            DispatchQueue.main.async { done(json) }
        }.resume()
    }

    /// 1. Lit la dernière version publiée.  2. Récupère l'empreinte (SHA) de son commit.
    /// 3. La compare à l'empreinte gravée dans cette app : si la publiée est plus récente, on propose la mise à jour.
    func checkForUpdates(userInitiated: Bool) {
        guard updateRepo.contains("/") else {
            if userInitiated { showAlert("Mises à jour", "Je n'arrive pas à récupérer la version. Contactez l'administrateur.") }
            return
        }
        githubJSON("releases/latest") { release in
            guard let release = release, let tag = release["tag_name"] as? String else {
                if userInitiated { self.showAlert("Mises à jour", "Je n'arrive pas à récupérer la version. Contactez l'administrateur.") }
                return
            }
            let assets = (release["assets"] as? [[String: Any]]) ?? []
            let dmgLink = assets.first { (($0["name"] as? String) ?? "").hasSuffix(".dmg") }?["browser_download_url"] as? String
            let version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
            let notes = (release["body"] as? String) ?? ""

            self.githubJSON("commits/\(tag)") { commit in
                let latestSHA = (commit?["sha"] as? String) ?? ""
                let decide: (Bool) -> Void = { newer in
                    guard newer, let link = dmgLink, let dmgURL = URL(string: link) else {
                        if userInitiated {
                            let mine = buildSHA.isEmpty ? "" : " · empreinte \(short(buildSHA))"
                            self.showAlert("\(appName) est à jour", "Tu as la dernière version (\(currentVersion)\(mine)).")
                        }
                        return
                    }
                    self.offerUpdate(version: version, latestSHA: latestSHA, notes: notes, dmgURL: dmgURL)
                }
                if buildSHA.count >= 7, !latestSHA.isEmpty {
                    if latestSHA == buildSHA { decide(false); return }
                    // GitHub dit si le commit publié est « en avance » sur celui de l'app.
                    self.githubJSON("compare/\(buildSHA)...\(latestSHA)") { cmp in
                        if let status = cmp?["status"] as? String {
                            decide(status == "ahead" || status == "diverged")
                        } else {
                            decide(isNewer(version, than: currentVersion))
                        }
                    }
                } else {
                    // Copie construite à la main (sans empreinte) : on compare les numéros de version.
                    decide(isNewer(version, than: currentVersion))
                }
            }
        }
    }

    func offerUpdate(version: String, latestSHA: String, notes: String, dmgURL: URL) {
        let alert = NSAlert()
        alert.messageText = "Une mise à jour de \(appName) est disponible"
        var info = "Version \(currentVersion) → \(version)"
        if !buildSHA.isEmpty && !latestSHA.isEmpty { info += "\nEmpreinte \(short(buildSHA)) → \(short(latestSHA))" }
        if !notes.isEmpty { info += "\n\n" + String(notes.prefix(600)) }
        alert.informativeText = info
        alert.addButton(withTitle: "Mettre à jour")
        alert.addButton(withTitle: "Plus tard")
        if alert.runModal() == .alertFirstButtonReturn { downloadAndInstall(dmgURL) }
    }

    /// Télécharge le .dmg, puis un petit script remplace l'app une fois qu'elle est fermée et la relance.
    func downloadAndInstall(_ url: URL) {
        URLSession.shared.downloadTask(with: url) { tmp, _, _ in
            let fm = FileManager.default
            let dir = fm.temporaryDirectory.appendingPathComponent("NetflixDesktopUpdate-\(UUID().uuidString)")
            let dmgPath = dir.appendingPathComponent("update.dmg")
            do {
                guard let tmp = tmp else { throw URLError(.badServerResponse) }
                try fm.createDirectory(at: dir, withIntermediateDirectories: true)
                try fm.moveItem(at: tmp, to: dmgPath)
            } catch {
                DispatchQueue.main.async { self.showAlert("Échec de la mise à jour", "Le téléchargement a échoué. Réessaie plus tard.") }
                return
            }
            let appPath = Bundle.main.bundlePath
            let pid = ProcessInfo.processInfo.processIdentifier
            let script = """
            MNT="\(dir.path)/mnt"
            mkdir -p "$MNT"
            hdiutil attach "\(dmgPath.path)" -nobrowse -readonly -mountpoint "$MNT" >/dev/null || exit 1
            SRC="$(ls -d "$MNT"/*.app | head -1)"
            [ -d "$SRC" ] || { hdiutil detach "$MNT" -quiet; exit 1; }
            while kill -0 \(pid) 2>/dev/null; do sleep 0.3; done
            rm -rf "\(appPath)"
            ditto "$SRC" "\(appPath)"
            hdiutil detach "$MNT" -quiet || true
            xattr -dr com.apple.quarantine "\(appPath)" 2>/dev/null || true
            open "\(appPath)"
            rm -rf "\(dir.path)"
            """
            let scriptURL = dir.appendingPathComponent("install.sh")
            do { try script.write(to: scriptURL, atomically: true, encoding: .utf8) } catch { return }
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/bin/bash")
            p.arguments = [scriptURL.path]
            do { try p.run() } catch {
                DispatchQueue.main.async { self.showAlert("Échec de la mise à jour", "Impossible d'installer la mise à jour.") }
                return
            }
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }.resume()
    }

    func buildMenu() {
        let main = NSMenu()

        let appItem = NSMenuItem(); main.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "À propos de Netflix Desktop", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(withTitle: "Rechercher des mises à jour…", action: #selector(checkForUpdatesManually), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Masquer Netflix Desktop", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quitter Netflix Desktop", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu

        let editItem = NSMenuItem(); main.addItem(editItem)
        let edit = NSMenu(title: "Édition")
        edit.addItem(withTitle: "Couper", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copier", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Coller", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Tout sélectionner", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit

        let navItem = NSMenuItem(); main.addItem(navItem)
        let nav = NSMenu(title: "Navigation")
        nav.addItem(withTitle: "Accueil", action: #selector(goHome), keyEquivalent: "H").keyEquivalentModifierMask = [.command, .shift]
        nav.addItem(withTitle: "Précédent", action: #selector(goBack), keyEquivalent: "[")
        nav.addItem(withTitle: "Suivant", action: #selector(goForward), keyEquivalent: "]")
        nav.addItem(withTitle: "Recharger", action: #selector(reload), keyEquivalent: "r")
        navItem.submenu = nav

        let winItem = NSMenuItem(); main.addItem(winItem)
        let win = NSMenu(title: "Fenêtre")
        win.addItem(withTitle: "Plein écran", action: #selector(toggleFullScreenFromMenu), keyEquivalent: "f").keyEquivalentModifierMask = [.command, .control]
        floatingItem = win.addItem(withTitle: "Mode flottant (toujours au-dessus)", action: #selector(toggleFloating), keyEquivalent: "F")
        floatingItem.keyEquivalentModifierMask = [.command, .shift]
        floatingItem.state = isFloating ? .on : .off
        win.addItem(withTitle: "Réduire", action: #selector(NSWindow.miniaturize(_:)), keyEquivalent: "m")
        win.addItem(withTitle: "Fermer", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        winItem.submenu = win
        NSApp.windowsMenu = win

        NSApp.mainMenu = main
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
