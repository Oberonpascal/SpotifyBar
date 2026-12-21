import Cocoa
import SwiftUI
import CryptoKit

let green = Color(red: 0.11, green: 0.73, blue: 0.33)

// Бегущая строка
final class Marquee: NSView {
    var text = "" { didSet { if text != oldValue { offset = 0; pause = 30; needsDisplay = true } } }
    private var offset: CGFloat = 0
    private var pause = 30
    private var attrs: [NSAttributedString.Key: Any] {
        [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.labelColor]
    }
    func tick() {
        let width = (text as NSString).size(withAttributes: attrs).width
        guard width > bounds.width else { return }
        if pause > 0 { pause -= 1; return }
        offset += 1                       // скорость: 1 пункт за кадр (~25 в секунду)
        if offset >= width + 30 { offset = 0; pause = 30 }
        needsDisplay = true
    }
    override func draw(_ rect: NSRect) {
        NSBezierPath(rect: bounds).addClip()   // не рисуем поверх обложки
        let s = text as NSString
        let width = s.size(withAttributes: attrs).width
        s.draw(at: NSPoint(x: -offset, y: 1), withAttributes: attrs)
        if width > bounds.width { s.draw(at: NSPoint(x: width + 30 - offset, y: 1), withAttributes: attrs) }
    }
}

final class Model: ObservableObject {
    @Published var name = "Spotify"
    @Published var artist = ""
    @Published var art: NSImage?
    @Published var playing = false
    @Published var shuffle = false
    @Published var loop = false
    @Published var liked = false
    @Published var volume = 50.0
    var trackID = ""
}

// Избранное через Spotify Web API (PKCE)
final class Web {
    let d = UserDefaults.standard
    let redirect = "http://127.0.0.1:8888/callback"
    var token = ""
    var expires = Date.distantPast

