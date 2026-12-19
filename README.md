# Arrivals

A notification center for the Omarchy bar: a bell that keeps your notifications.
Toasts show exactly as they always have; when one leaves the screen it goes to
Arrivals and stays there until you clear it.

![The panel open, with notifications stacked by app](preview.png)

- **Nothing expires.** Clear one, everything from an app, or the lot. (Past 500
  notifications the oldest go, to keep the file a sane size.)
- **Stacked by app**, each showing its newest, with the rest a click away
- **Still works later**: click a notification to do what its toast would have
  done, or go to the app it came from. Screenshots keep their picture and their
  Open and Edit buttons.
- **The bell shows a badge** when something left the screen without you clicking
  or dismissing it, including what was silenced. Opening the center clears the
  badge, not the notifications.

## Installation

```bash
omarchy plugin add https://github.com/thecalamityjoe87/omarchy-arrivals.git --enable
omarchy bar put thecalamityjoe87.arrivals --section right
omarchy restart shell
```

## Using it

| | |
|---|---|
| Click the bell | Open or close |
| Middle-click the bell | Silence notifications, or stop |
| Click a notification | Run its action, or go to its app |
| Middle-click a notification, or its × | Clear it |
| The × beside an app's name | Clear everything from that app |
| Up / Down, `Enter` | Move, and open or expand |
| `Delete` or `x` | Clear the selected one |
| `Esc` | Close |

For a shortcut, add a line to `~/.config/hypr/bindings.lua`:

```lua
o.bind("SUPER + N", "Notification center", "omarchy-shell thecalamityjoe87.arrivals toggle")
```

## How it works

Omarchy's daemon writes each notification that leaves the screen to
`~/.local/state/omarchy/notifications/history.json` and drops it a day later.
The plugin only reads that file. It copies new ones to
`~/.local/state/omarchy/arrivals/state.json`, readable only by you,
including the commands behind their clicks and buttons. Nothing leaves your
computer.

Omarchy removes verification codes before saving, so those show up here as a
placeholder. Notifications that ask not to be kept never arrive.

An app's own buttons (a chat's Reply, say) only work on its toast: the app lets
go of a notification once it closes.

## Tests

```bash
node tests/model-test.js
```

## Removing

```bash
omarchy plugin remove thecalamityjoe87.arrivals
rm -r ~/.local/state/omarchy/arrivals
```

## License

MIT
