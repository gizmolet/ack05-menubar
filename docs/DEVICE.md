<div align="center">

<picture><source media="(prefers-color-scheme: light)" srcset="lockup-light.webp"><img src="lockup-dark.webp" alt="The app icon, a black key with an orange AFKC sticker, and the words コーヒー, Away From Keyboard Club" width="264"></picture>

# Signals of the XPPen ACK05

[App](../README.md) · [Set up the buttons](SETUP.md) · [Stickers](STICKERS.md) · [Gallery](GALLERY.md) · **Your own client**

</div>

What the remote sends when the XPPen program is not running, and the steps that turn it into a client. Everything here was checked on one remote over Bluetooth on macOS 15 unless it says otherwise.

## The device

| | |
|---|---|
| Controls | 10 buttons, a dial without end stops, a button in the centre of the dial |
| Vendor ID, product ID | `0x28BD`, `0x0202` (10429, 514) |
| Name over Bluetooth | `Shortcut Remote ACK05` |
| Model on the label at the back | ACK05-B |
| Primary HID usage | page 1, usage 2 (macOS shows it as a mouse) |
| Connection | Bluetooth LE. A USB cable and a 2.4 GHz dongle exist too, not tested here, their IDs may differ |

```text
  (  dial  )    K1   K2   K3   K7
  ( centre )    K4   K5   K6   K7      K7 is two rows tall
                K8   K9   K9   K10     K9 is two columns wide
```

## The signals

Out of the box the remote behaves like a keyboard with fixed shortcuts. Every event is an input report with ID 6, eight bytes long:

```text
06  modifiers  key  00 00 00 00 00
```

`modifiers` is the usual bit mask (1 Ctrl, 2 Shift, 4 Alt), `key` is a USB HID keyboard code. All zeros after the `06` means "nothing is pressed".

| Control | Modifiers | Key | Factory shortcut |
|---|---|---|---|
| K1 | `01` | `12` | Ctrl+O |
| K2 | `01` | `11` | Ctrl+N |
| K3 | `00` | `3E` | F5 |
| K4 | `02` | `00` | Shift |
| K5 | `01` | `00` | Ctrl |
| K6 | `04` | `00` | Alt |
| K7 | `01` | `16` | Ctrl+S |
| K8 | `01` | `1D` | Ctrl+Z |
| K9 | `00` | `2C` | Space |
| K10 | `03` | `1D` | Ctrl+Shift+Z |
| Dial left | `01` | `56` | Ctrl+keypad minus |
| Dial right | `01` | `57` | Ctrl+keypad plus |
| Centre | `00` | `00` | none, see below |

**Buttons** send their code on press and zeros on release. You know how long a button is held.

**The dial** sends its code and zeros for every step, both within 17 ms. In a fast spin the steps came 15 ms apart.

**The centre button** has no code. It sends zeros on press and zeros again on release. So zeros while nothing is held mean "centre", and the second zeros shortly after belong to the same tap. We saw 150 to 510 ms between the two.

**Two buttons at once** are not covered by this table. K5 is plain Ctrl and K1 is Ctrl+O, so compare the whole report, never single bits.

### Battery

The remote reports its charge over Bluetooth LE, next to the ordinary button reports, and it does not need the vendor mode for that. Service `FFE0`, characteristic `0003`: switch notifications on and a message comes after about a second, then every five seconds.

```text
02 F2 01 63 00 00 00 00 00 00
         |  |
         |  1 while it charges (from the ack05d notes, not seen here yet)
         percent, 0x63 = 99
```

There is no standard battery service (`180F`), so macOS itself does not show the level. On macOS `CBCentralManager.retrieveConnectedPeripherals(withServices:)` finds the remote although the system already holds it. Ask for `1812` (HID) together with `FFE0`: macOS may know only the first one of a remote it uses as a keyboard. See `Battery` in `src/main.swift`.

There is also a vendor mode with one bit per button, which the XPPen program uses. This project does not need it. [ack05d](https://github.com/LiveNL/ack05d/blob/HEAD/docs/PROTOCOL.md) describes it.

### Storing shortcuts in the remote

The XPPen program has a button that stores the configuration in the device. In our tries the remote still sent the factory shortcuts after that program was closed. XPPen's [manual](https://www.xp-pen.com/user-manual/ack05-wireless-shortcut-remote) ties the function to a cable connection, which we did not try. Plan for a program that always runs.

## Write your own client

The steps are for macOS. On Linux and Windows only the calls differ. File names point to this repository.

1. **Prove that you hear the remote**<br>Quit the XPPen program, open the device by vendor and product ID, print every report. On macOS that is `IOHIDManager` plus `IOHIDDeviceRegisterInputReportCallback`. It needs the Input Monitoring permission (`IOHIDCheckAccess`, `IOHIDRequestAccess`).
2. **Take the device exclusively**<br>Open it with `kIOHIDOptionsTypeSeizeDevice`. Otherwise your apps receive Ctrl+O and F5 next to your own shortcuts. If it fails, another program holds the remote: say so and try again later. See `Remote` in `src/main.swift`.
3. **Decode reports into events**<br>Button down, button up, dial left, dial right, centre. Keep this part free of system calls, so you can test it without the remote. See `Decoder` in `src/Core.swift`.
4. **Pair the two centre signals**<br>Count the first zeros as a tap, drop the second within a time limit. This app uses 1.2 seconds.
5. **Press shortcuts like a keyboard does**<br>Modifiers down, key down, key up, modifiers up in reverse order. Skip the last part and a modifier can stay stuck in some apps. On macOS post `CGEvent`s, which needs the Accessibility permission (`CGPreflightPostEventAccess`, `CGRequestPostEventAccess`). See `Action.events`.
6. **Keep the key down while the button is held**<br>Hold-to-pan and hold-to-talk depend on it. Repeat only where the user asks for it, use the system's repeat speed, and set a lower limit: a repeat interval of zero would delete a whole document.
7. **Send media keys as system events**<br>Volume, brightness and playback are not normal keys on a Mac. They are `systemDefined` events of subtype 8 with the key number from `ev_keymap.h`.
8. **Expect the remote to vanish**<br>We saw it disappear and come back after three to four seconds. Listen for removal, release whatever is held, and open it again when it returns.
9. **Keep settings outside the app**<br>On macOS a rebuilt app without a developer certificate counts as a new one and loses both permissions. Changing a button must not need a build.
10. **Stay out of the way**<br>`LSUIElement` in `Info.plist` removes the Dock icon, `NSStatusItem` gives the menu bar icon, `SMAppService.mainApp.register()` starts the app at login.

### Things to test before you trust it

- **Every signal**<br>All buttons, both dial directions, the centre button twice in a row.
- **Remote off while a key is down**<br>Hold a repeating button and switch the remote off. The key must stop.
- **Fast dial**<br>Spin it as fast as you can. No steps may be lost or reversed.
- **Keyboard afterwards**<br>Type on the keyboard after using the remote. No Ctrl or Shift may be stuck.
- **Two programs**<br>Start your client while the XPPen program is running. It should say that the remote is taken.
- **Restart**<br>Restart the computer. The client should come back with its permissions.

[Back to the app](../README.md)
