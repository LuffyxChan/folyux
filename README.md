<p align="center"><img src="resources/logo.png" width="140" alt=""></p>
<h1 align="center">Folyux</h1>
<p align="center">A reader for books and manga on jailbroken Kindles, with a Kobo plugin in testing. Based on <a href="https://github.com/koreader/koreader">KOReader</a>.</p>

<p align="center"><img src="docs/hero.png" width="100%" alt="Three screens: Home, a manga page, and a book with a small dictionary card"></p>

[KOReader](https://github.com/koreader/koreader) is a great reader, and Folyux wouldn't exist without it. Folyux is a layer on top that makes it nicer to use every day: a simpler interface, quicker where you notice it, and manga plugins that work as one.

- **Speed first.** Two pages turn in 0.26 s, against 0.59 s in KOReader with the same plugins. Folyux also starts faster and opens manga faster.
- **Plugins that get along.** Rakuyomi, Comic Reader and LeadingMangaZoom are good on their own but clash when used together. Here they're built in and fixed to work with each other, with nothing to install or set up one by one.
- **An easier interface.** A home screen, your books, your manga, and the everyday controls one tap away. The plugins have the same look as the rest.
- **Still KOReader.** All its options and built-in plugins are there, on normal pages with a search.

It installs next to KOReader and doesn't change it. This is an unofficial build, not made or supported by the KOReader team, so please don't send them bugs you find here.

## Kindle or Kobo?

| | Kindle | Kobo (being tested) |
|---|---|---|
| **What you get** | The full Folyux app, next to KOReader | Only a plugin for the KOReader you already have |
| **Home, Books, settings search, statistics, highlight labels, PIN lock** | Yes | Yes |
| **Your own manga files (CBZ, CBR)** | Yes | Yes, opened with KOReader's own reader |
| **Manga extras:** online library, panel by panel, zoom across two pages | Built in | Not included |
| **Faster page turns and the small dictionary card** | Yes | No |
| **Updates** | In the app | In the app, but you update KOReader yourself |

The Kobo plugin has only run on a computer with a simulated Kobo screen so far, so expect rough edges. To try it, download `folyux-koreader-plugin.zip` from the newest test version on the [releases page](https://github.com/LuffyxChan/folyux/releases), where the steps are too, and tell me how it goes in [issue #1](../../issues/1). The rest of this page is about the Kindle version.

## New in 1.3.0

- **Read next.** Hold a book and put it on your list. The list gets its own row on Home. You can also put a book on hold without marking it finished. Home shows which series a book belongs to.
- **Reading goals and streaks.** Set minutes per day, see your longest streak, and find out when you'll finish the book at your pace. Tap a day in the calendar to see what you read.
- **A small dictionary card.** It opens next to the word and is only as big as it needs to be. "More" opens KOReader's full window.
- **Your own highlight labels.** Name them however you like, then filter your notes by label. Off until you switch it on in Settings > Notes and dictionary.
- **PIN lock.** Asked for when Folyux starts and after sleep. Off until you set one in Settings > Sleep, time and language. It keeps curious people out, but not someone who connects a cable.
- **Small updates.** From 1.2.2 on, an update usually downloads less than 1 MB, not all of Folyux again.

<table>
  <tr>
    <td width="50%" valign="top"><img src="docs/read-next.png" alt="Home with a row of books to read next"></td>
    <td width="50%" valign="top"><img src="docs/dictionary.png" alt="A small card with the meaning of a word"></td>
  </tr>
  <tr>
    <td><b>Read next.</b> Your own list, right on Home.</td>
    <td><b>Dictionary card.</b> The meaning, without leaving the page.</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><img src="docs/statistics.png" alt="Reading time, streak, the last seven days and the yearly goal"></td>
    <td width="50%" valign="top"><img src="docs/calendar.png" alt="A month with the days read marked"></td>
  </tr>
  <tr>
    <td><b>Your reading.</b> Today, your streak, and when you'll finish the book.</td>
    <td><b>Calendar.</b> Tap a day to see what you read.</td>
  </tr>
</table>

What changed in earlier versions is on the [releases page](../../releases).

## Speed

Folyux 1.0.0 against KOReader v2026.07.1 with the same three plugins, on a Paperwhite 12th generation:

| | KOReader + plugins | Folyux |
|---|---|---|
| Turn two pages | 0.59 s | **0.26 s** |
| Start | 2.2 s | **1.9 s** |
| Open a manga chapter | 1.3 s | **1.2 s** |
| Turn a page in manga | 0.22 s | 0.22 s |
| Turn a page in a book | 0.24 s | 0.24 s |
| Open a book | **2.2 s** | 2.4 s |

<details>
<summary>How this was measured</summary>

A script ran the same steps in both apps, three times each, with the same book and manga file. The table shows the middle value. Both used the default status bar, and reading statistics were off in both.

Folyux ran as it comes, with some extra features, such as news and the terminal, switched off. With all of them on, it starts in 2.0 s, opens a manga chapter in 1.5 s and a book in 2.6 s. Page turns stay the same.

Two pages turn faster because Folyux prepares the next two while you read. The manga plugins only load when you open a manga or the Manga tab.

The script is in [`tests/speed`](tests/speed).

</details>

## What Folyux adds

These come on top of what KOReader and the plugins already do.

**Read panel by panel.** Hold a panel to enlarge it, then tap for the next one, in reading order. Good for small text, though unusual page layouts can trip it up.

<table>
  <tr>
    <td width="50%" valign="top"><img src="docs/panel-page.png" alt="A manga page with three panels"></td>
    <td width="50%" valign="top"><img src="docs/panel.png" alt="One panel of that page, enlarged"></td>
  </tr>
  <tr>
    <td>The whole page</td>
    <td>The same page, one panel at a time</td>
  </tr>
</table>

**Zoom with two pages open.** Spread two fingers on a drawing that crosses both pages, then drag to look around.

<table>
  <tr>
    <td width="50%" valign="top"><img src="docs/two-pages.png" alt="A drawing across two pages"></td>
    <td width="50%" valign="top"><img src="docs/two-pages-zoomed.png" alt="The same drawing, zoomed in"></td>
  </tr>
  <tr>
    <td>Two pages, held sideways</td>
    <td>Zoomed in across both</td>
  </tr>
</table>

**Your library, the way you like it.** Covers or a list, with search and filters, sorted by title or by what you read last, or grouped by author or series.

<table>
  <tr>
    <td width="50%" valign="top"><img src="docs/books.png" alt="Books as covers"></td>
    <td width="50%" valign="top"><img src="docs/books-list.png" alt="Books as a list with progress"></td>
  </tr>
  <tr>
    <td>Books as covers</td>
    <td>Or as a list, with your progress</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><img src="docs/manga.png" alt="Manga library with new chapters"></td>
    <td width="50%" valign="top"><img src="docs/series.png" alt="Books grouped by author"></td>
  </tr>
  <tr>
    <td>Manga, with new chapters marked</td>
    <td>Grouped by author</td>
  </tr>
</table>

**Everything one tap away.** Tap the top for light, warmth, night mode and Wi-Fi. Tap the bottom for progress, contents, search and text settings.

<table>
  <tr>
    <td width="50%" valign="top"><img src="docs/night.png" alt="A book in night mode with the light controls open"></td>
    <td width="50%" valign="top"><img src="docs/reading-bar.png" alt="A book with the reading bar open"></td>
  </tr>
  <tr>
    <td>Night mode, with the controls open</td>
    <td>The reading bar in a book</td>
  </tr>
</table>

**Find a setting without digging.** Settings are sorted by what you want to do, with the everyday ones first and KOReader's other options one tap further. You can also just search for a word. Font, size and margins count for all your books, or for only one if you switch that on.

<table>
  <tr>
    <td width="50%" valign="top"><img src="docs/settings.png" alt="Settings, sorted by topic, with a search field"></td>
    <td width="50%" valign="top"><img src="docs/settings-text.png" alt="Buttons to change text size, spacing and margins"></td>
  </tr>
  <tr>
    <td>Settings by topic</td>
    <td>Text and page</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><img src="docs/manga-settings.png" alt="Settings for reading manga"></td>
    <td width="50%" valign="top"><img src="docs/settings-search.png" alt="Search results for the word font"></td>
  </tr>
  <tr>
    <td>Everything for manga in one place</td>
    <td>Or search for it</td>
  </tr>
</table>

**Make it yours.** Highlight and label what matters, send books from your phone, and pick how manga pages pair up.

<table>
  <tr>
    <td width="50%" valign="top"><img src="docs/highlights.png" alt="Highlighted sentences with a short menu"></td>
    <td width="50%" valign="top"><img src="docs/labels.png" alt="Highlights with labels"></td>
  </tr>
  <tr>
    <td>Hold a word to highlight, look up or search</td>
    <td>Highlights under your own labels</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><img src="docs/phone.png" alt="Page with a QR code for sending files from a phone"></td>
    <td width="50%" valign="top"><img src="docs/style.png" alt="Choosing a reading style"></td>
  </tr>
  <tr>
    <td>Scan the code and send books or manga over your home Wi-Fi. No cable or app needed.</td>
    <td>Single page, two pages from odd or even numbers, or a long strip. Remembered for each series.</td>
  </tr>
</table>

<details>
<summary><b>More pictures</b></summary>

<table>
  <tr>
    <td width="50%" valign="top"><img src="docs/home.png" alt="Home with the current book and recent titles"></td>
    <td width="50%" valign="top"><img src="docs/controls.png" alt="Light, warmth and quick buttons over Home"></td>
  </tr>
  <tr>
    <td>Home</td>
    <td>Quick controls on Home</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><img src="docs/manga-bar.png" alt="Reading bar in a manga"></td>
    <td width="50%" valign="top"><img src="docs/fonts.png" alt="List of fonts"></td>
  </tr>
  <tr>
    <td>The reading bar in a manga</td>
    <td>Choosing a font</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><img src="docs/lock.png" alt="Choosing a PIN"></td>
    <td width="50%" valign="top"><img src="docs/features.png" alt="List of extra features with switches"></td>
  </tr>
  <tr>
    <td>The PIN lock, off until you set one</td>
    <td>Extra features. What is off isn't loaded, so Folyux starts faster.</td>
  </tr>
</table>

</details>

Smaller things:

- Zoom, crop, contrast and direction carry over to the next chapter, so you set them once
- Folyux asks before it goes back a chapter, so a stray tap doesn't lose your place
- Home shows the book or manga you're reading, with one button to continue
- You can bring your streak along from another app

## Also in there

- An online library through [Rakuyomi](https://github.com/yuuki-kagura/rakuyomi), next to your own CBZ and CBR files
- Highlights and notes from all books on one page, with your own labels and export

The pictures are real Folyux screens at the resolution of a Paperwhite 12th generation, with a made-up library. Margins, line spacing and the status bar in the book are set a little differently from the defaults. The books are public-domain titles, and the dictionary entry is from Webster's of 1913. The manga series are invented. Covers and manga pages use public-domain art from [The Met's Open Access collection](https://www.metmuseum.org/about-the-met/policies-and-documents/open-access), listed in [`art.txt`](tests/library/art.txt). The QR code is only an example, so scanning it won't open anything.

## What you need

- A jailbroken Kindle on firmware 5.16.3 or newer
- [Scriptlet support](https://kindlemodding.org/kindle-dev/scriptlets.html), so that `.sh` files can be opened from the library
- KOReader on the same Kindle, because the installer uses its copy of `tar`
- About 300 MB of free space

So far it has only been used on a Paperwhite 12th generation with firmware 5.20.3. Other models may work, but nobody has tried.

## Install

1. **Download two files** from the [latest release](../../releases/latest): `folyux-install.tar` and `FolyuxReader.sh`. Don't open or unpack the `.tar` file.
2. **Connect the Kindle to your computer** with a USB cable and open it like a USB stick. On Windows that is This PC > Kindle > Internal Storage. You should see a folder called `documents`.
3. **Copy `folyux-install.tar` right there**, next to the `documents` folder and not inside any folder.
4. **Open the `documents` folder** and copy `FolyuxReader.sh` into it.

   It should now look like this:

   ```
   Kindle
   ├── documents
   │   └── FolyuxReader.sh
   ├── koreader
   └── folyux-install.tar
   ```

5. **Eject the Kindle**, unplug it, and close KOReader if it's open.
6. **Open Folyux** from the Kindle's library, like a book. The first start takes about half a minute longer. The `.tar` file disappears once it's installed.

Folyux and KOReader share temporary files, so only run one of them at a time.

### Add books and manga

Folyux makes two folders on the Kindle, next to `documents`:

- `Books` for books, such as EPUB, MOBI and PDF
- `Manga` for manga files, CBZ or CBR

Copy your files there over USB, or use **From phone** in Folyux. It comes without any books or manga. Online sources are run by other people and are up to you.

### Update or remove

From 1.2.0 on, Folyux updates over Wi-Fi: go to Settings > About and updates > Check for updates, tap Update, then close Folyux and open it again. Settings and downloads are kept.

Once a day, when Wi-Fi is on, Folyux also asks GitHub whether there is a new version and shows a small note on Home. It never installs anything by itself, and you can switch the daily check off on the same page. **Test versions**, also there, offers new versions early. It's off by default, because they can have mistakes.

From an older version, or without Wi-Fi, copy the new `folyux-install.tar` to the same place as in step 3 and open Folyux.

If you forget your PIN, connect the Kindle to a computer and make an empty file named `folyux-forgot-pin` next to the `documents` folder. The PIN is removed the next time Folyux starts or wakes up.

To remove Folyux, delete the `folyux` folder and `FolyuxReader.sh` in `documents`. Your `Books` and `Manga` folders stay.

## Credits

Folyux is mostly other people's work:

- [KOReader](https://github.com/koreader/koreader), AGPL-3.0
- [Rakuyomi](https://github.com/yuuki-kagura/rakuyomi), AGPL-3.0
- [Comic Reader](https://github.com/KORComic/comicreader.koplugin), AGPL-3.0
- [LeadingMangaZoom](https://github.com/Auri3l/leadingmangazoom.koplugin), GPL-3.0

Thanks to everyone who works on these. Please report bugs in Folyux here, not to them.

## Licence

[AGPL-3.0](LICENSE). The patches to LeadingMangaZoom are GPL-3.0, like the original.
