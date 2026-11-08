<p align="center"><img src="docs/brand/AppIcon-1024.png" width="160" alt="Icon Barlume"></p>

# Barlume

Biến Touch Bar của MacBook Pro thành một dải màn hình sống: lời bài hát chạy kiểu karaoke, đồng hồ,
dòng code đang gõ, bộ đếm tập trung, và linh vật pixel chạy mỗi khi Claude đang trả lời —
trên nền video, ảnh của bạn hoặc nền chủ đề vẽ bằng code.

![Lời bài hát chạy kiểu karaoke trên nền mưa rơi, đĩa than xoay, thanh đo âm theo nhạc](docs/images/demo-lyrics.gif)

## Tải về và cài đặt

**Cần**: MacBook Pro có Touch Bar (2018 trở về sau, Intel hoặc Apple M1/M2), macOS 14 trở lên.

1. Tải file `Barlume-x.y.dmg` mới nhất ở trang [Releases](../../releases/latest).
2. Mở file `.dmg`, kéo **Barlume** thả lên thư mục **Applications** theo mũi tên.
   Cạnh đó có **Install Guide.pdf**: hướng dẫn bằng hình, mỗi trang một bước.
   Đừng mở app ngay trong cửa sổ `.dmg`, vì macOS không nhớ quyền cấp cho app chạy từ ổ đĩa tạm.

   ![Cửa sổ .dmg: kéo Barlume sang Applications, bên dưới là file Install Guide.pdf](docs/images/dmg-install.png)

3. Đẩy ổ `.dmg` ra, mở app từ **Applications** hoặc Launchpad. macOS hỏi một lần vì app tải từ Internet: bấm **Mở**.
   <sub>Bản thử chưa công chứng (ký ad-hoc) sẽ bị chặn: vào **Cài đặt hệ thống → Quyền riêng tư & Bảo mật**,
   kéo xuống phần Bảo mật, bấm **Vẫn mở** (chỉ một lần).</sub>
4. Cửa sổ **Bắt đầu** hiện ra: bấm cho phép từng mục (xem bảng dưới), mục có dấu xanh là xong. Muốn xem bằng hình thì bấm
   **Xem hướng dẫn bằng hình** (Back / Next, phím ← →); mở lại ở menu đĩa → **Hướng dẫn cài đặt từng bước…**

   ![Hướng dẫn từng bước trong app: bước bật Ghi âm thanh hệ thống](docs/images/guide-window.png)

### Cấp quyền để Touch Bar nhận được nhạc, âm thanh, code

| Quyền | Để làm gì | Cách cấp |
|---|---|---|
| **Tự động hoá** (Apple Events) | Đọc bài đang phát trong Chrome, Safari, Arc, Brave, Edge, Spotify, Nhạc | Mở app nghe nhạc / trình duyệt, bấm **Cho phép** trong cửa sổ Bắt đầu; macOS hỏi một lần cho mỗi app. Bị từ chối thì bật lại ở **Cài đặt hệ thống → Quyền riêng tư & Bảo mật → Tự động hoá → Barlume**. |
| JavaScript từ Apple Events (trình duyệt) | Đọc trang nhạc như YouTube, Spotify web | Chrome / Arc / Brave / Edge: menu **View → Developer → Allow JavaScript from Apple Events**. Safari: **Cài đặt Safari → Nâng cao → Hiện tính năng cho nhà phát triển web**, rồi menu **Phát triển → Cho phép JavaScript từ Apple Events**. |
| **Ghi màn hình & âm thanh hệ thống** | Thanh đo âm, nền nhảy theo nhịp (chỉ đọc mức âm lượng, không ghi lại gì) | Bấm **Bật thanh đo âm** rồi **Cho phép**; hoặc bật Barlume ở **Quyền riêng tư & Bảo mật → Ghi màn hình & âm thanh hệ thống**. Không cấp thì cột chạy hiệu ứng mẫu. |
| **Trợ năng** (tuỳ chọn) | Chế độ Code: đọc dòng đang gõ trong VS Code, Cursor… | Bấm **Cấp quyền**, bật Barlume ở **Quyền riêng tư & Bảo mật → Trợ năng**. |

