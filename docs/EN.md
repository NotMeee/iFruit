# iFruit for iPhone

[中文首页](../README.md) · [Screenshots](images/apps.jpg) · [Build and testing guide](DEVELOPMENT.md) · [Licenses](../THIRD_PARTY.md)

An independent SwiftUI phone simulation for portrait iPhones running iOS 16 or later. Explore a lock screen, home screen, reminders, recent apps and 14 connected tools. Calls, messaging, rides, payments, weather and health data are simulated in the app. There is no real dispatch or money transfer. The simulated lock screen provides no security.

![Home screen, reminders and lock screen on the iPhone 15 Pro simulator](images/handset.jpg)

## Run locally

Use a Mac with Xcode 16.4, an installed iPhone simulator, Git and Python 3.9 or later. Development and UI tests target Apple Silicon. The Core ML model is checked in directly. The setup script downloads and verifies MapLibre Native 6.25.0.

```bash
git clone https://github.com/NotMeee/iFruit.git
cd iFruit
./Tools/bootstrap.sh
open iFruit.xcodeproj
```

Select the **iFruit** scheme and an iPhone simulator, then press **⌘R**. No API key, signing identity or personal account is required for the simulator. If the download is unavailable, pass the path to the official [dynamic XCFramework ZIP](https://github.com/maplibre/maplibre-native/releases/tag/ios-v6.25.0) as the first argument to the setup script. Use your own development team and a unique bundle identifier on a physical device.

## First steps

Tap the gear on the last row and tap **语言** once to switch to English. The scanner UI remains in Chinese. Tap an icon to open it, hold to see its name, swipe down for reminders or up for recent apps. In an app, the middle bottom button returns home. The lower right lock on the desktop opens the simulated lock screen.

Try opening a missed call and switching to its conversation, posting a photo to the local feed, or checking a property purchase in the virtual ledger. The six static Swift modules are in [Modules](../Modules/). The other eight tools and the navigation shell are in [Phone](../Phone/).

## Privacy and testing

The demo runs offline by default with fictional data, illustrated avatars and an on-device model. New photos, chats and records persist locally. Grant camera and location access only if you want the related features. Enabling online maps can send searches, tile requests and coordinates to Apple or OpenFreeMap, Photon and OSRM services. Finished online trips discard geometry and hide place names by default. Active trips may contain precise location data. See [data handling](PRIVACY.md).

`./Tools/check-trips.sh` tests receipt privacy without a device or network. For the UI suite, run `./Tools/test.sh "$DEVICE" Core01 Simulator` with the ID of a fresh, booted arm64 simulator. Tests change local data. `./Tools/package.sh` builds an unsigned Release IPA locally. Use a valid signing identity and provisioning profile to install on hardware.

The original code is [MIT licensed](../LICENSE). Third-party media, software, model weights and trademarks retain their respective rights. This is an unofficial independent project with no affiliation with Rockstar Games, Take-Two Interactive or Apple.