    func ask(_ text: String) -> String? {
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert()
        a.messageText = "Подключение Spotify"
        a.informativeText = text
        a.addButton(withTitle: "Я скопировал")
        a.addButton(withTitle: "Отмена")
        guard a.runModal() == .alertFirstButtonReturn else { return nil }
        return NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func b64(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    func login() {
        guard let id = ask("Скопируй Client ID своего приложения Spotify (см. README).") else { return }
        let verifier = b64(Data((0..<48).map { _ in UInt8.random(in: 0...255) }))
        var c = URLComponents(string: "https://accounts.spotify.com/authorize")!
        c.queryItems = ["client_id": id, "response_type": "code", "redirect_uri": redirect,
                        "code_challenge_method": "S256",
                        "code_challenge": b64(Data(SHA256.hash(data: Data(verifier.utf8)))),
                        "scope": "user-library-read user-library-modify"]
            .map { URLQueryItem(name: $0.key, value: $0.value) }
        NSWorkspace.shared.open(c.url!)
        guard let back = ask("Разреши доступ в браузере. Страница не откроется, это нормально: скопируй весь адрес из адресной строки."),
              let code = URLComponents(string: back)?.queryItems?.first(where: { $0.name == "code" })?.value else { return }
        d.set(id, forKey: "clientID")
        fetchToken(["grant_type": "authorization_code", "code": code,
                    "redirect_uri": redirect, "code_verifier": verifier]) { _ in }
    }

    func fetchToken(_ params: [String: String], done: @escaping (Bool) -> Void) {
        var p = params
        p["client_id"] = d.string(forKey: "clientID") ?? ""
        var c = URLComponents()
        c.queryItems = p.map { URLQueryItem(name: $0.key, value: $0.value) }
        var r = URLRequest(url: URL(string: "https://accounts.spotify.com/api/token")!)
        r.httpMethod = "POST"
        r.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        r.httpBody = c.percentEncodedQuery?.data(using: .utf8)
        URLSession.shared.dataTask(with: r) { data, _, _ in
            let j = data.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any]
            DispatchQueue.main.async {
                guard let t = j?["access_token"] as? String else { done(false); return }
                self.token = t
                self.expires = Date().addingTimeInterval(3500)
                if let refresh = j?["refresh_token"] as? String { self.d.set(refresh, forKey: "refresh") }
                done(true)
            }
        }.resume()
    }

    func library(_ method: String, _ uri: String, done: @escaping (Int, Data?) -> Void) {
        guard let refresh = d.string(forKey: "refresh") else { return }
        if Date() > expires {
            fetchToken(["grant_type": "refresh_token", "refresh_token": refresh]) { ok in
                if ok { self.library(method, uri, done: done) }
            }
            return
        }
        let path = method == "GET" ? "library/contains" : "library"
        var r = URLRequest(url: URL(string: "https://api.spotify.com/v1/me/\(path)?uris=\(uri)")!)
        r.httpMethod = method
        r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        URLSession.shared.dataTask(with: r) { data, resp, _ in
            DispatchQueue.main.async { done((resp as? HTTPURLResponse)?.statusCode ?? 0, data) }
        }.resume()
    }
}

struct Card: View {
    @ObservedObject var s: Model
    let app: Player
    func icon(_ name: String, _ on: Bool = false, size: CGFloat = 15, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name).font(.system(size: size)).foregroundColor(on ? green : .white)
                .frame(width: 30, height: 30).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    var body: some View {
        VStack(spacing: 12) {
            Group {
                if let art = s.art { Image(nsImage: art).resizable() } else { Color.gray.opacity(0.3) }
            }.frame(width: 240, height: 240).cornerRadius(8)
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(s.name).font(.system(size: 15, weight: .bold)).foregroundColor(.white).lineLimit(1)
                    Text(s.artist).font(.system(size: 12)).foregroundColor(.gray).lineLimit(1)
                }
                Spacer()
                icon("eye.slash") { app.hideTrack() }.help("Скрыть: всегда пропускать")
                icon(s.liked ? "checkmark.circle.fill" : "plus.circle", s.liked, size: 19) { app.toggleLike() }
                    .help("Избранное")
            }
            HStack(spacing: 14) {
                icon("shuffle", s.shuffle) { app.command("set shuffling to \(!s.shuffle)") }
                icon("backward.end.fill") { app.command("previous track") }
                Button(action: { app.command("playpause") }) {
                    Image(systemName: s.playing ? "pause.fill" : "play.fill").font(.system(size: 18))
                        .foregroundColor(.black).frame(width: 40, height: 40).background(Circle().fill(Color.white))
                }.buttonStyle(.plain)
                icon("forward.end.fill") { app.command("next track") }
                icon("repeat.1", s.loop) { s.loop.toggle() }.help("Зациклить песню")
            }
            HStack {
                Image(systemName: "speaker.fill").foregroundColor(.gray)
                Slider(value: Binding(get: { s.volume }, set: { app.setVolume($0) }), in: 0...100).tint(green)
                Image(systemName: "speaker.wave.3.fill").foregroundColor(.gray)
            }
        }
        .padding(16).frame(width: 272)
        .background(Color(red: 0.07, green: 0.07, blue: 0.07))
        .environment(\.colorScheme, .dark)
    }
}

final class Player: NSObject, NSApplicationDelegate {
    let item = NSStatusBar.system.statusItem(withLength: 160)
    let cover = NSImageView()
    let marquee = Marquee()
    let popover = NSPopover()
    let state = Model()
    let web = Web()
    var artURL = ""
    var outside = 0

