<h1 align="center">
  <br>
  Kinos
  <br>
</h1>

<h4 align="center">A desktop Jellyfin client for movies and TV shows, with Seerr, Sonarr/Radarr, Letterboxd and AniList built in.</h4>

<p align="center">
  <a href="#about-this-fork">About this fork</a> •
  <a href="#features">Features</a> •
  <a href="#download">Download</a> •
  <a href="#building--running">Building &amp; Running</a> •
  <a href="#license">License</a>
</p>

## About this fork

Kinos is a fork of [Fladder](https://github.com/DonutWare/Fladder), a
cross-platform Jellyfin client built with Flutter. It keeps Fladder's
playback engine and data layer, and replaces the interface with its own,
narrowed to a single, opinionated target rather than trying to cover every
platform:

* **Desktop only.** Releases are published for Windows (x64, portable) and
  macOS (universal). Development happens on Linux, where the app is also
  built and tested. Mobile, TV and web builds are not maintained in this
  fork.
* **Movies and TV shows only.** Music, Live TV, e-books, photos,
  SyncPlay and remote control are out of scope here.
* **One server, several user profiles.**
* **A desktop-first interface.** No bottom navigation or floating buttons,
  hover states and right-click menus everywhere, dense poster grids,
  keyboard shortcuts shown in the interface, and every control reachable
  with the arrow keys.

See [NOTICE](NOTICE) for the full attribution to the upstream project,
and [LICENSE](LICENSE) for the license text (GPL-3.0-only, unchanged
from upstream — the license covers the code, not the project name,
which is exactly why this fork can be redistributed under its own
identity).

If you're looking for the full cross-platform experience (mobile, TV,
music, Live TV, and more), use [Fladder](https://github.com/DonutWare/Fladder)
directly — this fork intentionally does less.

## Features

The interface is in French first; other languages are inherited from
upstream and may lag behind.

### Home and browsing

* Full-bleed hero carousel whose colors tint the page behind it, with
  "Continue watching", personal recommendations ("For you", rows built
  around a director, actor or theme), a Genres row with dedicated genre
  pages, and a seasonal row that follows the year (Christmas, the Oscars,
  Halloween…)
* Local library index, synced incrementally, so the home screen opens fast
* Movie, series and episode pages that take on the mood of their artwork
* Person, studio, network and collection pages showing what's in the
  library, what's coming and what can still be requested
* Search built into the top bar, grouped into "In the library" and
  "To request", including people and studios
* Right-click menus on posters (play, mark watched, favorites,
  collections…)
* Libraries with filter, sort and grouping menus
* Metadata and image editor, including the thumbnail used by "Continue
  watching"

### Playback

* mpv engine with `gpu-next` (MDK remains selectable on Windows and macOS)
* Direct play, transcoding and offline downloads
* Intro and credits skipping from Jellyfin media segments, falling back on
  named chapters when segments are missing
* Chapter navigation, hover preview on the seek bar (trickplay, or frames
  pulled from the file when the server has none)
* Audio and subtitle choices remembered per series and per profile
* Full-screen loading screen with the title's artwork and logo

### Integrations

* **Seerr (Overseerr/Jellyseerr):** request missing titles, follow their
  status, manage requests as an admin
* **Sonarr/Radarr:** library, download queue, calendar and interactive
  release search, without leaving the app
* **Upcoming:** a single timeline of followed titles, major releases in
  your region and what Sonarr/Radarr are monitoring
* **Letterboxd:** diary import and sync, your friends' ratings and
  reviews, home rows from your watchlist, friends' picks and the Top 500,
  manual matching of unrecognized titles
* **AniList:** episode progress sync, with ID mapping and manual episode
  ranges

### Your viewing

* Watch diary fed by Kinos, Letterboxd and Jellyfin, with the date you
  watched something
* Personal half-star rating on movies and series
* Statistics page, by year or all time
* Wrapped: a year-in-review in slides, with music, shareable stories and
  PNG export

### App

* Startup intro with a choice of styles and sounds
* Profile photos, stored on the Jellyfin server
* First-run walkthrough for each profile, which can be replayed from the
  settings
* In-app updates on Windows and macOS

## Download

Builds are published in
[Releases](https://github.com/SemihDYNK/kinos/releases):
`kinos-windows-x64-portable.zip`, `kinos-macos-universal.zip` and
`SHA256SUMS.txt`, with short release notes (in French) taken from
[`docs/releases/`](docs/releases). Once installed, Kinos offers new
versions at launch and updates itself.

The builds are not signed or notarized. The macOS build stores account
secrets in a local file readable by applications running as that macOS
user, because its ad hoc signature cannot use the Keychain safely.

The Linux AppImage and tarball are built and tested by CI but not
published; build from source on Linux.

## Building & Running

Kinos is built with [Flutter](https://flutter.dev/) via
[FVM](https://fvm.app/). See `CLAUDE.md` for the project's technical
constraints and conventions, and `PROJET.md` for the detailed state of
the code.

```sh
fvm flutter pub get
fvm flutter run -d linux   # or -d windows, -d macos
```

For installation, checksums and platform notes, see
[Desktop testing](docs/desktop-testing.md).

## License

This project is licensed under the GNU General Public License v3.0
only (GPL-3.0-only) — see [LICENSE](LICENSE) for the full text, and
[NOTICE](NOTICE) for the attribution to the upstream Fladder project
this is forked from.