Đồng hồ, Tập trung, linh vật Claude, hiệu ứng cắm sạc không cần quyền gì.

**Cập nhật bản mới mà quyền "đã bật" vẫn không chạy?** Bản `.dmg` chưa ký Developer ID nên mỗi bản mới là một
chữ ký khác: vào **Trợ năng** (hoặc **Ghi màn hình & âm thanh hệ thống**), chọn Barlume, bấm **−** để xoá,
rồi cấp lại từ cửa sổ Bắt đầu.

Xong — mở nhạc trên YouTube, Spotify… là Touch Bar hiện lời.

## Tên gọi

**Barlume** là tiếng Ý, nghĩa là "ánh sáng le lói". Đọc lên có chữ *bar*, đúng một dải sáng nằm trên bàn phím.
Trước đây app tên **TouchBar Studio**. Phần bên trong giữ tên cũ để macOS không bắt cấp lại quyền và không mất dữ liệu:

| Thành phần | Giá trị |
|---|---|
| Tên hiển thị, file `.app`, file `.dmg` | `Barlume`, `Barlume.app`, `Barlume-x.y.dmg` |
| Bundle id | `com.nguyenvanhieu.TouchBarStudio` |
| Tên file thực thi (`pkill -x`), target Swift, thư mục mã | `TouchBarStudio` |
| Dữ liệu người dùng | `~/Library/Application Support/TouchBarStudio`, `~/Library/Caches/TouchBarStudio` |

Đổi bundle id thì macOS coi là app khác: phải cấp lại Tự động hoá, Trợ năng, Ghi âm thanh hệ thống và mất cài đặt.

## Logo

Một phiến Touch Bar phát sáng xanh ngọc chiếu lên ba thứ app hiện trên đó: dòng code `</>`, linh vật pixel và đồng hồ.
Là phương án **B2** trong 16 phương án ChatGPT vẽ cho 4 tên (Barlume, Glowline, Lumastrip, Lyra), sau đó vẽ lại riêng ở cỡ lớn.

- Ảnh gốc: `docs/brand/logo-source.png`; các lưới phương án: `docs/brand/chatgpt/`.
- `./Tools/make-icon.sh` cắt logo, đặt vào khuôn icon macOS (canvas 1024, thân bo góc 824, bóng đổ mềm) và xuất `Support/AppIcon.icns`
  (đủ cỡ 16–1024). `build.sh`, `release.sh` chép file này vào app; ảnh hướng dẫn và cửa sổ `.dmg` cũng dùng icon này.
- Thanh menu và nút trên Control Strip vẫn dùng SF Symbol `opticaldisc` cho gọn ở cỡ nhỏ.

## Điểm nổi bật

### 🎤 Lời bài hát karaoke, tự đồng bộ

- Tự nhận bài đang phát từ YouTube, YouTube Music, Spotify, SoundCloud, Zing MP3, NhacCuaTui, Apple Music…
  rồi tìm lời có mốc thời gian, tô màu chữ chạy theo giọng hát với mép chuyển mềm.
- **Tự căn lời theo phụ đề YouTube**: đo lời sớm/trễ và cả tốc độ (bản live, remix hát nhanh/chậm hơn).
- Lệch thì kéo ngang trên Touch Bar để chỉnh; app nhớ độ lệch riêng cho từng bài.
- Đĩa than xoay, thanh đo âm theo nhạc thật (Core Audio), báo trước bài tiếp theo.
- Nhiều tab cùng phát? App chọn đúng nguồn như "Đang phát" của macOS, video game/vlog bị bỏ qua.

