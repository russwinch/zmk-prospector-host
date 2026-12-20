# Prospector Host

A Mac menu-bar app that sends a [ZMK](https://zmk.dev) Prospector dongle
what the Mac is doing, for its Host screen
([russwinch/zmk-config](https://github.com/russwinch/zmk-config)): the time,
the volume and mute, the app in front, the keyboard input source, whether
the microphone or camera is in use, and the Mac's battery.

It finds the dongle by itself over USB, on the serial port the
[Keyboard Writer](https://github.com/russwinch/keyboard-writer) module adds,
and steps aside while Keyboard Writer is open. It needs no permissions.

## Install

    curl -fsSL https://raw.githubusercontent.com/russwinch/zmk-prospector-host/main/install.sh | sh

Then turn on **Open at login** in its menu. It offers new versions there
and updates itself.

## Build

    ./build.sh      # builds and installs into /Applications (needs Xcode's command line tools)
    swift test
