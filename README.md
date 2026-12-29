<div align="center">

<picture><source media="(prefers-color-scheme: light)" srcset="docs/lockup-light.webp"><img src="docs/lockup-dark.webp" alt="The app icon, a black key with an orange AFKC sticker, and the words コーヒー, Away From Keyboard Club" width="264"></picture>

# ACK05 menubar

**A small macOS menu bar app for the XPPen ACK05 remote.**

**App** · [Set up the buttons](docs/SETUP.md) · [Stickers](docs/STICKERS.md) · [Gallery](docs/GALLERY.md) · [Your own client](docs/DEVICE.md)

![macOS 13 or later](https://img.shields.io/badge/macOS-13%2B-1c2021?logo=apple)
![Swift, no dependencies](https://img.shields.io/badge/Swift-no%20dependencies-e8420f?logo=swift&logoColor=white)
![No network access](https://img.shields.io/badge/network-none-1c2021)
[![MIT licence](https://img.shields.io/badge/licence-MIT-e8420f)](LICENSE)

</div>

<p><img src="docs/gallery/hero.webp" alt="The XPPen ACK05 remote in black with an orange AFKC badge, on a dark desk" width="100%"></p>

## What it does

- **One text file.** All buttons live in `buttons.json`. Save it and the app picks it up at once.
- **Dial modes.** Volume, zoom, anything you do in steps. The centre button switches between them.
- **Real key presses.** A shortcut stays down while you hold the button, so `space` works for panning.
- **Battery level.** The menu shows the charge. At 20% and below the icon turns orange.
- **Quiet.** Menu bar icon only, starts at login, no network access.

<p><img src="docs/menubar.webp" alt="The menu bar with the usual white icon and with the orange one at 20% battery or less, and the open menu with the charge in its corner" width="100%"></p>

## Install

You need macOS 13 or newer and the Xcode Command Line Tools (`xcode-select --install`).

1. **Pair the remote**<br>In System Settings → Bluetooth.
2. **Quit the XPPen program**<br>Remove it from System Settings → General → Login Items as well. Two programs cannot share one remote.
3. **Build and start the app**

   ```sh
   git clone https://github.com/gizmolet/ack05-menubar
   cd ack05-menubar
   ./install.sh
   ```

4. **Give the permissions**<br>A window shows what is still missing. Switch **ACK05 Remote** on under **Input Monitoring** (to hear the remote) and **Accessibility** (to press shortcuts for you), then press **Restart**. After that macOS asks about **Bluetooth** once. This one is optional: it only shows the battery level in the menu, the buttons work without it.

   <img src="docs/setup.webp" alt="Setup window with a check mark or a cross for each permission" width="100%">

5. **Start it at login**<br>Click the menu bar icon and tick **Launch at login**.

Next: [set up the buttons](docs/SETUP.md). The same page helps when something does not work.

<details>
<summary><b>For the lazy</b>: a prompt for your AI agent</summary>

```text
Set up my XPPen ACK05 remote with https://github.com/gizmolet/ack05-menubar

1. Read README.md, build.sh and install.sh first.
   Tell me in two sentences what they do.
2. Check that I have macOS 13 or newer and the Xcode Command Line Tools.
3. Ask me to pair the remote over Bluetooth, to quit the XPPen program
   and to remove it from Login Items.
4. Clone the repository and run ./install.sh
5. Wait while I switch ACK05 Remote on under Input Monitoring and
   Accessibility and press Restart. Do not try to do this for me.
6. Ask me what I use the remote for, then set the buttons in
   ~/Library/Application Support/ACK05Remote/buttons.json
   The folder examples has ready sets.
```

</details>

## More than an app

<p><a href="docs/GALLERY.md#concept-clear"><img src="docs/reveal.webp" alt="Six remotes from above: original, with stickers, concept black, concept aluminium, and two hidden behind big pixels under a button: click to reveal" width="100%"></a></p>

- **[Stickers](docs/STICKERS.md).** The keys come blank, so I made a set. It is ready to print, with a blank template.
- **[Gallery](docs/GALLERY.md).** The remotes I would like to buy, two of them hidden above. Renders, not photos.
- **[Your own client](docs/DEVICE.md).** The signals of the remote, and what to do in which order.

## Thanks and licence

The first table of signals came from [junosuarez/xppen-ack05](https://github.com/junosuarez/xppen-ack05) (MIT). Most line pictograms come from [Lucide](https://lucide.dev), see [assets/LICENSE-lucide](assets/LICENSE-lucide). The look of the renders is a small tribute to [Teenage Engineering](https://teenage.engineering). And thank you to Claude Opus 5.6: by hand I would never have got this far.

[MIT](LICENSE). A fan project, not an official product of XPPen or Teenage Engineering; the names belong to their owners.
