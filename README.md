# FoldBar

FoldBar (折栏) is a macOS menu bar panel for system status. One combined icon shows three live readings. Click it for an overview, a detail view, and appearance settings, or fold the other menu bar icons away. Everything runs on the machine. No account, purchase, or trial.

Interface languages: English, 简体中文, 繁體中文, and 日本語. The default follows the system language.

## Screenshots

Captured from the running app. The interface follows the system language, so these are in Chinese.

Menu bar icon. The ring, center, and bottom segments are three live readings:

<img src="docs/screenshots/menu-bar.png" width="132" alt="FoldBar menu bar icon: a ring at 100 with a battery glyph and three segments underneath">

Indicator settings. The preview shows the same icon at the live value, at a low sample, and at a high sample:

![FoldBar indicator settings](docs/screenshots/settings-indicator.png)

General settings: launch, language, hover, and how the icon expands.

![FoldBar general settings](docs/screenshots/settings-general.png)

## Requirements

- macOS 14 or later
- Xcode command-line tools with Swift 6
- Universal binary (Apple Silicon and Intel), Hardened Runtime. A Developer ID certificate is used when the build machine has one; otherwise the build is ad-hoc signed

## Build

From the repository root:

```sh
./scripts/build.sh
open build/FoldBar.app
```

The script compiles, signs, and verifies the app before replacing `build/FoldBar.app`. An interrupted build does not leave a partial bundle.

```sh
FOLDBAR_TIMESTAMP=1 ./scripts/release.sh
```

`scripts/release.sh` requires a Developer ID Application identity and a `notarytool` keychain profile (`FOLDBAR_NOTARY_PROFILE`, default `aster-notary`). It submits the zip, staples the ticket, and writes `build/FoldBar-<version>.zip`.

A Developer ID build checks GitHub for a newer `FoldBar-<version>.zip`, verifies the team and bundle identifier, then replaces itself. Ad-hoc builds do not. The first time you update, move the app out of a quarantined download (into `/Applications`) so macOS is not running a translocated copy.

On macOS 27 and later, folding other menu bar icons requires FoldBar in `/Applications`, plus Accessibility permission the first time you use it.

## Use

Click the combined icon to open the overview, then a row to open its detail. Right-click to open settings. Hover can do nothing, open the overview, or expand the three metrics into separate entries.

| Page | What it controls |
|---|---|
| Indicator | Metric, color, ring style, size, and reading for each of the three slots |
| Panel | Which rows show, their order, the second line of detail, and metric profiles |
| General | Launch at login, hover and collapse, animation, and folding other menu bar icons |
| Detail | Battery and energy mode, CPU, memory, disk, network, Wi-Fi, Bluetooth, volume, and displays |

Metrics: CPU, memory, battery, disk, volume, Wi-Fi, Bluetooth, displays, and network activity. Displays appear only in the detail view.

Interaction, fold rules, and energy-mode authorization are in [docs/foldbar.md](docs/foldbar.md) (Chinese).

## Permissions

| Capability | When it is needed |
|---|---|
| Location | Current Wi-Fi name and nearby networks. Connected or not does not need location |
| Bluetooth | Paired devices, connection state, and battery level, plus connect or disconnect when you ask |
| Accessibility | Folding other menu bar icons on macOS 27 |
| Administrator password, once | Passwordless energy-mode switching. A sudoers rule for the current user is installed only when you click Enable passwordless switching |

Remove the energy-mode authorization FoldBar wrote:

```sh
sudo rm "/private/etc/sudoers.d/foldbar-energy-$(id -u)"
```

Some Bluetooth and audio devices do not expose battery level, mute, or system volume. Display mode changes wait 15 seconds for confirmation and try to revert if you do not confirm.