Bài chưa có lời đồng bộ (bản remix, mashup…) thì thanh hiện tên bài · ca sĩ, chữ dài tự chạy ngang:

![Tên bài đang phát, không nền](docs/images/bar-title-plain.png)
![Bản remix đang phát trên nền Lụa tím](docs/images/bar-title-remix.png)

<sub>Lời trong ảnh minh hoạ là bài demo có sẵn trong app (`--demo`); hai ảnh tên bài chụp bằng
`--demo --demo-title "…" --demo-artist "…"`.</sub>

### 🤖 Linh vật chạy khi Claude đang nghĩ

Khi ứng dụng Claude hoặc Claude Code đang trả lời, một linh vật pixel chạy dọc Touch Bar kèm thời gian đã nghĩ,
xong thì nhảy mừng. 15 linh vật có sẵn — Mochi, khủng long mất mạng, mèo máy xanh, cánh cụt, vịt vàng, cá vàng,
bọ lỗi, mèo và chuột… — hoặc **làm linh vật từ ảnh của bạn** (app tự tách chủ thể rồi thu thành pixel 14×10).

![Linh vật chạy trên nền mưa khi Claude đang trả lời](docs/images/demo-claude.gif)

![Trang chọn linh vật](docs/images/settings-mascots.png)

### 🌌 Nền sống động cho từng chế độ

13 nền có sẵn: 6 video thiên nhiên/thành phố và **7 nền chủ đề vẽ bằng code**, thiết kế riêng cho dải 2170×60
và lặp liền mạch 12 giây (ảnh chụp khi đang phát nhạc):

| | |
|---|---|
| Ông già Noel | ![](docs/images/bar-santa.png) |
| Tuyết rơi trong đêm | ![](docs/images/bar-snow-night.png) |
| Giáng sinh | ![](docs/images/bar-christmas.png) |
| Halloween | ![](docs/images/bar-halloween.png) |
| Hoa anh đào | ![](docs/images/bar-sakura.png) |
| Pháo hoa Tết | ![](docs/images/bar-fireworks-tet.png) |
| Sóng biển | ![](docs/images/bar-waves.png) |
| Cực quang | ![](docs/images/bar-aurora.png) |
| Phố đêm | ![](docs/images/bar-neon-city.png) |

- **Mỗi chế độ một nền** (hoặc không nền): lời bài hát trên tuyết rơi, code trên cực quang, đồng hồ trên hoa anh đào…
  Chọn bằng bảng có ảnh thu nhỏ, thấy ngay nền trông thế nào.
- **Ảnh và video của bạn**: kéo khung trên ảnh gốc để chọn đúng phần hiện trên dải Touch Bar, phóng to tới 6 lần.
- **Băng chuyền ảnh**: các ảnh của bạn chạy nối đuôi nhau thành vòng liên tục (chạy bằng Core Animation nên mượt, không giật).

![Băng chuyền ảnh mẫu chạy sau lời bài hát](docs/images/demo-carousel.gif)

<sub>Băng chuyền minh hoạ dùng ảnh nhân vật do AI tạo, không phải ảnh thật (quay bằng `--demo-backgrounds <thư mục>`).</sub>

![Bảng chọn nền theo từng chế độ](docs/images/settings-backgrounds.png)

### 🔋 Hiệu ứng cắm sạc

Cắm sạc: vệt sáng quét qua, pin đầy dần tới mức thật, tia sét bật lên, dòng điện chạy từ phích cắm về pin.
Rút sạc: phích cắm trượt ra, hiện mức pin còn lại (vàng / đỏ khi yếu). Hiện vài giây rồi trả lại chế độ đang dùng,
kể cả khi đã ẩn thanh. Đọc nguồn điện qua IOKit, không cần cấp quyền; tắt / xem thử ở **Cài đặt → Hiệu ứng → Cắm sạc**.

