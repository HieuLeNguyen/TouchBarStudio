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
    /// Thời điểm đọc `position` (đồng hồ máy). Có thì không cần đoán độ trễ của AppleScript.
    var sampledAt: Date? = nil
    var rate: Double = 1
    /// false khi chắc chắn không phải nhạc (YouTube báo thể loại khác Music, ví dụ video game).
    var isMusic: Bool? = nil
    var url: String? = nil
    /// Phụ đề YouTube mới nhận được khi đang tự căn lời.
    var cues: [(time: Double, text: String)] = []

    /// Định danh để nhớ nguồn nào bắt đầu phát lúc nào (tab đổi chỉ số thì vẫn nhận ra nhờ URL).
    var key: String {
        switch source {
        case let .chrome(id, _, _): "\(id)|\(url ?? "")"
        case .safari: "safari|\(url ?? "")"
        case .music: "music"
        case .spotify: "spotify"
        }
    }

    /// Điểm ưu tiên khi hai nguồn bắt đầu phát gần như cùng lúc: nhạc trước, video sau.
    var priority: Int {
        switch source {
        case .music, .spotify: return 3
        default:
            let u = url ?? ""
            if ["music.youtube.com", "open.spotify.com", "soundcloud.com", "zingmp3.vn", "nhaccuatui.com",
                "music.apple.com", "deezer.com", "tidal.com"].contains(where: { u.contains($0) }) { return 3 }
            return isMusic == true ? 2 : 1
        }
    }

    var label: String {
        let site = url.flatMap { URL(string: $0)?.host?.replacingOccurrences(of: "www.", with: "") } ?? source.label
        return "\(title) — \(site)"
    }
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

enum MediaCommand { case playPause, next, previous, restart, calibrateStart, calibrateStop }

enum MediaSources {
    /// Các trình duyệt dùng chung bộ lệnh AppleScript của Chrome.
    static let chromiumBrowsers = ["com.google.Chrome", "company.thebrowser.Browser", "com.brave.Browser", "com.microsoft.edgemac"]

    /// Chỉ chạy JS trên các trang nhạc/video này để khỏi làm chậm máy.
    static let musicSites = ["youtube.com", "soundcloud.com", "open.spotify.com", "zingmp3.vn", "nhaccuatui.com",
                             "music.apple.com", "deezer.com", "tidal.com", "mixcloud.com", "bandcamp.com", "nghe.vn",
                             "nhac.vn", "keeng.vn", "chiasenhac.vn", "audiomack.com", "jiosaavn.com"]

