<img src="Resources/icon.png" width="96" alt="">

# Tuck

Tucks menu bar icons away behind a chevron. For macOS 27.

- **Click `›`** to tuck everything to its left. Click `‹`, or the empty bar beside it, to bring it back.
- **⌘-drag** icons, or the chevron itself, to choose what gets tucked.
- **Right-click** for the few settings: auto-tuck delay, automatic updates and open at login.

No settings window, no permissions, no private API. The only dependency is
[Sparkle](https://sparkle-project.org), for updates.

## Install

From the latest release:

```sh
gh release download -R ethanleifer/tuck -p Tuck.zip -O /tmp/Tuck.zip
ditto -xk /tmp/Tuck.zip /Applications && open /Applications/Tuck.app
```

Or from source, with the Xcode Command Line Tools and [just](https://just.systems):

```sh
just install
```

Releases aren't notarized. If you download the zip in a browser, macOS blocks the first launch;
allow it in System Settings → Privacy & Security.

Quit Ice or any other menu bar manager first.

Tuck checks GitHub for a new release once a day and installs it when you're not using the menu
bar. It only accepts updates signed with Tuck's key. Turn this off with a right-click. Source
builds never update themselves.

## How it works

macOS 27 draws the menu bar in one window, which broke the old trick of pushing icons away
with an enormous status item: anything wider than half the screen is now thrown out of the
layout. A spacer between about 3/8 and 1/2 of the screen still works, though. It folds
everything to its left, without the system's own `«` button.

Tuck sets that width once and macOS animates the fold itself, which is why it's smooth.

- [`Fold.swift`](Sources/TuckCore/Fold.swift): the widths, and the search that keeps the spacer beside the chevron
- [`MenuBar.swift`](Sources/Tuck/MenuBar.swift): the two status items and everything that happens to them

## Limits

- The widths were measured on 27.2 on one 2056pt built-in display. Tuck notices when a fold
  fails and retries narrower, but external displays are untested. With displays of different
  widths, the wider one may show `«`.
- This relies on undocumented layout behaviour, so a macOS update can break it. Quitting Tuck
  always brings every icon back.

## Test

```sh
just test   # logic
just e2e    # drives the real menu bar for about a minute; needs Accessibility and Screen Recording
just update-test   # updates a copy from a local feed; needs the signing key
```

## Release

Every push to main is tested and built by GitHub Actions. Pushing a tag publishes a release:

```sh
git tag v0.1.0 && git push origin v0.1.0
```

If GitHub has no Macs free, `just release 0.1.0` does the same from yours.

Updates are signed with a key kept in the `SPARKLE_KEY` secret and, for local releases, the
keychain item "Tuck update key". Installed copies only trust that key, so don't lose it.

## License

[MIT](LICENSE)
