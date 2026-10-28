import AppKit

/// Một lần đọc trạng thái phát nhạc từ một nguồn.
struct MediaSnapshot {
    var title: String
    var artist: String
    var duration: Double
    var position: Double
    var isPlaying: Bool
    var artworkURL: URL?
    var nextTitle: String?
    var source: MediaSource
}

enum MediaSource: Equatable {
    case chrome(bundleID: String, window: Int, tab: Int)
    case safari(window: Int, tab: Int)
    case music
    case spotify

    var label: String {
        switch self {
        case .chrome: "Trình duyệt"
        case .safari: "Safari"
        case .music: "Music"
        case .spotify: "Spotify"
        }
    }
}

enum MediaCommand { case playPause, next, previous, restart }

enum MediaSources {
    /// Các trình duyệt dùng chung bộ lệnh AppleScript của Chrome.
    static let chromiumBrowsers = ["com.google.Chrome", "company.thebrowser.Browser", "com.brave.Browser", "com.microsoft.edgemac"]

    /// Chỉ chạy JS trên các trang nhạc/video này để khỏi làm chậm máy.
    static let musicSites = ["youtube.com", "soundcloud.com", "open.spotify.com", "zingmp3.vn", "nhaccuatui.com",
                             "music.apple.com", "deezer.com", "tidal.com", "mixcloud.com", "bandcamp.com", "nghe.vn"]

    // JS chỉ dùng dấu nháy đơn để nhét được vào chuỗi AppleScript.
    static let probeJS = """
    (function(){var ms=[].slice.call(document.querySelectorAll('video,audio'));\
    var m=ms.find(function(e){return e.duration>0&&!e.paused})||ms.find(function(e){return e.duration>0&&e.currentTime>0});\
    if(!m)return '';var md=navigator.mediaSession&&navigator.mediaSession.metadata;var art='';\
    if(md&&md.artwork&&md.artwork.length)art=md.artwork[md.artwork.length-1].src;var nx='';\
    try{var q=document.querySelector('ytmusic-player-queue-item[selected]');\
    if(q&&q.nextElementSibling){var e=q.nextElementSibling.querySelector('.song-title');if(e)nx=e.textContent}\
    if(!nx){var p=document.querySelector('ytd-playlist-panel-video-renderer[selected]');\
    if(p&&p.nextElementSibling){var e2=p.nextElementSibling.querySelector('#video-title');if(e2)nx=e2.textContent}}\
    if(!nx){var a=document.querySelector('.ytp-autonav-endscreen-upnext-title');if(a)nx=a.textContent}\
    if(!nx){var c=document.querySelector('#secondary yt-lockup-view-model h3, #secondary ytd-compact-video-renderer #video-title');if(c)nx=c.textContent}\
    }catch(err){}\
    return JSON.stringify({t:(md&&md.title)||document.title,a:(md&&md.artist)||'',art:art,c:m.currentTime,d:m.duration,p:!m.paused,n:(nx||'').trim(),u:location.href})})()
    """

