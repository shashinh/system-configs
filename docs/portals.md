# xdg-desktop-portal routing

Which backend answers which portal request under niri, why, and where to look
when something that goes through a portal stops working (screen sharing, file
dialogs, screenshots, remote input).

## How routing is decided

`xdg-desktop-portal` picks one backend per interface. Under niri it reads
`/etc/xdg/xdg-desktop-portal/niri-portals.conf`, which NixOS generates from
`xdg.portal.config.niri`. An interface with its own line goes to the backends
listed there; everything else follows `default`. A backend being installed
does nothing by itself: it is used only for the interfaces the file sends to
it.

## Current routing (niri session, both hosts)

| Interface | Backend | Set in | Reason |
|---|---|---|---|
| `default` (ScreenCast, Screenshot, Settings, ...) | gnome, then gtk | niri's NixOS module | niri implements the Mutter ScreenCast API the GNOME backend drives |
| FileChooser | luciole, then gtk | `modules/features/luciole.nix` | Luciole's own chooser; the GNOME one crashes on X11 parents |
| RemoteDesktop | luminous | `modules/features/niri/system.nix` | see below |
| Access, Notification | gtk | niri's NixOS module | |
| Secret | gnome-keyring | niri's NixOS module | |

Installed backends: gnome, gtk, gnome-keyring, luciole, luminous, umbriel
(the last is used only in an Umbriel session).

## RemoteDesktop goes to luminous

The GNOME backend advertises `RemoteDesktop` but needs
`org.gnome.Mutter.RemoteDesktop`, which niri does not provide, so every
session failed to create. KDE Connect's remote input (phone as touchpad and
keyboard) depends on that interface and did nothing; the journal showed
`RemoteDesktop portal not authenticated`.

`xdg-desktop-portal-luminous` implements the interface on the wlr
virtual-pointer and virtual-keyboard protocols, which niri exposes. Only
`RemoteDesktop` is routed to it. Its package also offers ScreenCast,
Screenshot, InputCapture, Settings, Access, Background, Clipboard and Usb;
none of those are sent to it.

Consequences worth knowing:

- Plain screen sharing (Zoom, browsers, OBS) uses `ScreenCast` and still goes
  to the GNOME backend. This change does not touch it.
- An app that opens a combined session, screen plus input control, through
  `RemoteDesktop` (remote-support tools, a meeting app's "remote control")
  gets luminous for the whole session, capture included. That path was
  failing before and has not been tested since.
- The permission prompt ("Allow '...' to make remote?") is drawn by luminous
  with its own toolkit, so it does not follow the GTK or Qt theme.

Verified with KDE Connect on nostromo, 2026-12-18.

## When a portal feature breaks

1. See which backend the request reaches:
   ```
   cat /etc/xdg/xdg-desktop-portal/niri-portals.conf
   journalctl --user -b | grep -iE "xdg-desktop-portal|luminous"
   ```
   `A backend call failed: No such interface ...` names the interface the
   chosen backend could not serve.
2. List what each installed backend can serve:
   ```
   grep -H Interfaces /run/current-system/sw/share/xdg-desktop-portal/portals/*.portal
   ```
3. After changing routing, restart the frontend and the app that holds the
   session (or log out and in):
   ```
   systemctl --user restart xdg-desktop-portal
   ```

To rule luminous out, remove the two `RemoteDesktop` lines from
`modules/features/niri/system.nix` and rebuild. KDE Connect's remote input
stops working again; nothing else changes.
