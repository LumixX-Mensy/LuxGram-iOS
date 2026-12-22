# LuxGram for iOS

![LuxGram](Telegram/Telegram-iOS/LuxViolet.alticon/LuxViolet@3x.png)

[ English | [Русский](README-RU.md) ]

LuxGram is an unofficial Telegram client. Everything in it is free and can be switched on in the settings. Only Telegram Stars cost money, they belong to Telegram itself.

Other versions: [Android](https://github.com/LumixX-Mensy/LuxGram-Android), [Windows](https://github.com/LumixX-Mensy/LuxGram-Desktop).

> **This version has never been run on an iPhone.** The author has no Mac. The code is written on top of Telegram for iOS 13.5 and still has to be built and tried. If you do that, please open an issue and tell what happened.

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