    // JS chỉ dùng dấu nháy đơn để nhét được vào chuỗi AppleScript.
    static let probeJS = """
    (function(){var ms=[].slice.call(document.querySelectorAll('video,audio'));\
    var m=ms.find(function(e){return e.duration>0&&!e.paused})||ms.find(function(e){return e.duration>0&&e.currentTime>0});\
    var _c=0,_d=0,_p=false,_r=1,h=location.hostname;\
    if(m){_c=m.currentTime;_d=m.duration;_p=!m.paused;_r=m.playbackRate}\
    else if(h.indexOf('open.spotify.com')>=0){\
    var pb=document.querySelector('[data-testid=playback-progressbar]');var inp=pb&&pb.querySelector('input');if(!inp||!(+inp.max))return '';\
    _d=(+inp.max)/1000;var rd=function(){var el=pb.querySelector('[style*=progress-bar-transform]');\
    var mm=el&&/progress-bar-transform:\\s*([\\d.]+)%/.exec(el.getAttribute('style'));return mm?parseFloat(mm[1])/100*_d:0};\
    var sp=window.__tbsSp;if(!sp||sp.pb!==pb){sp=window.__tbsSp={pb:pb,p:rd(),at:0};\
    sp.obs=new MutationObserver(function(){var v=rd();if(Math.abs(v-sp.p)>0.05){sp.p=v;sp.at=Date.now()}});\
    sp.obs.observe(pb,{attributes:true,subtree:true,attributeFilter:['style']})}\
    var lbl=(document.querySelector('[data-testid=control-button-playpause]')||{getAttribute:function(){return ''}}).getAttribute('aria-label')||'';\
    _p=/pause|t.m d.ng/i.test(lbl);var v0=rd();\
    if(_p){_c=sp.at?sp.p+(Date.now()-sp.at)/1000:v0;sp.last=_c}else{_c=(sp.last&&sp.last>v0&&sp.last-v0<1.5)?sp.last:v0}}\
    else if(h.indexOf('soundcloud.com')>=0){\
    var bar=document.querySelector('.playbackTimeline__progressBar');var wr=document.querySelector('.playbackTimeline__progressWrapper');\
    if(!bar||!wr)return '';var tt=(document.querySelector('.playbackTimeline__duration span[aria-hidden]')||{}).textContent||'';\
    _d=tt.split(':').map(Number).reduce(function(a,b){return a*60+b},0)||+wr.getAttribute('aria-valuemax');\
    var wm=/width:\\s*([\\d.]+)%/.exec(bar.getAttribute('style')||'');_c=wm?parseFloat(wm[1])/100*_d:+wr.getAttribute('aria-valuenow');\
    _p=!!document.querySelector('.playControl.playing')}\
    if(!_d)return '';var md=navigator.mediaSession&&navigator.mediaSession.metadata;var art='';\
    var _t=md&&md.title||'',_a=md&&md.artist||'';\
    if(!_t){try{var vh=window.innerHeight;var bar0=[].slice.call(document.querySelectorAll('body *')).find(function(e){\
    var cs=getComputedStyle(e);if(cs.position!=='fixed'&&cs.position!=='sticky')return false;var rc=e.getBoundingClientRect();\
    return rc.bottom>=vh-2&&rc.height<140&&rc.width>600});\
    if(bar0){var tx=[].slice.call(bar0.querySelectorAll('*')).filter(function(e){return e.children.length===0&&e.offsetParent}).map(function(e){return e.textContent.trim()})\
    .filter(function(x){return x.length>1&&!/^\\d+:\\d\\d$/.test(x)&&!/kbps|lossless|^(hq|sq)$/i.test(x)});_t=tx[0]||'';_a=tx[1]||''}}catch(err){}}\
    if(!_t)_t=document.title.replace(/\\s*[-|]\\s*(NhacCuaTui|Zing MP3|YouTube|SoundCloud|Spotify|Bandcamp|Mixcloud)[^-|]*$/i,'');\
    if(md&&md.artwork&&md.artwork.length)art=md.artwork[md.artwork.length-1].src;var nx='';\
    try{var q=document.querySelector('ytmusic-player-queue-item[selected]');\
    if(q&&q.nextElementSibling){var e=q.nextElementSibling.querySelector('.song-title');if(e)nx=e.textContent}\
    if(!nx){var p=document.querySelector('ytd-playlist-panel-video-renderer[selected]');\
    if(p&&p.nextElementSibling){var e2=p.nextElementSibling.querySelector('#video-title');if(e2)nx=e2.textContent}}\
    if(!nx){var a=document.querySelector('.ytp-autonav-endscreen-upnext-title');if(a)nx=a.textContent}\
    if(!nx){var c=document.querySelector('#secondary yt-lockup-view-model h3, #secondary ytd-compact-video-renderer #video-title');if(c)nx=c.textContent}\
    }catch(err){}\
    var ch=null;try{var cur=document.querySelector('.ytp-chapter-title-content');var ct=cur?cur.textContent.trim():'';\
    var st=[],names=[],seen={};[].slice.call(document.querySelectorAll('ytd-macro-markers-list-item-renderer')).forEach(function(it){\
    var tm=it.querySelector('#time');var h=it.querySelector('h4');if(!tm)return;\
    var p=tm.textContent.trim().split(':').map(Number);var s=p.reduce(function(a,b){return a*60+b},0);\
    if(!isNaN(s)&&!seen[s]){seen[s]=1;st.push(s)}if(h)names.push(h.textContent.trim())});\
    st.sort(function(a,b){return a-b});\
    if(names.length&&names.indexOf(ct)<0)ct='';if(/^(in this video|trong video n.y)$/i.test(ct))ct='';\
    var segs=[].slice.call(document.querySelectorAll('.ytp-chapters-container .ytp-chapter-hover-container'));\
    if(segs.length>1){var ws=segs.map(function(s){return s.getBoundingClientRect().width});var tot=ws.reduce(function(a,b){return a+b},0);var acc=0;\
    var marks=st;st=ws.map(function(w){var s=acc/tot*_d;acc+=w;\
    var best=marks.reduce(function(b,mk){return Math.abs(mk-s)<Math.abs(b-s)?mk:b},-999);return Math.abs(best-s)<3?best:s})}\
    if(ct&&st.length>1){var i=st.length-1;while(i>0&&st[i]>_c+0.5)i--;ch={s:st[i],e:i+1<st.length?st[i+1]:_d,t:ct}}}catch(err){}\
    var g='';try{var mf=document.querySelector('#microformat script, ytd-player-microformat-renderer script');\
    if(mf){var j=JSON.parse(mf.textContent);if(j&&j.name&&document.title.indexOf(j.name)>=0)g=j.genre||''}}catch(err){}\
    var cq=window.__tbsCues?window.__tbsCues.splice(0):null;\
    return JSON.stringify({cq:cq,t:_t,a:_a,art:art,c:_c,d:_d,p:_p,n:(nx||'').trim(),u:location.href,ch:ch,g:g,ts:Date.now(),r:_r})})()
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

    private struct Probe: Decodable {
        /// Chương đang phát của video tổng hợp: giây bắt đầu, giây kết thúc, tên chương.
        struct Chapter: Decodable { let s: Double; let e: Double; let t: String }
        let t: String; let a: String; let art: String; let c: Double; let d: Double; let p: Bool; let n: String; let u: String
        let ts: Double?; let r: Double?; let g: String?
        /// Câu phụ đề mới (giây trong video, chữ) khi đang tự căn lời.
        let cq: [[CueField]]?
        let ch: Chapter?
    }

    /// Phần tử của một câu phụ đề: số (giây) hoặc chữ.
    enum CueField: Decodable {
        case num(Double), text(String)
        init(from d: Decoder) throws {
            let c = try d.singleValueContainer()
            if let v = try? c.decode(Double.self) { self = .num(v) } else { self = .text(try c.decode(String.self)) }
        }
    }

    private static func parseBrowser(_ raw: String?, source: (Int, Int) -> MediaSource) -> [MediaSnapshot] {
        guard let raw, !raw.isEmpty else { return [] }
        return raw.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: "\t", maxSplits: 2).map(String.init)
            guard parts.count == 3, let w = Int(parts[0]), let t = Int(parts[1]),
                  let probe = try? JSONDecoder().decode(Probe.self, from: Data(parts[2].utf8)),
                  probe.d.isFinite else { return nil }
            var (title, artist) = TitleCleaner.clean(title: probe.t, artist: probe.a, url: probe.u)
            var duration = probe.d, position = probe.c
            // Video tổng hợp có chương: coi mỗi chương là một bài, vị trí tính từ đầu chương
            if let ch = probe.ch, ch.e - ch.s >= 60, ch.e - ch.s <= 15 * 60 {
                let parsed = TitleCleaner.clean(title: ch.t, artist: "", url: probe.u)
                title = parsed.title
                artist = parsed.artist
                duration = ch.e - ch.s
                position = probe.c - ch.s
            }
            var art = URL(string: probe.art)
            if art == nil || probe.art.isEmpty, let vid = TitleCleaner.youtubeID(probe.u) {
                art = URL(string: "https://i.ytimg.com/vi/\(vid)/mqdefault.jpg")
            }
            let next = probe.n.isEmpty ? nil : TitleCleaner.clean(title: probe.n, artist: "", url: "").title
            return MediaSnapshot(title: title, artist: artist, duration: duration, position: position,
                                 isPlaying: probe.p, artworkURL: art, nextTitle: next, source: source(w, t),
                                 sampledAt: probe.ts.map { Date(timeIntervalSince1970: $0 / 1000) },
                                 rate: probe.r ?? 1,
                                 isMusic: isMusic(genre: probe.g, url: probe.u), url: probe.u,
                                 cues: (probe.cq ?? []).compactMap { f in
                                     guard f.count == 2, case let .num(t) = f[0], case let .text(x) = f[1] else { return nil }
                                     return (t - (probe.ch?.s ?? 0), x)
                                 })
        }
    }

    /// YouTube ghi thể loại video trong khối microformat (cập nhật cả khi chuyển video trong trang).
    private static func isMusic(genre: String?, url: String) -> Bool? {
        if url.contains("music.youtube.com") { return true }
        guard url.contains("youtube.com"), let genre, !genre.isEmpty else { return nil }
        return genre == "Music"
    }

    /// Đọc nhanh đúng một tab đang phát (không quét cả trình duyệt) để bắt kịp khi tua.
    static func pollOne(_ source: MediaSource) -> MediaSnapshot? {
        switch source {
        case let .chrome(id, w, t):
            let r = Script.run("tell application id \"\(id)\" to execute tab \(t) of window \(w) javascript \(Script.quote(probeJS))", timeout: 1.5)
            return parseBrowser(r.map { "\(w)\t\(t)\t\($0)" }) { .chrome(bundleID: id, window: $0, tab: $1) }.first
        case let .safari(w, t):
            let r = Script.run("tell application id \"com.apple.Safari\" to do JavaScript \(Script.quote(probeJS)) in tab \(t) of window \(w)", timeout: 1.5)
            return parseBrowser(r.map { "\(w)\t\(t)\t\($0)" }) { .safari(window: $0, tab: $1) }.first
        case .music: return pollMusic()
        case .spotify: return pollSpotify()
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
        case .calibrateStart, .calibrateStop: "get player state"
        }
    }

    private static func js(_ cmd: MediaCommand) -> String {
        let find = "var ms=[].slice.call(document.querySelectorAll('video,audio'));var m=ms.find(function(e){return e.duration>0&&!e.paused})||ms.find(function(e){return e.duration>0});"
        switch cmd {
        case .playPause:
            // Spotify web, SoundCloud không có thẻ audio trong trang: bấm nút của trang
            return "(function(){\(find)if(m){m.paused?m.play():m.pause();return}"
                + "var b=document.querySelector('[data-testid=control-button-playpause], .playControl');if(b)b.click()})()"
        case .restart:
            return "(function(){\(find)if(m){m.currentTime=0}})()"
        case .calibrateStart:
            // Bật phụ đề YouTube nhưng làm trong suốt (nếu người dùng vốn tắt phụ đề), ghi lại lúc từng câu hiện
            return "(function(){var v=document.querySelector('video');var b=document.querySelector('.ytp-subtitles-button');"
                + "if(!v||!b||b.getAttribute('aria-disabled')==='true')return 'nocc';"
                + "var was=b.getAttribute('aria-pressed')==='true';window.__tbsCal={was:was};"
                + "if(!was&&!document.getElementById('tbs-hide-cc')){var st=document.createElement('style');st.id='tbs-hide-cc';"
                + "st.textContent='.ytp-caption-window-container{opacity:0 !important}';document.head.appendChild(st)}"
                + "if(!was)b.click();window.__tbsCues=[];var last='';if(window.__tbsCalObs)window.__tbsCalObs.disconnect();"
                + "window.__tbsCalObs=new MutationObserver(function(){var t=[].slice.call(document.querySelectorAll('.ytp-caption-segment'))"
                + ".map(function(e){return e.textContent}).join(' ').trim();if(t&&t!==last){last=t;window.__tbsCues.push([v.currentTime,t])}});"
                + "window.__tbsCalObs.observe(document.querySelector('#movie_player'),{subtree:true,childList:true,characterData:true});return 'ok'})()"
        case .calibrateStop:
            // Trả phụ đề về đúng như trước khi căn
            return "(function(){var c=window.__tbsCal;if(!c)return;var b=document.querySelector('.ytp-subtitles-button');"
                + "if(b&&!c.was&&b.getAttribute('aria-pressed')==='true')b.click();var st=document.getElementById('tbs-hide-cc');if(st)st.remove();"
                + "if(window.__tbsCalObs)window.__tbsCalObs.disconnect();window.__tbsCal=null;window.__tbsCues=null})()"
        case .next:
            return "(function(){var b=document.querySelector('.ytp-next-button, ytmusic-player-bar .next-button, [data-testid=control-button-skip-forward], .skipControl__next');if(b){b.click();return}\(find)if(m){m.currentTime=m.duration}})()"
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
                + "var b=[].slice.call(document.querySelectorAll('ytmusic-player-bar .previous-button, [data-testid=control-button-skip-back], .skipControl__previous')).find(function(e){return e.offsetParent!==null});"
                // Bấm một lần; 0,7 giây sau tên bài vẫn y nguyên (trang chỉ tua về đầu) thì bấm thêm lần nữa
                + "var md0=(navigator.mediaSession&&navigator.mediaSession.metadata||{}).title;"
                + "if(b){b.click();setTimeout(function(){var md1=(navigator.mediaSession&&navigator.mediaSession.metadata||{}).title;if(md1===md0)b.click()},700);return}"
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
        // Chỉ xoá ngoặc có từ rác đứng riêng (\b: "SlimV" không bị coi là "MV"),
        // và giữ lại ngoặc nói rõ là bản remix/mashup… để còn chọn đúng loại lời
        let noise = #"\s*[\(\[【](?![^\)\]】]*(remix|mashup|sped|slowed|nightcore))[^\)\]】]*\b(official|mv|m/v|lyrics?|video|audio|visualizer|live|4k|hd|karaoke|vietsub|engsub|prod|mp3|flac|lossless|\d+\s?kbps)\b[^\)\]】]*[\)\]】]"#
        title = title.replacingOccurrences(of: noise, with: "", options: [.regularExpression, .caseInsensitive])
        // Tên kiểu Việt "SƠN TÙNG M-TP | CHÚNG TA CỦA HIỆN TẠI | OFFICIAL MUSIC VIDEO":
        // bỏ phần rác, phần trùng tên kênh là ca sĩ, phần còn lại là tên bài
        if title.contains("|") || title.contains("｜") {
            let junk = #"(?i)^(official|mv|m/v|music video|lyrics?( video)?|audio|visualizer|4k|hd|live|vietsub|engsub|karaoke|#.*)\b.*$"#
            let parts = title.components(separatedBy: CharacterSet(charactersIn: "|｜"))
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty && $0.range(of: junk, options: .regularExpression) == nil }
            let channel = rawArtist.replacingOccurrences(of: "Official", with: "", options: .caseInsensitive)
                .replacingOccurrences(of: " - Topic", with: "").trimmingCharacters(in: .whitespaces)
            if parts.count >= 2, let ai = parts.firstIndex(where: { Match.artist(channel, $0) }) {
                var rest = parts; let a = rest.remove(at: ai)
                return tidy(rest[0], a)
            }
            title = parts.first ?? title
        }
        // Chỉ bỏ đoạn "ft. Ca sĩ" tới dấu gạch/ngoặc kế tiếp ("Đen ft. MIN - Bài Này Chill Phết" → "Đen - Bài Này Chill Phết")
        title = title.replacingOccurrences(of: #"\s*\b(ft\.?|feat\.?|featuring)\s+[^-–(\[|]*"#, with: " ", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)

        if let jp = jpStyle(title) { return tidy(jp.title, jp.artist.isEmpty ? rawArtist : jp.artist) }
        // Kiểu K-pop: "BTS (방탄소년단) 'Dynamite' Official MV" → tên bài nằm trong dấu nháy
        if let m = title.range(of: #"^(.+?)\s*['‘’“"](.+?)['’”"](\s|$)"#, options: .regularExpression),
           let q = title.range(of: #"['‘’“"](.+?)['’”"]"#, options: .regularExpression) {
            _ = m
            let inner = String(title[q]).dropFirst().dropLast()
            let before = String(title[..<q.lowerBound])
                .replacingOccurrences(of: #"\s*\([^)]*\)\s*"#, with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespaces)
            if !inner.isEmpty && !before.isEmpty {
                return tidy(String(inner), before)
            }
        }
        var artist = rawArtist.replacingOccurrences(of: " - Topic", with: "")
            .replacingOccurrences(of: "VEVO", with: "")
            .replacingOccurrences(of: "Official", with: "", options: .caseInsensitive)
            .trimmingCharacters(in: .whitespaces)

        // YouTube và SoundCloud hay đặt tên "Ca sĩ - Tên bài"
        let isYouTubeVideo = url.contains("youtube.com/watch") || url.contains("soundcloud.com")
        if let r = title.range(of: " - ") ?? title.range(of: " – ") {
            let left = String(title[..<r.lowerBound])
            // Tách khi là video YouTube, hoặc phần trước dấu gạch chính là tên ca sĩ
            // ("Bruno Mars - I Just Might" từ YouTube Music/Shorts)
            let right = String(title[r.upperBound...])
            let leftIsArtist = !artist.isEmpty && Match.artist(artist, left)
            // Video Việt hay đặt "TÊN BÀI - CA SĨ": nếu tên kênh nằm ở vế phải thì vế trái là tên bài
            let rightIsArtist = !artist.isEmpty && Match.artist(artist, right)
            if rightIsArtist && !leftIsArtist {
                artist = right
                title = left
            } else if isYouTubeVideo || leftIsArtist {
                artist = left
                title = String(title[r.upperBound...])
            }
        }
        return tidy(title, artist)
    }

    /// Bỏ dấu ngoặc kép/ngoặc Nhật bao quanh tên ("“Faded”" → "Faded").
    private static func tidy(_ title: String, _ artist: String) -> (title: String, artist: String) {
        let quotes = CharacterSet(charactersIn: "\"'“”‘’「」『』《》«» -–—|·:").union(.whitespaces)
        return (title.trimmingCharacters(in: quotes), artist.trimmingCharacters(in: quotes))
    }

    /// Tên kiểu J-pop/fan-sub: "Thần Tượng『Oshi no Ko』by YOASOBI「アイドル / Aidoru / Idol」".
    /// Lấy tên trong 「」 (chọn bản chữ Latin nếu có nhiều cách viết) và ca sĩ sau chữ "by".
    private static func jpStyle(_ title: String) -> (title: String, artist: String)? {
        guard let q = title.range(of: #"「([^」]+)」"#, options: .regularExpression) else { return nil }
        let inner = String(title[q]).dropFirst().dropLast()
        let alts = inner.components(separatedBy: "/").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let name = alts.last(where: { $0.unicodeScalars.allSatisfy { $0.isASCII } }) ?? alts.first ?? String(inner)
        var artist = ""
        if let by = title.range(of: #"(?i)\bby\s+([^「『(\[|]+)"#, options: .regularExpression) {
            artist = String(title[by]).replacingOccurrences(of: #"(?i)^by\s+"#, with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespaces)
        }
        return (name, artist)
    }

    static func youtubeID(_ url: String) -> String? {
        guard let comps = URLComponents(string: url), comps.host?.contains("youtube.com") == true else { return nil }
        return comps.queryItems?.first(where: { $0.name == "v" })?.value
    }
}
