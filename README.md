# TouchBar Studio

Hiện lời bài hát kiểu karaoke trên Touch Bar (MacBook Pro M2 13").

## Chạy

```bash
./build.sh run            # build và mở app
pkill -x TouchBarStudio; sleep 1; open build/TouchBarStudio.app --args --demo      # bài demo để xem hiệu ứng
pkill -x TouchBarStudio; sleep 1; open build/TouchBarStudio.app --args --preview   # kèm cửa sổ xem trước
```

Phải tắt app trước (`pkill`): nếu app đang chạy, `open` chỉ đưa app lên chứ không nhận tham số mới.

App chạy trên thanh menu (icon đĩa). Touch Bar tự hiện lời khi có nhạc, tự trả lại khi dừng quá 30 giây.

## Nguồn nhạc

- Chrome, Arc, Brave, Edge, Safari: YouTube, YouTube Music, SoundCloud, Spotify web, Zing MP3, NhacCuaTui…
  Cần bật **View → Developer → Allow JavaScript from Apple Events** (Chrome) hoặc mục tương tự trong menu Develop (Safari).
- App Music và Spotify.

Lời có mốc thời gian lấy từ [LRCLIB](https://lrclib.net). Bài không có lời đồng bộ thì hiện tên bài.

## Thao tác trên Touch Bar

| Vùng | Thao tác |
|---|---|
| esc | Chạm gọn: phím esc thật (cần quyền Trợ năng) |
| esc + đĩa + lời (cả nửa trái) | Chạm: dừng/phát · Chạm 2 lần: bài tiếp · Vuốt sang phải: bài trước · Vuốt sang trái: bài tiếp |
| Đo âm + thời gian | Kéo ngang: chỉnh lệch lời 0,5s mỗi bước |
| `›` mép phải | Trả lại Touch Bar mặc định (nút đĩa trên Control Strip để mở lại) |

## Cấu trúc

- `TouchBarPresenter` — chiếm Touch Bar bằng API riêng DFRFoundation.
- `MediaSources` — đọc bài đang phát qua AppleScript/JS, gửi lệnh điều khiển.
- `LyricsService` — tải và đọc file LRC.
- `NowPlaying` — trạng thái chung, nội suy vị trí phát cho chữ chạy mượt.
- `AudioMeter` — thanh đo âm từ Core Audio process tap + FFT.
- `LyricsBarView` — giao diện SwiftUI: đĩa than, lời lật hộp, đo âm, thời gian/bài tiếp.
