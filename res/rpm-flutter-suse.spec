Name:       pclink
Version:    1.5.3
Release:    0
Summary:    RPM package
License:    AGPL-3.0
URL:        https://github.com/ethanvee/pclink
Vendor:     ethanvee <48297660+ethanvee@users.noreply.github.com>
Requires:   gtk3 libxcb1 libXfixes3 alsa-utils libXtst6 libva2 gstreamer-plugins-base gstreamer-plugin-pipewire
Recommends: libayatana-appindicator3-1 xdotool
Provides:   libdesktop_drop_plugin.so()(64bit), libdesktop_multi_window_plugin.so()(64bit), libfile_selector_linux_plugin.so()(64bit), libflutter_custom_cursor_plugin.so()(64bit), libflutter_linux_gtk.so()(64bit), libscreen_retriever_plugin.so()(64bit), libtray_manager_plugin.so()(64bit), liburl_launcher_linux_plugin.so()(64bit), libwindow_manager_plugin.so()(64bit), libwindow_size_plugin.so()(64bit), libtexture_rgba_renderer_plugin.so()(64bit)

# https://docs.fedoraproject.org/en-US/packaging-guidelines/Scriptlets/

%description
The best open-source remote desktop client software, written in Rust.

%prep
# we have no source, so nothing here

%build
# we have no source, so nothing here

# %global __python %{__python3}

%install

mkdir -p "%{buildroot}/usr/share/pclink" && cp -r ${HBB}/flutter/build/linux/x64/release/bundle/* -t "%{buildroot}/usr/share/pclink"
mkdir -p "%{buildroot}/usr/bin"
install -Dm 644 $HBB/res/pclink.service -t "%{buildroot}/usr/share/pclink/files"
install -Dm 644 $HBB/res/pclink.desktop -t "%{buildroot}/usr/share/pclink/files"
install -Dm 644 $HBB/res/pclink-link.desktop -t "%{buildroot}/usr/share/pclink/files"
install -Dm 644 $HBB/res/128x128@2x.png "%{buildroot}/usr/share/icons/hicolor/256x256/apps/pclink.png"
install -Dm 644 $HBB/res/scalable.svg "%{buildroot}/usr/share/icons/hicolor/scalable/apps/pclink.svg"

%files
/usr/share/pclink/*
/usr/share/pclink/files/pclink.service
/usr/share/icons/hicolor/256x256/apps/pclink.png
/usr/share/icons/hicolor/scalable/apps/pclink.svg
/usr/share/pclink/files/pclink.desktop
/usr/share/pclink/files/pclink-link.desktop

%changelog
# let's skip this for now

%pre
# can do something for centos7
case "$1" in
  1)
    # for install
  ;;
  2)
    # for upgrade
    systemctl stop pclink || true
  ;;
esac

%post
cp /usr/share/pclink/files/pclink.service /etc/systemd/system/pclink.service
cp /usr/share/pclink/files/pclink.desktop /usr/share/applications/
cp /usr/share/pclink/files/pclink-link.desktop /usr/share/applications/
ln -sf /usr/share/pclink/pclink /usr/bin/pclink
systemctl daemon-reload
systemctl enable pclink
systemctl start pclink
update-desktop-database

%preun
case "$1" in
  0)
    # for uninstall
    systemctl stop pclink || true
    systemctl disable pclink || true
    rm /etc/systemd/system/pclink.service || true
  ;;
  1)
    # for upgrade
  ;;
esac

%postun
case "$1" in
  0)
    # for uninstall
    rm /usr/bin/pclink || true
    rmdir /usr/lib/rustdesk || true
    rmdir /usr/local/pclink || true
    rmdir /usr/share/pclink || true
    rm /usr/share/applications/pclink.desktop || true
    rm /usr/share/applications/pclink-link.desktop || true
    update-desktop-database
  ;;
  1)
    # for upgrade
    rmdir /usr/lib/rustdesk || true
    rmdir /usr/local/pclink || true
  ;;
esac
