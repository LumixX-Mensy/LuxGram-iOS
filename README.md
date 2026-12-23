# LuxGram for iOS

![LuxGram](Telegram/Telegram-iOS/LuxViolet.alticon/LuxViolet@3x.png)

[ English | [Русский](README-RU.md) ]

LuxGram is an unofficial Telegram client. Everything in it is free and can be switched on in the settings. Only Telegram Stars cost money, they belong to Telegram itself.

Other versions: [Android](https://github.com/LumixX-Mensy/LuxGram-Android), [Windows](https://github.com/LumixX-Mensy/LuxGram-Desktop).

> **This version has never been run on an iPhone.** The author has no Mac. The code is written on top of Telegram for iOS 13.5 and still has to be built and tried. If you do that, please open an issue and tell what happened.

## Install

You need an iPhone with iOS 15 or later (iPhone 6s and newer), a computer for the first time only and an Apple ID, a free one will do. If the page [Releases](https://github.com/LumixX-Mensy/LuxGram-iOS/releases) is empty, there is no finished build yet.

**Once, on a Windows computer**

1. Install [iTunes from Apple](https://www.apple.com/itunes/download/win64): without it the computer does not see the iPhone.
2. Install [iloader](https://github.com/nab138/iloader/releases/latest). [SideStore](https://docs.sidestore.io/docs/installation/prerequisites) itself recommends it. Since 22 December 2026 Apple refuses the sign-in of iloader up to 2.4.5: error −29004. You need a newer one. Another way: take `LuxGram-iOS-….ipa` from the page Releases and install it with [Sideloadly](https://sideloadly.io), then SideStore is not needed.
3. Connect the iPhone with a cable and tap Trust on it.
4. Sign in to iloader with your Apple ID, choose the iPhone and press SideStore (Stable).

**On the iPhone**

1. Settings → General → VPN & Device Management: tap your Apple ID, then Trust.
2. Settings → Privacy & Security → Developer Mode (iOS 16 and later): turn it on. The iPhone restarts.
3. Install [LocalDevVPN](https://apps.apple.com/app/localdevvpn/id6755608044) from the App Store, open it and tap Connect.
4. Open SideStore, sign in with the same Apple ID and tap 7 DAYS on the tab My Apps.
5. On the tab Sources tap + and paste this address:

```
https://raw.githubusercontent.com/LumixX-Mensy/LuxGram-iOS/updates/apps.json
```

6. Tap LuxGram and install it. New versions appear in the same place.

With a free Apple ID the app has to be renewed every seven days: turn on LocalDevVPN, open SideStore and tap Refresh All. Apple does not deliver notifications to a closed app with a free Apple ID, so LuxGram looks for new messages itself when iOS allows it, and they come late. Widgets and the Share menu do not work in this build either.

## Features

**Privacy**

- Ghost mode: others do not see that you read a message, watched a story, are typing or are online. Each part has its own switch.
- Your phone number can be hidden inside the app, so that nobody sees it over your shoulder.
- Place and time of shooting, the phone model and the author's name are removed from photos and videos before they are sent. The picture and the sound are not recompressed.
- A question before a call, so that nobody is called by accident.

**Messages**

- Deleted messages stay in the chat with a mark. Edited messages keep their earlier versions.
- Text from protected groups and channels can be copied, and messages can be forwarded with the name of the author.
- The message menu is yours to arrange: tick the items you need and see at once what it will look like.
- Folder tags in the chat list work without a subscription.

**Appearance**

- Ten styles: Classic, Bright day, Night, Dark blue, Arctic, Hacker, Snowfall with falling snow, Sunset, GTA 6 and Liquid glass.
- An app icon in eight colors.

**Voice changer**

- Five voices for voice and video messages: child, girl, man, rough man and demon. The voice is chosen in the settings or with the mask button while you record.
- An artificial voice says your words, your own one isn't in the message at all, so no program can bring it back. The words, the accent and the manner of speaking stay: somebody who knows you well may guess by them.
- Everything happens on your device, the sound isn't sent anywhere for this.

**Video messages**

- The usual circle or a square with the whole frame, with a choice of size and quality.
- While you record you see the time, the resolution, the frame rate, the bitrate, the stabilization and the approximate size of the file.
- A brightness slider removes glare during the recording.

Everything is on one page: Settings → LuxGram settings.

## Building without a Mac

GitHub can build the app for you, for free.

1. Fork this repository.
2. Get your own `api_id` and `api_hash` at [my.telegram.org](https://my.telegram.org). There are no keys in this repository.
3. In your fork open Settings → Secrets and variables → Actions and add two secrets: `API_ID` and `API_HASH`.
4. Open Actions → Build → Run workflow. The finished `LuxGram.ipa` appears at the bottom of the page of the run.

The file is not signed by Apple. Put it on the phone with [AltStore](https://altstore.io), [SideStore](https://sidestore.io) or [Sideloadly](https://sideloadly.io) and your own Apple ID. With a free Apple ID the app has to be renewed every seven days, and Apple does not deliver notifications to a closed app.

## Building on a Mac

You need Xcode of the version from [versions.json](versions.json).

```
git clone --recursive -j8 https://github.com/LumixX-Mensy/LuxGram-iOS.git
cd LuxGram-iOS
cp build-system/luxgram-configuration.json ~/luxgram.json
```

Write your `api_id`, `api_hash`, `team_id` and a `bundle_id` of your own into `~/luxgram.json`, then make a project for Xcode:

```
python3 build-system/Make/Make.py \
    --cacheDir="$HOME/luxgram-cache" \
    generateProject \
    --configurationPath="$HOME/luxgram.json" \
    --xcodeManagedCodesigning
```

## Where the code of LuxGram is

- `submodules/TelegramCore/Sources/Lux` – settings, deleted messages, copying, the file cleaner
- `submodules/SettingsUI/Sources/Lux` – the settings page, the styles, the snow
- `submodules/TelegramUI/Sources/LuxContextMenu.swift` – the message menu
- `submodules/Camera/CameraNeo/Sources/LuxRoundVideo.swift` and `submodules/TelegramUI/Components/VideoMessageCameraScreen/Sources/LuxRecordingViews.swift` – video messages

## Based on

LuxGram is made from the open source code of [Telegram for iOS](https://github.com/TelegramMessenger/Telegram-iOS). Its authors have nothing to do with LuxGram and are not responsible for it.

## License

The code is available under GNU GPL version 2 or later, like Telegram for iOS. The licences of the libraries are in their folders.