    static func isRunning(_ bundleID: String) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
    }

    /// Đọc tất cả nguồn, ưu tiên nguồn đang phát.
    static func poll() -> [MediaSnapshot] {
        var out: [MediaSnapshot] = []
        for id in chromiumBrowsers where isRunning(id) { out += pollChromium(id) }
        if isRunning("com.apple.Safari") { out += pollSafari() }
        if isRunning("com.apple.Music"), let s = pollMusic() { out.append(s) }
        if isRunning("com.spotify.client"), let s = pollSpotify() { out.append(s) }
        return out
    }

    // MARK: Trình duyệt

    private static var siteCondition: String {
        musicSites.map { "u contains \"\($0)\"" }.joined(separator: " or ")
    }

    private static func pollChromium(_ bundleID: String) -> [MediaSnapshot] {
        let src = """
        set out to ""
        tell application id "\(bundleID)"
          set wi to 0
          repeat with w in windows
            set wi to wi + 1
            set ti to 0
            repeat with t in tabs of w
              set ti to ti + 1
              set u to URL of t
              if \(siteCondition) then
                try
                  set r to execute t javascript \(Script.quote(probeJS))
                  if r is not missing value and r is not "" then set out to out & wi & "\t" & ti & "\t" & r & linefeed
                end try
              end if
            end repeat
          end repeat
        end tell
        return out
        """
        return parseBrowser(Script.run(src)) { .chrome(bundleID: bundleID, window: $0, tab: $1) }
    }

    private static func pollSafari() -> [MediaSnapshot] {
        let src = """
        set out to ""
        tell application id "com.apple.Safari"
          set wi to 0
          repeat with w in windows
            set wi to wi + 1
            set ti to 0
            repeat with t in tabs of w
              set ti to ti + 1
              set u to URL of t
              if u is missing value then set u to ""
              if \(siteCondition) then
                try
                  set r to do JavaScript \(Script.quote(probeJS)) in t
                  if r is not missing value and r is not "" then set out to out & wi & "\t" & ti & "\t" & r & linefeed
                end try
              end if
            end repeat
          end repeat
        end tell
        return out
        """
        return parseBrowser(Script.run(src)) { .safari(window: $0, tab: $1) }
    }

    private struct Probe: Decodable { let t: String; let a: String; let art: String; let c: Double; let d: Double; let p: Bool; let n: String; let u: String }

    private static func parseBrowser(_ raw: String?, source: (Int, Int) -> MediaSource) -> [MediaSnapshot] {
        guard let raw, !raw.isEmpty else { return [] }
        return raw.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: "\t", maxSplits: 2).map(String.init)
            guard parts.count == 3, let w = Int(parts[0]), let t = Int(parts[1]),
                  let probe = try? JSONDecoder().decode(Probe.self, from: Data(parts[2].utf8)),
                  probe.d.isFinite else { return nil }
            let (title, artist) = TitleCleaner.clean(title: probe.t, artist: probe.a, url: probe.u)
            var art = URL(string: probe.art)
            if art == nil || probe.art.isEmpty, let vid = TitleCleaner.youtubeID(probe.u) {
                art = URL(string: "https://i.ytimg.com/vi/\(vid)/mqdefault.jpg")
            }
            let next = probe.n.isEmpty ? nil : TitleCleaner.clean(title: probe.n, artist: "", url: "").title
            return MediaSnapshot(title: title, artist: artist, duration: probe.d, position: probe.c,
                                 isPlaying: probe.p, artworkURL: art, nextTitle: next, source: source(w, t))
        }
    }

    // MARK: Music và Spotify

    private static func pollMusic() -> MediaSnapshot? {
        let src = """
        tell application id "com.apple.Music"
          if player state is stopped then return ""
          set ct to current track
          set nx to ""
          try
            set nx to name of track ((index of ct) + 1) of current playlist
          end try
          return (player state as string) & tab & (name of ct) & tab & (artist of ct) & tab & (duration of ct) & tab & player position & tab & nx
        end tell
        """
        guard let r = Script.run(src), !r.isEmpty else { return nil }
        let f = r.components(separatedBy: "\t")
        guard f.count >= 6 else { return nil }
        return MediaSnapshot(title: f[1], artist: f[2], duration: num(f[3]), position: num(f[4]),
                             isPlaying: f[0] == "playing", artworkURL: nil,
                             nextTitle: f[5].isEmpty ? nil : f[5], source: .music)
    }

    private static func pollSpotify() -> MediaSnapshot? {
        let src = """
        tell application id "com.spotify.client"
          if player state is stopped then return ""
          set ct to current track
          return (player state as string) & tab & (name of ct) & tab & (artist of ct) & tab & (duration of ct) & tab & player position & tab & (artwork url of ct)
        end tell
        """
        guard let r = Script.run(src), !r.isEmpty else { return nil }
        let f = r.components(separatedBy: "\t")
        guard f.count >= 6 else { return nil }
        return MediaSnapshot(title: f[1], artist: f[2], duration: num(f[3]) / 1000, position: num(f[4]),
                             isPlaying: f[0] == "playing", artworkURL: URL(string: f[5]),
                             nextTitle: nil, source: .spotify)
    }

    /// AppleScript có thể in số theo định dạng vùng (dấu phẩy thập phân).
    private static func num(_ s: String) -> Double {
        Double(s.replacingOccurrences(of: ",", with: ".")) ?? 0
    }

    // MARK: Điều khiển

    static func send(_ cmd: MediaCommand, to source: MediaSource) {
        switch source {
        case let .chrome(id, w, t):
            Script.run("tell application id \"\(id)\" to execute tab \(t) of window \(w) javascript \(Script.quote(js(cmd)))")
        case let .safari(w, t):
            Script.run("tell application id \"com.apple.Safari\" to do JavaScript \(Script.quote(js(cmd))) in tab \(t) of window \(w)")
        case .music:
            Script.run("tell application id \"com.apple.Music\" to \(appCmd(cmd))")
        case .spotify:
            Script.run("tell application id \"com.spotify.client\" to \(appCmd(cmd))")
        }
    }

    private static func appCmd(_ cmd: MediaCommand) -> String {
        switch cmd {
        case .playPause: "playpause"
        case .next: "next track"
        case .previous: "previous track"
        case .restart: "set player position to 0"
        }
    }

    private static func js(_ cmd: MediaCommand) -> String {
        let find = "var ms=[].slice.call(document.querySelectorAll('video,audio'));var m=ms.find(function(e){return e.duration>0&&!e.paused})||ms.find(function(e){return e.duration>0});"
        switch cmd {
        case .playPause:
            return "(function(){\(find)if(m){m.paused?m.play():m.pause()}})()"
        case .restart:
            return "(function(){\(find)if(m){m.currentTime=0}})()"
        case .next:
            return "(function(){var b=document.querySelector('.ytp-next-button, ytmusic-player-bar .next-button, [data-testid=control-button-skip-forward]');if(b){b.click();return}\(find)if(m){m.currentTime=m.duration}})()"
        case .previous:
            // Nút "bài trước" chỉ hiện trong danh sách phát; video lẻ thì quay lại trang trước
            // JS từ AppleScript chạy ở vùng tách riêng nên không gọi được API player của YouTube.
            // YouTube: bấm thẳng bài trước trong danh sách phát bên phải; không có thì quay lại trang trước.
            // Trang khác: nút "bài trước" chỉ tua về đầu nếu đã phát quá ~3 giây, nên bấm 2 lần.
            return "(function(){\(find)"
                + "if(location.hostname==='www.youtube.com'){var all=[].slice.call(document.querySelectorAll('ytd-playlist-panel-video-renderer'));"
                + "var i=all.indexOf(document.querySelector('ytd-playlist-panel-video-renderer[selected]'));"
                + "var a=i>0&&(all[i-1].querySelector('a#wc-endpoint')||all[i-1].querySelector('a'));"
                + "if(a){a.click();return}history.back();return}"
                + "var b=[].slice.call(document.querySelectorAll('ytmusic-player-bar .previous-button, [data-testid=control-button-skip-back]')).find(function(e){return e.offsetParent!==null});"
                + "if(b){b.click();if(m&&m.currentTime>3){setTimeout(function(){b.click()},350)}return}"
                + "if(m){m.currentTime=0}})()"
        }
    }
}

