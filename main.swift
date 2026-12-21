import Cocoa

final class Player: NSObject, NSApplicationDelegate {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let cover = NSImageView()
    let title = NSTextField(labelWithString: "")
    var playButton: NSButton!
    var stack: NSStackView!
    var artURL = ""

    func applicationDidFinishLaunching(_ note: Notification) {
        item.autosaveName = "SpotifyBar"   // запоминает позицию в баре

        cover.imageScaling = .scaleProportionallyUpOrDown
        cover.widthAnchor.constraint(equalToConstant: 18).isActive = true
        cover.heightAnchor.constraint(equalToConstant: 18).isActive = true

        title.font = .systemFont(ofSize: 12)
        title.lineBreakMode = .byTruncatingTail
        title.widthAnchor.constraint(equalToConstant: 110).isActive = true

        let prev = button("backward.fill", #selector(previous))
        playButton = button("play.fill", #selector(playPause))
        let next = button("forward.fill", #selector(nextTrack))

        stack = NSStackView(views: [cover, title, prev, playButton, next])
        stack.spacing = 6
        stack.edgeInsets = NSEdgeInsets(top: 0, left: 4, bottom: 0, right: 4)
        stack.translatesAutoresizingMaskIntoConstraints = false

        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "Открыть Spotify", action: #selector(openSpotify), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Выйти из плеера", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        menu.items[0].target = self
        ([stack, cover, title, prev, playButton, next] as [NSView]).forEach { $0.menu = menu }

        let host = item.button!
        host.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            stack.centerYAnchor.constraint(equalTo: host.centerYAnchor)
        ])
        item.length = stack.fittingSize.width

        update()
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.update() }
        RunLoop.main.add(timer, forMode: .common)
    }

    func button(_ symbol: String, _ action: Selector) -> NSButton {
        let b = NSButton(image: NSImage(systemSymbolName: symbol, accessibilityDescription: symbol)!,
                         target: self, action: action)
        b.isBordered = false
        return b
    }

    var spotifyRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: "com.spotify.client").isEmpty
    }

    @discardableResult
    func script(_ body: String) -> String? {
        guard spotifyRunning else { return nil }   // чтобы не запускать Spotify самим
        var error: NSDictionary?
        let result = NSAppleScript(source: "tell application \"Spotify\"\n\(body)\nend tell")?
            .executeAndReturnError(&error)
        return error == nil ? result?.stringValue : nil
    }

    func update() {
        let info = script("""
        if player state is stopped then return ""
        set t to current track
        return (player state as string) & linefeed & (name of t) & linefeed & (artist of t) & linefeed & (artwork url of t)
        """)
        let parts = info?.components(separatedBy: "\n") ?? []
        // Прячем, когда Spotify закрыт или ничего не выбрано
        item.isVisible = spotifyRunning && info != ""
        guard parts.count >= 4 else {
            title.stringValue = "Spotify"
            return
        }
        title.stringValue = "\(parts[1]) — \(parts[2])"
        item.button?.toolTip = title.stringValue
        let symbol = parts[0] == "playing" ? "pause.fill" : "play.fill"
        playButton.image = NSImage(systemSymbolName: symbol, accessibilityDescription: symbol)
        loadCover(parts[3])
    }

    func loadCover(_ address: String) {
        guard address != artURL else { return }
        artURL = address
        cover.image = nil
        guard let url = URL(string: address) else { return }
        URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            guard let data = data, let image = NSImage(data: data) else { return }
            DispatchQueue.main.async {
                if self?.artURL == address { self?.cover.image = image }
            }
        }.resume()
    }

    @objc func playPause() { script("playpause"); update() }
    @objc func nextTrack() { script("next track"); update() }
    @objc func previous() { script("previous track"); update() }
    @objc func openSpotify() { script("activate") }
}

let app = NSApplication.shared
let delegate = Player()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