    func applicationDidFinishLaunching(_ note: Notification) {
        item.autosaveName = "SpotifyBar"
        let host = item.button!
        cover.frame = NSRect(x: 4, y: (host.bounds.height - 18) / 2, width: 18, height: 18)
        cover.imageScaling = .scaleProportionallyUpOrDown
        marquee.frame = NSRect(x: 28, y: (host.bounds.height - 17) / 2, width: 128, height: 17)
        host.addSubview(cover)
        host.addSubview(marquee)
        host.addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil))
        host.target = self
        host.action = #selector(clicked)
        host.sendAction(on: [.leftMouseUp, .rightMouseUp])

        popover.contentViewController = NSHostingController(rootView: Card(s: state, app: self))
        popover.appearance = NSAppearance(named: .darkAqua)

        every(1) { $0.update() }
        every(0.04) { $0.marquee.tick() }
        every(0.3) { $0.checkMouse() }
        update()
    }

    func every(_ seconds: TimeInterval, _ work: @escaping (Player) -> Void) {
        let t = Timer(timeInterval: seconds, repeats: true) { [weak self] _ in if let s = self { work(s) } }
        RunLoop.main.add(t, forMode: .common)
    }

    @objc(mouseEntered:) func mouseEntered(with event: NSEvent) { showCard() }

    func showCard() {
        guard !popover.isShown, let b = item.button else { return }
        outside = 0
        // Размер задаём до показа, иначе карточка растёт вверх за край экрана
        if let view = popover.contentViewController?.view {
            view.layoutSubtreeIfNeeded()
            popover.contentSize = view.fittingSize
        }
        popover.show(relativeTo: b.bounds, of: b, preferredEdge: b.isFlipped ? .maxY : .minY)
    }

    // Закрываем карточку, когда мышь ушла и с неё, и со строки
    func checkMouse() {
        guard popover.isShown else { return }
        let p = NSEvent.mouseLocation
        let frames = [popover.contentViewController?.view.window?.frame, item.button?.window?.frame]
        let inside = frames.compactMap { $0 }.contains { $0.insetBy(dx: -12, dy: -12).contains(p) }
        outside = inside || NSEvent.pressedMouseButtons != 0 ? 0 : outside + 1
        if outside >= 2 { popover.performClose(nil) }
    }

    @objc func clicked() {
        guard NSApp.currentEvent?.type == .rightMouseUp else { showCard(); return }
        popover.performClose(nil)
        let menu = NSMenu()
        for (title, sel) in [("Подключить избранное…", #selector(connect)),
                             ("Вернуть скрытые треки", #selector(unhide)),
                             ("Выйти", #selector(quit))] {
            menu.addItem(withTitle: title, action: sel, keyEquivalent: "").target = self
        }
        item.menu = menu
        item.button?.performClick(nil)
        item.menu = nil
    }

    @objc func connect() { web.login() }
    @objc func unhide() { UserDefaults.standard.removeObject(forKey: "hidden") }
    @objc func quit() { NSApp.terminate(nil) }

    var running: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: "com.spotify.client").isEmpty
    }

    @discardableResult
    func script(_ body: String) -> String? {
        guard running else { return nil }
        var error: NSDictionary?
        let r = NSAppleScript(source: "tell application \"Spotify\"\n\(body)\nend tell")?.executeAndReturnError(&error)
        return error == nil ? r?.stringValue : nil
    }

    func command(_ c: String) { script(c); update() }
    func setVolume(_ v: Double) { state.volume = v; script("set sound volume to \(Int(v))") }

    var hidden: [String] { UserDefaults.standard.stringArray(forKey: "hidden") ?? [] }

    func hideTrack() {
        guard !state.trackID.isEmpty else { return }
        UserDefaults.standard.set(hidden + [state.trackID], forKey: "hidden")
        command("next track")
    }

    func toggleLike() {
        guard web.d.string(forKey: "refresh") != nil else { web.login(); return }
        let id = state.trackID, like = !state.liked
        web.library(like ? "PUT" : "DELETE", id) { code, _ in
            if (200..<300).contains(code) && self.state.trackID == id { self.state.liked = like }
            else if code >= 300 { NSSound.beep() }
        }
    }

    func update() {
        let info = script("""
        if player state is stopped then return ""
        set t to current track
        set ending to (((duration of t) / 1000) - player position) < 1.5
        set f to linefeed
        return (player state as string) & f & (name of t) & f & (artist of t) & f & (artwork url of t) & f & (id of t) & f & (sound volume) & f & (shuffling) & f & ending
        """)
        item.isVisible = running && info != ""
        let p = info?.components(separatedBy: "\n") ?? []
        guard p.count >= 8 else { return }

        state.playing = p[0] == "playing"
        state.name = p[1]
        state.artist = p[2]
        state.volume = Double(p[5]) ?? state.volume
        state.shuffle = p[6] == "true"
        marquee.text = "\(p[1]) — \(p[2])"

        if p[4] != state.trackID {
            state.trackID = p[4]
            state.liked = false
            if hidden.contains(p[4]) { script("next track"); return }
            let id = p[4]
            web.library("GET", id) { _, data in
                let list = data.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [Bool]
                if self.state.trackID == id { self.state.liked = list?.first ?? false }
            }
        }
        if state.loop && state.playing && p[7] == "true" { script("set player position to 0") }
        loadCover(p[3])
    }

    func loadCover(_ address: String) {
        guard address != artURL else { return }
        artURL = address
        cover.image = nil
        state.art = nil
        guard let url = URL(string: address) else { return }
        URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            guard let data = data, let image = NSImage(data: data) else { return }
            DispatchQueue.main.async {
                guard self?.artURL == address else { return }
                self?.cover.image = image
                self?.state.art = image
            }
        }.resume()
    }
}

let app = NSApplication.shared
let delegate = Player()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
