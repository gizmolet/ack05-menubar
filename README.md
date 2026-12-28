<p><img src="docs/header.webp" alt="App icon: a black key with an orange AFKC sticker, on striped bands. Below it: コーヒー, Away From Keyboard Club" width="100%"></p>

<p><img src="docs/gallery/hero.webp" alt="The XPPen ACK05 remote in black with an orange AFKC badge, on a dark desk" width="100%"></p>

<p><a name="pictures"></a><a href="docs/GALLERY.md"><img src="docs/gallery-link.webp" alt="All pictures, one by one, in the gallery" width="100%"></a></p>

A small macOS menu bar app for the XPPen ACK05 remote.

<details>
<summary><b>For the lazy</b>: a prompt for your AI agent. But I put real work into these renders, so please scroll too.</summary>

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

# ACK05 menubar

Ten buttons, one dial, no keyboard in sight.

The app replaces the program that comes with the [XPPen ACK05](https://www.xp-pen.com/product/ack05-wireless-shortcut-remote.html) shortcut remote: ten buttons, a dial with as many modes as you like, one icon in the menu bar and nothing in the Dock.

<p><img src="docs/menubar.webp" alt="The menu bar with the usual white icon and with the orange one at 20% battery or less, and the open menu with the charge in its corner" width="100%"></p>

- **Battery level**<br>Click the icon and the menu shows the charge of the remote. At 20% and below the icon in the menu bar turns orange. It does the same when a permission is missing or `buttons.json` has a mistake, and the first line of the menu says what it is.
- **Quiet**<br>Menu bar icon only, starts at login, no windows after the setup, no network access.
- **One text file**<br>All buttons live in `buttons.json`. Save it and the app picks it up at once.
- **Dial modes**<br>The centre button switches between them and shows the name for a second.
- **Real key presses**<br>A shortcut stays down while you hold the button, so `space` works for panning and `shift` works as Shift.
- **Exclusive**<br>The remote's factory shortcuts (Ctrl+O, F5 and so on) no longer reach your apps.
- **Small**<br>Two Swift files, no dependencies.

<p><img src="docs/layout.svg" alt="Technical drawing of the remote: button names K1 to K10, the default shortcuts, the dial that turns left and right, its centre button that switches the mode, and the three modes" width="100%"></p>

<a name="client"></a>Want to write your own client instead? Here are the signals of the remote and what to do in which order.

<p><a href="docs/DEVICE.md"><img src="docs/device-link.webp" alt="Write your own client: the signals of the remote" width="100%"></a></p>

## Why another app

The remote is great, hats off to the people who made it. Their program is what got me started. Its icon sits in the Dock all day, and it is not an icon I want to look at all day. The same icon sits in the menu bar as well, and I found no setting that hides either of them. So after the stickers I wrote an app too.

## Install

You need macOS 13 or newer and the Xcode Command Line Tools (`xcode-select --install`).

0. **Or let an AI agent do it**<br>Give it this prompt and skip the steps below.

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

## Set up the buttons

Menu bar icon → **Edit buttons…** opens `~/Library/Application Support/ACK05Remote/buttons.json`. A link to a file somewhere else works too, for example into your dotfiles.

```json
{
  "K1":  { "label": "ESC",  "keys": "escape" },
  "K9":  { "label": "PAN",  "keys": "space" },
  "K10": { "label": "BKSP", "keys": "delete", "repeat": true },

  "dial": [
    { "label": "volume", "left": "volumedown", "right": "volumeup" },
    { "label": "zoom",   "left": "cmd+-",      "right": "cmd+=" }
  ]
}
```

| Field | Meaning |
|---|---|
| `K1` to `K10` | The buttons, named as in the drawing above. Leave one out and it does nothing. |
| `label` | The name shown in the menu. |
| `keys` | What to press, see below. |
| `repeat` | `true` repeats the key while the button is held, at your keyboard's speed. |
| `dial` | The dial modes, one or more, in the order the centre button goes through them. `right` is clockwise. |

What you can put into `keys`, `left` and `right`:

| Kind | Names |
|---|---|
| Modifiers | `ctrl` `opt` (or `alt`) `shift` `cmd`, joined with `+`, also on their own |
| Letters, digits, signs | `a` to `z`, `0` to `9`, `-` `=` `[` `]` `;` `'` `,` `.` `/` `\` `` ` `` |
| Named keys | `return` `tab` `space` `delete` `forwarddelete` `escape` `left` `right` `up` `down` `home` `end` `pageup` `pagedown` `f1` to `f12` |
| Media keys | `volumeup` `volumedown` `mute` `playpause` `next` `previous` `brightnessup` `brightnessdown`, always without modifiers |

Key names mean places on a US keyboard, so a shortcut keeps working when you switch the layout.

If the file has a mistake, the icon turns orange, the menu says what is wrong, and the last good version stays active.

### What to put where

The three big controls deserve the three things you do most:

- **K9, the wide one**<br>The easiest to hit without looking: dictation, play, or the hand tool.
- **K7, the tall one**<br>Return.
- **The dial**<br>Anything you do in steps. Volume, zoom, frame by frame, tabs, undo and redo.

Ready sets in [examples](examples): [design](examples/design.json) (Figma), [video](examples/video.json) (J K L, in and out, frame by frame) and [dictation](examples/dictation.json) (voice input and chat with an AI assistant). Copy one over your `buttons.json`.

To run a script or open an app, give it a shortcut in Shortcuts, Raycast, Hammerspoon or a similar tool, and put that shortcut on a button.

## Why mine looks like this

The keys in the pictures are my own layout. I talk to my computer more than I type, so the remote lies next to me and the keyboard stays where it is.

- **REC**<br>Starts and stops [Handy](https://github.com/cjpais/Handy), which turns speech into text on the Mac itself. It is the key I press most, so it is the wide orange one. I already hold the remote like a phone when I talk, hence the microphone hole in the render.
- **SHOT, PASTE, ENTER**<br>Take a screenshot, drop the picture into the terminal and send it. Showing an AI assistant what I see takes three presses.
- **BKSP**<br>Deletes a whole word, and keeps going while I hold it.
- **ESC**<br>Cancels a dictation that went wrong.
- **The dial**<br>Has two volumes, because I have two: the Mac and the speaker in the room. A press on the centre switches between them, and the name of the mode shows up on the screen for a second. The third mode is zoom.
- **MUTE**<br>Silences both at once.

The dial part of my `buttons.json`:

```json
"dial": [
  { "label": "mac",     "left": "volumedown", "right": "volumeup" },
  { "label": "speaker", "left": "ctrl+opt+1", "right": "ctrl+opt+2" },
  { "label": "zoom",    "left": "cmd+-",      "right": "cmd+=" }
]
```

The app only presses the shortcuts. A small [Hammerspoon](https://www.hammerspoon.org) script catches `ctrl+opt+1` and `ctrl+opt+2` and talks to the speaker over the local network. Anything that listens to shortcuts can take its place.

## Stickers for the keys

The keys come blank, with a set of stickers in the box. With all respect, that set did not suit me at all, not one bit, so I drew my own. The sizes, a blank template and my set as a PDF are ready to print.

<p><a href="docs/STICKERS.md"><img src="docs/stickers-link.webp" alt="Print the stickers: sizes, a blank template and a ready sheet" width="100%"></a></p>

<p><img src="docs/stickers.webp" alt="The remote next to the printed sticker sheet, the same remote with its matte stickers glued a little crooked, and the white paper edge up close" width="100%"></p>

## Good to know

- **Tap the centre button, do not hold it**<br>The remote sends the same signal on press and on release. After more than 1.2 seconds the release counts as a second press.
- **One button at a time**<br>In its factory mode the remote sends ordinary keyboard shortcuts, so two buttons held together cannot be told apart. The app lets go of the first one.
- **What is tested**<br>One remote over Bluetooth on macOS 15, Apple silicon. The label with the barcode on its back says ACK05-B, the XPPen site just says ACK05. The USB cable, the wireless dongle and Intel Macs are untested. Reports are welcome.

## When something does not work

| You see | Do this |
|---|---|
| The icon is orange | Open the menu, the first line says why. |
| No icon at all | A menu bar manager such as Ice or Bartender may have hidden it. |
| The icon is pale | The remote is asleep or off. Press any button. |
| Permissions are on, the app says they are missing | macOS ties them to the exact build. Remove ACK05 Remote from both lists with the minus button, then start the app again. `install.sh` does this for you. |
| "Another program holds the remote" | Quit the XPPen program or any other remapper. |
| Buttons type Ctrl+O, F5, Ctrl+S | The app is not running. |

`remote-log.txt` next to your `buttons.json` lists the signals of the remote since the last start. It holds button presses of the remote only, never your keyboard.

## Uninstall

Untick **Launch at login**, quit the app, then delete `/Applications/ACK05 Remote.app` and `~/Library/Application Support/ACK05Remote`.

## Other programs for this remote

- **[Jayphen/xp-pen](https://github.com/Jayphen/xp-pen)**<br>macOS menu bar app with a visual editor, long and double presses, shell commands.
- **[LiveNL/ack05d](https://github.com/LiveNL/ack05d)**<br>macOS background driver over Bluetooth LE, shell commands, battery level. Its protocol notes showed me where the battery level is.
- **[junosuarez/xppen-ack05](https://github.com/junosuarez/xppen-ack05)**<br>macOS daemon with a settings app.
- **[MarSik/kymars-xppen-ack05](https://github.com/MarSik/kymars-xppen-ack05)**<br>Linux driver in Rust, made for Krita.

## Thanks and licence

The first table of signals came from [junosuarez/xppen-ack05](https://github.com/junosuarez/xppen-ack05) (MIT). The AFKC badge and the app icon are my own drawings. Most line pictograms in the pictures come from [Lucide](https://lucide.dev), see [assets/LICENSE-lucide](assets/LICENSE-lucide).

And thank you to Claude Opus 5.6, on high and extra high effort. By hand I would never have got this far, and I would have had far less fun. I really enjoyed making this.

[MIT](LICENSE). A fan project, not an official product of XPPen or Teenage Engineering; the names belong to their owners.

## PS: the concepts

I drew these for fun, and they exist only as renders. Two things inspired me: how handy this remote is, and the look of the devices by [Teenage Engineering](https://teenage.engineering). Take them as a small tribute and a thank you to both.

The orange word on the front edge is a nod to their EP–133 K.O. II. That one says サンプラー, Japanese for "sampler". Mine says コーヒー, "coffee": the best reason to be away from the keyboard.

All pictures one by one: [docs/GALLERY.md](docs/GALLERY.md).

<p><img src="docs/concept-aluminium.webp" alt="The remote with an aluminium case, a white dial and an orange power switch: upright from above, on a desk, the lit REC key, the badge" width="100%"></p>

<p><img src="docs/four.webp" alt="Four remotes from above: original, with stickers, concept black, concept aluminium" width="100%"></p>

<s>One more thing.</s> **Two more things.** Clear ones, because I wanted to see inside.

<p><img src="docs/concept-clear.webp" alt="The remote in clear, slightly smoky plastic: a dark board, the battery behind the badge, orange domes under clear keys and a see-through orange REC key" width="100%"></p>

<p><img src="docs/concept-clear-light.webp" alt="The clear remote with a white inside and smoky keys, from above on a light desk" width="100%"></p>

This vibe project got a little out of hand, and that was already at the sticker stage. All I wanted at first was stickers I could understand, instead of the ones from the box.
