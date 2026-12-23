%global debug_package %{nil}
%global __strip /bin/true
%{!?gun_version:%global gun_version 1.7.0}

Name:           gun
Version:        %{gun_version}
Release:        1
Summary:        DJ console for YouTube Music
License:        MIT
URL:            https://github.com/vitoryeso/gUn
Source0:        gun-%{version}.tar.gz
BuildArch:      x86_64

Requires:       bash
Requires:       glibc
Recommends:     yt-dlp
Recommends:     xdg-utils

%description
gUn is a basic two-deck DJ console for YouTube Music with hot cues, loops,
pitch, mixer, crossfader, 10-band Web Audio equalizer, independent MASTER
and FONE/PFL outputs, split cue, control panel delay compensation, and a
searchable music/artist/album/EP/playlist library.

%prep
%setup -q -n gun-%{version}

%install
rm -rf %{buildroot}
cp -a root/. %{buildroot}/

%post
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
    gtk-update-icon-cache -q -t %{_datadir}/icons/hicolor || :
fi
if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database -q %{_datadir}/applications || :
fi

%postun
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
    gtk-update-icon-cache -q -t %{_datadir}/icons/hicolor || :
fi
if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database -q %{_datadir}/applications || :
fi

%files
%{_libexecdir}/gUn/gUn
%{_bindir}/gUn
%{_bindir}/gUn-launcher
%{_datadir}/applications/gUn.desktop
%{_datadir}/icons/hicolor/scalable/apps/gUn.svg
%{_datadir}/icons/hicolor/16x16/apps/gUn.png
%{_datadir}/icons/hicolor/24x24/apps/gUn.png
%{_datadir}/icons/hicolor/32x32/apps/gUn.png
%{_datadir}/icons/hicolor/48x48/apps/gUn.png
%{_datadir}/icons/hicolor/64x64/apps/gUn.png
%{_datadir}/icons/hicolor/128x128/apps/gUn.png
%{_datadir}/icons/hicolor/256x256/apps/gUn.png
%{_datadir}/icons/hicolor/512x512/apps/gUn.png
%{_datadir}/doc/gun/README.md
%{_datadir}/doc/gun/LATENCY.md
%{_datadir}/doc/gun/CHANGELOG.md
%{_datadir}/doc/gun/LICENSE

%changelog
* Sun Dec 20 2026 Vitor Yeso <vitoryeso@outlook.com> - 1.4.0-1
- OAuth 2.0 Google login, Beat Jump/loops, responsive layout, LAN mode and update check
* Sat Dec 19 2026 Vitor Yeso <vitoryeso@outlook.com> - 1.3.0-1
- Beat sync (SYNC/MASTER) with BPM matching and phase lock
* Sat Dec 19 2026 Vitor Yeso <vitoryeso@outlook.com> - 1.2.0-1
- Real waveform, BPM analysis, beat grid and tempo fader
* Sat Dec 19 2026 Vitor Yeso <vitoryeso@outlook.com> - 1.1.0-1
- Redesign v2, account cookie UI, and per-deck Master Output visualizer
* Fri Dec 18 2026 Vitor Yeso <vitoryeso@outlook.com> - 1.0.0-1
- Initial package
