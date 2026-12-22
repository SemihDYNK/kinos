<h1 align="center">
  <br>
  Kinos
  <br>
</h1>

<h4 align="center">A Jellyfin and Plex client for the desktop, built around the artwork of your movies and TV shows.</h4>

<p align="center">
  <a href="#what-makes-it-different">What makes it different</a> •
  <a href="#download">Download</a> •
  <a href="#good-to-know">Good to know</a> •
  <a href="#building--running">Building</a> •
  <a href="#about-this-fork">About this fork</a>
</p>

Kinos plays the library you already have on a [Jellyfin](https://jellyfin.org)
or [Plex](https://www.plex.tv) server, with an interface designed for a big screen, a mouse and a keyboard:
large artwork, dense poster grids, right-click menus, and every control
reachable with the arrow keys.

<details>
<summary><b>Screenshots</b> — click to show</summary>
<br>

<p align="center">
  <img src="docs/screenshots/home.webp" alt="Kinos home screen: a full-bleed hero banner and the Continue watching row" width="880">
  <br><sub>Home: the hero banner and "Continue watching"</sub>
</p>

<p align="center">
  <img src="docs/screenshots/series.webp" alt="A series page tinted by its artwork, with the seasons and episodes below" width="880">
  <br><sub>A series page, tinted by its artwork</sub>
</p>

<p align="center">
  <img src="docs/screenshots/film-friends.webp" alt="A movie page showing the ratings of the viewer's Letterboxd friends under the synopsis (profile pictures blurred)" width="880">
  <br><sub>A movie page with your Letterboxd friends' ratings (pictures blurred)</sub>
</p>

<p align="center">
  <img src="docs/screenshots/upcoming.webp" alt="The Upcoming page: a banner for the next release and the people being followed" width="880">
  <br><sub>Upcoming: the releases and people you follow</sub>
</p>

<p align="center">
  <img src="docs/screenshots/person.webp" alt="A person page: upcoming titles to request and what is already in the library" width="880">
  <br><sub>A person page: what is coming, and what is already in your library</sub>
</p>

</details>

## What makes it different

### Pages that take on the mood of their artwork

Open a movie or a series and the whole page picks up the colors of its
image, from the banner down to the buttons. Nothing to configure, and a
more muted look is one setting away.

### Find it, request it, follow it

* One search box for your library, for people and studios, and for what
  you don't have yet.
* Request a missing title through **Seerr** (Overseerr or Jellyseerr)
  without leaving the app, and follow the status of your requests.
* An **Upcoming** page gathers the releases you follow: titles, people,
  studios and sagas, next to what Sonarr and Radarr are monitoring.
* A built-in **Sonarr/Radarr** module: library, download queue, calendar
  and interactive release search.

### Your viewing, remembered

* A watch diary fed by Kinos, Jellyfin and **Letterboxd**, with the date
  you actually watched something and your own half-star ratings.
* Your Letterboxd friends' ratings and reviews on each film.

* Statistics for the year or for all time, and a **Wrapped** at the end of
  the year: slides, music and shareable images.
* **AniList** progress sync for anime.

### Made for the evening, not for the catalog

* A home screen that opens quickly: the library is kept on your computer
  and updated as it changes.
* Rows that follow you: *Continue watching*, recommendations built from
  what you watch, a Genres row, and a seasonal row that follows the year
  (Christmas, the Oscars, Halloween…).
* The audio and subtitle choices you make are remembered for each series.
* Intro and credits skipping, scrubbing previews on the seek bar, and
  chapters.

## Download

Builds for **Windows** (x64, portable) and **macOS** (universal) are
published in [Releases](https://github.com/SemihDYNK/kinos/releases), with
short release notes in French. Once installed, Kinos offers new versions at
launch and updates itself.

The builds are not signed or notarized, so Windows and macOS may warn you the
first time. On macOS, account secrets are stored in a local file readable by
applications running as your user, because an ad hoc signature cannot use
the Keychain safely.

On Linux, build from source (the CI builds and tests an AppImage, but it is
not published).

## Good to know

* **Desktop only.** No mobile, TV or web build.
* **Movies and TV shows only.** Music, Live TV, books, photos, SyncPlay and
  remote control are out of scope.
* **No HDR output.** Playback uses mpv and tone-maps HDR to SDR, because the
  interface layer composes in SDR.
* **The interface is in French first.** Other languages are inherited from
  upstream and may lag behind.
* **Several profiles, several servers.** A profile can link several Jellyfin
  and Plex servers, one open at a time. Your diary, ratings and tastes follow
  the profile, not the server.
* **Plex** follows Plex's own rules for remote playback. Kinos is not
  affiliated with Plex or Jellyfin.

## Building & Running

Kinos is built with [Flutter](https://flutter.dev/) via
[FVM](https://fvm.app/).

```sh
fvm flutter pub get
fvm flutter run -d linux   # or -d windows, -d macos
```

See [Desktop testing](docs/desktop-testing.md) for checksums and platform
notes, `CLAUDE.md` for the technical constraints and conventions, and
`PROJET.md` for the detailed state of the code.

## About this fork

Kinos is a fork of [Fladder](https://github.com/DonutWare/Fladder), the
cross-platform Jellyfin client built with Flutter by DonutWare. It keeps
Fladder's playback engine and data layer, and replaces the interface with
its own. If you want the full cross-platform experience (mobile, TV, music,
Live TV), use Fladder: this fork deliberately does less.

## License

GPL-3.0-only, unchanged from upstream — see [LICENSE](LICENSE) for the text
and [NOTICE](NOTICE) for the full attribution to Fladder. The license covers
the code, not the project name.
