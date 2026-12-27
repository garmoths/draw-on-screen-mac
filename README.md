# Draw on Screen for Mac

**DrawOnScreen** is a small native macOS app for drawing, writing and annotating on top of anything on your screen. It works with a mouse, a trackpad or a pressure-sensitive pen tablet such as XP-Pen. Handy for teaching, presentations, screen recordings and live demos.

Written in Swift (AppKit + SwiftUI) with no dependencies. It needs no Accessibility or Screen Recording permission.

> The app's interface is currently in Turkish. [Türkçe açıklama aşağıda.](#türkçe)

![Drawing tools](docs/drawing.png)

## Features

- Pen with pressure support, highlighter, line, arrow, rectangle, square, ellipse and text
- **Eraser** that removes only what you rub over, and a **smart eraser** that removes the whole object you touch
- **Disappearing pen** that fades out after a couple of seconds, for pointing things out
- **Whiteboard / blackboard** background
- Undo and redo for everything, including "clear all"
- 6 colors and 4 sizes, all editable
- **Mouse mode**: drawings stay visible while you use the apps underneath
- Movable toolbar that remembers where you left it
- Works over full-screen apps, on all Spaces and on multiple displays
- Every shortcut can be changed in Settings
- URL commands for Shortcuts, scripts and launchers

## Download

For Apple Silicon Macs (M1 or later) with macOS 13 or later:

1. Download the `.zip` from the [latest release](https://github.com/garmoths/draw-on-screen-mac/releases/latest) and unzip it.
2. Move `DrawOnScreen.app` to your Applications folder and open it.
3. The app is not notarized by Apple, so macOS blocks it the first time. Go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway**. You only do this once.

If you would rather not bypass that warning, build it yourself as described below.

## Build from source

Requires macOS 13 or later and the Xcode Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/garmoths/draw-on-screen-mac.git
cd draw-on-screen-mac
./build.sh
open build/DrawOnScreen.app
```

To keep it, move `build/DrawOnScreen.app` to your Applications folder.

## Default shortcuts

| Key | Action |
|---|---|
| ⌃⌥D | Turn on / off (anywhere) |
| ⌃⌥F | Mouse mode / drawing mode (anywhere) |
| ⌃⌥C | Clear all (anywhere) |
| P, H | Pen, highlighter |
| G | Disappearing pen |
| L, A | Line, arrow |
| R, K, O | Rectangle, square, ellipse |
| T | Text (Enter to finish, Shift+Enter for a new line) |
| E, S | Eraser, smart eraser |
| 1–6 | Colors |
| − / + | Size |
| Ctrl+Z or ⌘Z, Ctrl+Y | Undo, redo |
| B | Whiteboard, blackboard, off |
| Space | Mouse mode |
| Delete, Esc | Clear all, close |

Hold Shift for perfect circles, squares and 45° lines. Right-drag (usually the pen's side button) works as the smart eraser.

## URL commands

```bash
open -g "drawonscreen://toggle"
```

| URL | Action |
|---|---|
| `drawonscreen://toggle`, `on`, `off` | Toggle, turn on, turn off |
| `drawonscreen://fare` | Mouse mode / drawing mode |
| `drawonscreen://temizle` | Clear all |
| `drawonscreen://geri`, `ileri` | Undo, redo |
| `drawonscreen://tahta` | Whiteboard, blackboard, off |
| `drawonscreen://ayarlar` | Settings |
| `drawonscreen://arac/kalem` | Pick a tool: `kalem` pen, `fosforlu` highlighter, `kaybolan` disappearing pen, `cizgi` line, `ok` arrow, `dikdortgen` rectangle, `kare` square, `yuvarlak` ellipse, `metin` text, `silgi` eraser, `akilli-silgi` smart eraser |
| `drawonscreen://renk/1` … `6` | Color |
| `drawonscreen://kalinlik/1` … `4` | Size |

## Settings

![Settings](docs/settings.png)

## License

[MIT](LICENSE)

---

## Türkçe

**DrawOnScreen**, Mac'te ekranın üstüne yazı yazıp çizim yapmanı sağlayan küçük bir uygulama. Fareyle, trackpad'le ya da XP-Pen gibi basınca duyarlı bir grafik tabletle kullanılır. Ders anlatırken, sunum yaparken ve ekran kaydında işe yarar.

- Basınca duyarlı kalem, fosforlu kalem, çizgi, ok, dikdörtgen, kare, yuvarlak ve metin
- Silgi yalnızca geçtiğin yeri, akıllı silgi dokunduğun çizimin tamamını siler
- Kaybolan kalem birkaç saniyede silinir, beyaz / siyah tahta tek tuşla açılır
- Geri al / yinele, 6 renk, 4 kalınlık
- Fare modu: çizimler ekranda kalırken alttaki uygulamayı kullanırsın
- Araç çubuğu her yerinden tutulup taşınır, yerini hatırlar
- Kısayollar, renkler, boyutlar ve kalem hissi ayarlardan değiştirilir
- `drawonscreen://toggle` gibi URL'lerle açılıp kapanır

**Kurulum (M serisi Mac, macOS 13+):** [Son sürümden](https://github.com/garmoths/draw-on-screen-mac/releases/latest) `.zip` dosyasını indir, aç, uygulamayı Uygulamalar klasörüne taşı ve çalıştır. Apple onaylı olmadığı için macOS ilk açılışta engeller: **Sistem Ayarları → Gizlilik ve Güvenlik** bölümünde en alttan **Yine de Aç**'a bas. Bunu bir kez yaparsın. Sonra **⌃⌥D** ile açıp kapatırsın.

**Lisans:** [MIT](LICENSE). Kullanabilir, değiştirebilir ve paylaşabilirsin; lisans metnini koruman yeterli.