![Touch Bar khi vừa cắm sạc](docs/images/charge-plug.png)
![Touch Bar khi vừa rút sạc](docs/images/charge-unplug.png)

### ✨ Và còn nữa

- **Sticker Studio**: chọn ảnh → tự tách chủ thể (Vision) → thêm viền, chữ → dán lên Touch Bar.
- **Code**: hiện đúng dòng đang gõ trong VS Code, Cursor và các trình soạn hỗ trợ Trợ năng, có tô màu cú pháp.
- **Tập trung & nghỉ**: Pomodoro ngay trên Touch Bar, chấm điểm độ hợp lý của lịch, thống kê hôm nay.
- **Đồng hồ** lớn với ngày tháng tiếng Việt và vạch giây.
- Hiệu ứng chuyển cảnh lật hộp / trượt / mờ, hạt sáng, nền ửng sáng theo nhịp trống, hoà vào viền kính Touch Bar.
- Vuốt ngang để đổi chế độ; chạm, chạm hai lần để điều khiển nhạc.
- Thứ gì bạn thêm vào (ảnh nền, sticker, linh vật từ ảnh, độ lệch lời) đều xoá được; ảnh xoá vào Thùng rác.
- Nhẹ máy: chữ dàn sẵn thành ảnh, ảnh nền chỉ giải mã đúng vùng cần, video vẽ thẳng qua IOSurface,
  mọi thứ dừng khi Touch Bar không hiện.
- Cửa sổ Cài đặt có hướng dẫn từng bước ở đầu mỗi trang và khung xem trước Touch Bar trực tiếp.

## Chạy

```bash
./build.sh run            # build và mở app
pkill -x TouchBarStudio; while pgrep -qx TouchBarStudio; do sleep 0.2; done; open -n build/Barlume.app --args --demo      # bài demo để xem hiệu ứng
pkill -x TouchBarStudio; while pgrep -qx TouchBarStudio; do sleep 0.2; done; open -n build/Barlume.app --args --demo --demo-title "Tên bài" --demo-artist "Ca sĩ"   # bài không lời: hiện tên bài
pkill -x TouchBarStudio; while pgrep -qx TouchBarStudio; do sleep 0.2; done; open -n build/Barlume.app --args --preview   # kèm cửa sổ xem trước
```

Phải tắt app và chờ nó thoát hẳn trước khi mở lại: nếu app cũ còn chạy, `open` chỉ đưa app lên chứ không nhận tham số mới. Chạy các lệnh này trong thư mục dự án.

App chạy trên thanh menu (icon đĩa). Touch Bar tự hiện lời khi có nhạc, tự trả lại khi dừng quá 30 giây.

## Nguồn nhạc

- Chrome, Arc, Brave, Edge, Safari: YouTube, YouTube Music, SoundCloud, Spotify web, Zing MP3, NhacCuaTui…
  Cần bật **View → Developer → Allow JavaScript from Apple Events** (Chrome) hoặc mục tương tự trong menu Develop (Safari).
- App Music và Spotify.

Spotify web và SoundCloud không có thẻ audio trong trang: app đọc thanh tiến trình của trang
(Spotify ghi lại đúng lúc thanh cập nhật nên vẫn lệch dưới 0,05 giây).

### Nhiều nguồn cùng phát

1. Nguồn ghim trong menu **Nguồn phát** luôn thắng.
2. Nguồn bắt đầu phát gần nhất thắng; nguồn đang hiện được giữ nếu không có nguồn nào mới bật.
3. Bật gần như cùng lúc thì ưu tiên app/trang nhạc → YouTube thể loại Music → video khác.
4. Video YouTube không thuộc thể loại Music (game, vlog…) bị bỏ qua.

