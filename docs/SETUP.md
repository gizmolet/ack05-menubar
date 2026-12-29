<div align="center">

<picture><source media="(prefers-color-scheme: light)" srcset="lockup-light.webp"><img src="lockup-dark.webp" alt="The app icon, a black key with an orange AFKC sticker, and the words コーヒー, Away From Keyboard Club" width="264"></picture>

# Set up the remote

[App](../README.md) · **Set up the buttons** · [Stickers](STICKERS.md) · [Gallery](GALLERY.md) · [Your own client](DEVICE.md)

</div>

<p><img src="layout.svg" alt="Technical drawing of the remote: button names K1 to K10, the default shortcuts, the dial that turns left and right, its centre button that switches the mode, and the three modes" width="100%"></p>

## The buttons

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

Ready sets in [examples](../examples): [design](../examples/design.json) (Figma), [video](../examples/video.json) (J K L, in and out, frame by frame) and [dictation](../examples/dictation.json) (voice input and chat with an AI assistant). Copy one over your `buttons.json`.

To run a script or open an app, give it a shortcut in Shortcuts, Raycast, Hammerspoon or a similar tool, and put that shortcut on a button. One such script is in the examples too: [hammerspoon-mute.lua](../examples/hammerspoon-mute.lua) mutes the music, a Sonos speaker or the Mac, while you dictate.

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

[Back to the app](../README.md)