/// Làm sạch tên video YouTube thành tên bài và ca sĩ để tìm lời.
enum TitleCleaner {
    static func clean(title rawTitle: String, artist rawArtist: String, url: String) -> (title: String, artist: String) {
        var title = rawTitle.replacingOccurrences(of: " - YouTube Music", with: "")
            .replacingOccurrences(of: " - YouTube", with: "")
        title = title.replacingOccurrences(of: #"^\(\d+\)\s*"#, with: "", options: .regularExpression)
        let noise = #"\s*[\(\[【][^\)\]】]*(official|mv|m/v|lyric|video|audio|visualizer|live|4k|hd|karaoke|vietsub|engsub|prod)[^\)\]】]*[\)\]】]"#
        title = title.replacingOccurrences(of: noise, with: "", options: [.regularExpression, .caseInsensitive])
        title = title.replacingOccurrences(of: #"\s*(\||｜|#).*$"#, with: "", options: .regularExpression)
        title = title.replacingOccurrences(of: #"\s*(ft\.|feat\.).*$"#, with: "", options: [.regularExpression, .caseInsensitive])

        var artist = rawArtist.replacingOccurrences(of: " - Topic", with: "")
            .replacingOccurrences(of: "VEVO", with: "")
            .replacingOccurrences(of: "Official", with: "", options: .caseInsensitive)
            .trimmingCharacters(in: .whitespaces)

        // "Ca sĩ - Tên bài" là kiểu tên video phổ biến nhất
        let isYouTubeVideo = url.contains("youtube.com/watch")
        if let r = title.range(of: " - ") ?? title.range(of: " – ") {
            let left = String(title[..<r.lowerBound])
            // Tách khi là video YouTube, hoặc phần trước dấu gạch chính là tên ca sĩ
            // ("Bruno Mars - I Just Might" từ YouTube Music/Shorts)
            let leftIsArtist = !artist.isEmpty && left.range(of: artist, options: .caseInsensitive) != nil
            if isYouTubeVideo || leftIsArtist {
                artist = left
                title = String(title[r.upperBound...])
            }
        }
        return (title.trimmingCharacters(in: .whitespaces), artist)
    }

    static func youtubeID(_ url: String) -> String? {
        guard let comps = URLComponents(string: url), comps.host?.contains("youtube.com") == true else { return nil }
        return comps.queryItems?.first(where: { $0.name == "v" })?.value
    }
}