Lời có mốc thời gian lấy từ [LRCLIB](https://lrclib.net). Bài không có lời đồng bộ thì hiện tên bài.

## Thao tác trên Touch Bar

| Vùng | Thao tác |
|---|---|
| Đĩa + lời (cả nửa trái) | Chạm: dừng/phát · Chạm 2 lần: bài tiếp · Vuốt sang phải: bài trước · Vuốt sang trái: chế độ kế tiếp (đổi trong **Cài đặt → Cử chỉ**) |
| Đo âm + thời gian | Kéo ngang: chỉnh lệch lời 0,5s mỗi bước (chỉ khi hiện lời) |
| Cả thanh, ở Đồng hồ / Code | Vuốt sang trái: chế độ kế tiếp · Vuốt sang phải: chế độ trước |
| `›` mép phải | Chạm rồi nhấc tay: trả lại Touch Bar mặc định (nút đĩa trên Control Strip để mở lại). Vuốt bắt đầu từ đây vẫn là vuốt đổi chế độ |

Mở lại thanh custom khi đang ở Touch Bar gốc: chạm **nút đĩa** trên Control Strip, bấm **⌃⌥T**, hoặc menu đĩa → **Hiện trên Touch Bar** → chọn chế độ. Mở tay thì thanh giữ nguyên kể cả khi không nghe nhạc hay gõ code.

## Cài đặt

Menu đĩa trên thanh menu → **Cài đặt…** (⌘,). Khung xem trước Touch Bar ghim ở đầu mọi trang.

- **Tổng quan / Thứ tự hiển thị**: bật tắt từng chế độ, xếp ưu tiên khi vừa nghe nhạc vừa gõ code, giữ đồng hồ khi rảnh.
- **Lời bài hát / Code / Đồng hồ**: chỉnh lệch lời, ẩn hiện đĩa, đo âm, bài tiếp theo, tự căn lời, vạch giây.
- **Nền**: 13 video có sẵn trong `Resources/Backgrounds` (6 từ Pexels, 7 nền chủ đề vẽ bằng `Tools/make-backgrounds.sh`) hoặc ảnh/video của bạn (chép vào `~/Library/Application Support/TouchBarStudio/Backgrounds`), chỉnh độ tối phủ.
- **Cử chỉ / Nguồn phát / Quyền truy cập**.
- **Linh vật Claude**: khi ứng dụng Claude hoặc Claude Code đang trả lời (nhận biết qua CPU, không cần quyền), Mochi chạy trên Touch Bar cùng thời gian đã nghĩ, xong thì nhảy mừng rồi trả lại chế độ trước.
- **Tập trung & nghỉ**: Pomodoro trên Touch Bar với các mẫu (Pomodoro, Làm sâu, 52/17, Nhịp 90 phút, Khởi động) hoặc tự đặt; biểu đồ một vòng, điểm hợp lý 0–100% kèm chẩn đoán (làm quá dài, nghỉ quá ít/nhiều, phiên quá ngắn dễ gián đoạn), nút tự tính; thống kê thực tế hôm nay (gián đoạn, bỏ qua nghỉ, tỉ lệ nghỉ). Chạm để bắt đầu / tạm dừng, chạm 2 lần để bỏ qua giai đoạn; menu đĩa → Tập trung.
- **Linh vật**: 15 linh vật pixel có sẵn hoặc làm từ ảnh của bạn (tự tách chủ thể, thu thành pixel 14×10).
- **Sticker Studio**: chọn ảnh → tự tách chủ thể (Vision) → viền + chữ → dán lên nền Touch Bar, kéo chọn vị trí.
- **Hiệu ứng**: kiểu chuyển cảnh (lật hộp / trượt / mờ), hạt sáng, nền theo nhịp trống.
- **Nền của bạn**: kéo khung trên ảnh gốc để chọn vùng hiện trên Touch Bar, phóng to tới 6 lần; nút xoá (vào Thùng rác); kiểu **băng chuyền ảnh** chạy các ảnh nối đuôi thành vòng, độ rộng tự chia theo số ảnh.

Vùng vẽ được của Touch Bar (MacBook Pro 13") là 2008×60 px = 1004×30 điểm; viền đen quanh thanh là viền kính phần cứng, nằm ngoài vùng hiển thị.

## Phát hành

```bash
./release.sh 0.2      # build universal (Apple Silicon + Intel), ký, đóng build/Barlume-0.2.dmg
                      # cửa sổ .dmg có ảnh nền + mũi tên kéo vào Applications (Tools/DMGLayout.swift, không cần Finder)
```

Có chứng chỉ **Developer ID Application** trong keychain thì script tự ký bằng nó (hardened runtime) và,
khi đặt `NOTARY_PROFILE` (tạo bằng `xcrun notarytool store-credentials`), gửi Apple công chứng: người dùng
mở được ngay, không phải bấm "Vẫn mở". Chưa có thì ký ad-hoc. Thanh đo âm theo nhạc thật cần macOS 14.2+.

## Kiểm thử

```
./Tests/run.sh
```

Chạy ~390 kiểm tra logic: đọc tên bài (Việt, Anh, K-pop, J-pop, Hoa ngữ, live, remix), so khớp lời, đọc LRC, lọc thể loại, căn lời theo phụ đề (mô phỏng MV, live chậm/nhanh, đoạn nói giữa bài, hát lại điệp khúc, phụ đề nhiễu, sai ngôn ngữ, tiếng Trung/Nhật/Hàn), chọn nguồn khi nhiều nơi phát, chọn chế độ, vuốt, nhận biết Claude, tô màu code, cắm / rút sạc.

## Cấu trúc

- `TouchBarPresenter` — chiếm Touch Bar bằng API riêng DFRFoundation.
- `MediaSources` — đọc bài đang phát qua AppleScript/JS, gửi lệnh điều khiển.
- `LyricsService` — tải và đọc file LRC.
- `NowPlaying` — trạng thái chung, nội suy vị trí phát cho chữ chạy mượt.
- `AudioMeter` — thanh đo âm từ Core Audio process tap + FFT.
- `LyricsBarView` — giao diện SwiftUI: đĩa than, lời lật hộp, đo âm, thời gian/bài tiếp.
- `Settings` — cấu hình người dùng (UserDefaults); `SettingsView` — cửa sổ cài đặt.
- `BackdropView` — nền ảnh/video cắt theo vùng chọn (`contentsRect`), video vẽ từng khung qua IOSurface; hạt sáng, nền theo nhịp, sticker.
- `LyricAligner` — căn lời theo phụ đề (độ lệch + tốc độ); `Rules` — chọn nguồn, chọn chế độ, vuốt.
- `ClaudeWatcher` / `ClaudeView` — nhận biết Claude đang trả lời, linh vật chạy; `Mascot` — bộ linh vật pixel.
- `FocusView` — Pomodoro; `Sticker` / `SubjectLift` — tách chủ thể, làm sticker; `LibraryPages` — các trang Thư viện.
- `PowerWatcher` / `ChargeView` — theo dõi cắm / rút sạc qua IOKit, hiệu ứng pin trên Touch Bar.
- `Tools/DMGLayout.swift` — vẽ ảnh nền cửa sổ `.dmg` và ghi `.DS_Store` (vị trí biểu tượng, cỡ cửa sổ) cho `release.sh`.
- `Tools/InstallGuide.swift` — vẽ các màn hình hướng dẫn (tiếng Anh) thành `Resources/Guide/step-NN.png` (cửa sổ `GuideView` trong app)
  và `Install Guide.pdf` trong `.dmg`. Sửa bước nào thì chạy lại: `swiftc -O -o .build/install-guide Tools/InstallGuide.swift && .build/install-guide Resources/Guide build/guide.pdf docs/images/bar-aurora.png`.
- `Tools/ThemeBackgrounds.swift` + `Tools/make-backgrounds.sh` — vẽ các nền chủ đề thành video lặp (cần ffmpeg).
