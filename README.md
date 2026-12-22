# Melobi

Play six traditional Vietnamese instruments by touching their photos, then build a little band and record your own loop. Made in Max for children aged 5 to 10, with an Android app as an optional touch controller.

*Hướng dẫn tiếng Việt ở cuối trang.*

![Đàn tranh](Melobi/photo.tranh.png)

## What you need
- **Max 9** (not Max 8): https://cycling74.com/downloads
- **sfizz 1.2.3**, a free sampler plugin: https://github.com/sfztools/sfizz-ui/releases/tag/1.2.3
  - Windows: `sfizz-1.2.3-win64.exe`. Mac: `sfizz-1.2.3-macos.pkg`. Keep **VST3** ticked.

## Set up
1. Download this project: green **Code** button > **Download ZIP**, then extract it.
2. Move the `Melobi` folder (the one with `Melobi.maxpat` inside) to exactly this place, or there will be no instrument sounds:

   | Computer | Folder |
   |---|---|
   | Windows | `C:\Users\Public\Melobi` |
   | Mac | `/Users/Shared/Melobi` |

3. **Mac only:** copy the six files in `presets_mac` over the ones in the `Melobi` folder.
4. Restart Max, open `Melobi.maxpat` and wait about 3 seconds.

Tested on Windows 11. The Mac setup has not been tested yet.

## How to play
| Instrument | Gesture |
|---|---|
| Đàn bầu | tap a circle to pluck, drag the rod to bend |
| Đàn tranh | tap a string, swipe for a glissando |
| Sáo trúc | hold a hole to blow, higher = louder |
| Đàn t'rưng | tap a tube, the middle is louder |
| Trống cơm | middle = deep, edge = bright |
| Cồng chiêng | tap = short, hold = ring, tap again = stop |

- **Band:** press **On** under the instruments you want, then **PLAY**.
- **Record:** press **Rec**, wait for the 4-3-2-1, then play for 2 bars. It loops as **Mine**.
- Tempo, key, scale, reverb and volume are along the top.

## Phone app (Android, optional)
1. Download `Melobi.apk` from **Releases** and install it.
2. Put the phone on the same Wi-Fi as the computer and open `Melobi.maxpat` in Max. If a firewall asks, allow Max on private networks.
3. Open the app. It looks for the computer by itself.

The phone is only the controller; Max makes the sound. Some school and public Wi-Fi blocks the connection.

## If something is wrong
- **Plain beeps:** sfizz works but can't find the recordings. Check the folder in step 2.
- **No sound:** check that sfizz is installed and the speaker button by `p mixer` is lit.
- **Clicking selects things instead of playing:** lock the patch with Ctrl+E (Cmd+E on Mac).

## How it works
`touch -> p touch_... -> step of the scale -> nc.sound -> sfizz -> p mixer -> speakers`

Touches and loops are stored as steps of the scale, not notes, so everything stays in tune when the key or scale changes. The patch uses only Max objects and abstractions (`nc.*`), with no scripts. The app and Max talk over OSC: port 7400 into Max, 7401 back.

## Known issues
- The last circle on the đàn bầu sometimes does not sound.
- Only the đàn tranh uses recordings of the real instrument. Cồng chiêng uses orchestral gongs, and the rest use similar instruments: psaltery (đàn bầu), alto recorder (sáo), balafon (t'rưng), congas (trống cơm).

## Credits
- **Samples:** Versilian Community Sample Library (CC0), https://github.com/sgossner/VCSL
- **Sampler:** sfizz (BSD-2-Clause), https://github.com/sfztools/sfizz
- **Photos** (cropped, some rotated, with playing zones drawn on):
  - Đàn tranh: ["Dantranh top02"](https://commons.wikimedia.org/wiki/File:Dantranh_top02.jpg), public domain
  - Sáo trúc: ["Vietnamese flute"](https://commons.wikimedia.org/wiki/File:Vietnamese_flute.JPG) by Violetbonmua, CC BY-SA 4.0
  - Đàn t'rưng: ["T Rung"](https://commons.wikimedia.org/wiki/File:T_Rung.png) by Binh Giang, public domain
  - Trống cơm: ["Trống cơm - 55cm"](https://commons.wikimedia.org/wiki/File:Tr%E1%BB%91ng_c%C6%A1m_-_55cm.jpg) by Trúc Đồng, CC BY-SA 4.0
  - Cồng chiêng: ["Bộ cồng chiêng"](https://commons.wikimedia.org/wiki/File:B%E1%BB%99_c%E1%BB%93ng_chi%C3%AAng.jpg) by Bùi Thụy Đào Nguyên, CC BY-SA 3.0
  - Đàn bầu: source to be added
- **Photos in the app's "Em có biết?" panel** (Wikimedia Commons, resized):
  - Đàn bầu: ["Musicians from Hanoi"](https://commons.wikimedia.org/wiki/File:Musicians_from_Hanoi.jpg) by Davidlohr Bueso, CC BY 2.0
  - Đàn tranh: ["Cach-choi-dan-tranh-150714"](https://commons.wikimedia.org/wiki/File:Cach-choi-dan-tranh-150714.jpg) by Duongdangninh, CC BY-SA 4.0
  - Sáo trúc: ["Vietnamese flute"](https://commons.wikimedia.org/wiki/File:Vietnamese_flute.JPG) by Violetbonmua, CC BY-SA 4.0
  - Đàn t'rưng: ["T'rung performance - Da Nang, Vietnam - DSC02193"](https://commons.wikimedia.org/wiki/File:T%27rung_performance_-_Da_Nang,_Vietnam_-_DSC02193.JPG) by Daderot, CC0
  - Cồng chiêng: ["Bộ cồng chiêng"](https://commons.wikimedia.org/wiki/File:B%E1%BB%99_c%E1%BB%93ng_chi%C3%AAng.jpg) by Bùi Thụy Đào Nguyên, CC BY-SA 3.0
  - Trống cơm: ["Trống cơm - 55cm"](https://commons.wikimedia.org/wiki/File:Tr%E1%BB%91ng_c%C6%A1m_-_55cm.jpg) by Trúc Đồng, CC BY-SA 4.0
- Built with help from Claude (Anthropic).

## Tiếng Việt
1. Cài **Max 9** và **sfizz 1.2.3** (link ở trên, giữ dấu tick VST3).
2. Bấm **Code > Download ZIP** rồi giải nén.
3. Chuyển thư mục `Melobi` vào đúng chỗ: Windows là `C:\Users\Public\Melobi`, Mac là `/Users/Shared/Melobi`. Để chỗ khác sẽ không có tiếng nhạc cụ.
4. Riêng Mac: chép 6 file trong `presets_mac` đè lên file cùng tên trong thư mục `Melobi`.
5. Mở lại Max, mở `Melobi.maxpat`, chờ khoảng 3 giây rồi bấm vào ảnh để chơi.
6. Điện thoại Android (không bắt buộc): tải `Melobi.apk` ở mục **Releases**, dùng cùng Wi-Fi với máy tính.
