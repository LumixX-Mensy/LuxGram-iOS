# LuxGram для iOS

![LuxGram](Telegram/Telegram-iOS/LuxViolet.alticon/LuxViolet@3x.png)

[ [English](README.md) | Русский ]

LuxGram – неофициальный клиент Telegram. Всё в нём бесплатно и включается в настройках. Денег стоят только звёзды Telegram, они принадлежат самому Telegram.

Другие версии: [Android](https://github.com/LumixX-Mensy/LuxGram-Android), [Windows](https://github.com/LumixX-Mensy/LuxGram-Desktop).

> **Эту версию ещё ни разу не запускали на айфоне.** У автора нет мака. Код написан поверх Telegram для iOS 13.5, его ещё нужно собрать и проверить. Если ты это сделаешь, открой issue и расскажи, что получилось.

## Что умеет

**Приватность**

- Режим призрака: другие не видят, что ты прочитал сообщение, посмотрел историю, печатаешь или в сети. У каждой части свой переключатель.
- Свой номер телефона можно скрыть внутри программы, чтобы его не увидели через плечо.
- Из фото и видео перед отправкой убираются место и время съёмки, модель телефона и имя автора. Картинка и звук не пережимаются.
- Вопрос перед звонком, чтобы не позвонить случайно.

**Сообщения**

- Удалённые сообщения остаются в чате с пометкой. У изменённых сохраняются прежние версии.
- Из защищённых групп и каналов можно копировать текст и пересылать сообщения с именем автора.
- Меню сообщения настраивается: отмечаешь нужные пункты и сразу видишь, как оно будет выглядеть.
- Теги папок в списке чатов работают без подписки.

**Внешний вид**

- Десять стилей: «Классика», «Светлый день», «Ночь», «Тёмно-синий», «Арктика», «Хакер», «Снежок» с падающим снегом, «Закат», «GTA 6» и «Жидкое стекло».
- Значок программы в восьми цветах.

**Видеосообщения**

- Обычный кружок или квадрат с полным кадром, размер и качество на выбор.
- Во время записи видны время, разрешение, частота кадров, битрейт, стабилизация и примерный вес файла.
- Ползунок яркости убирает засветы прямо во время записи.

Всё это на одной странице: Настройки → Настройки LuxGram.

## Как собрать без мака

GitHub соберёт программу бесплатно.

1. Сделай форк этого репозитория.
2. Получи свои `api_id` и `api_hash` на [my.telegram.org](https://my.telegram.org). В этом репозитории ключей нет.
3. В своём форке открой Settings → Secrets and variables → Actions и добавь два секрета: `API_ID` и `API_HASH`.
4. Открой Actions → Build → Run workflow. Готовый `LuxGram.ipa` появится внизу страницы запуска.

Файл не подписан Apple. На телефон его ставят через [AltStore](https://altstore.io), [SideStore](https://sidestore.io) или [Sideloadly](https://sideloadly.io) со своим Apple ID. С бесплатным Apple ID программу нужно обновлять каждые семь дней, а уведомления в закрытую программу Apple не доставляет.

## Как собрать на маке

Нужен Xcode той версии, что указана в [versions.json](versions.json).

```
git clone --recursive -j8 https://github.com/LumixX-Mensy/LuxGram-iOS.git
cd LuxGram-iOS
cp build-system/luxgram-configuration.json ~/luxgram.json
```

Впиши в `~/luxgram.json` свои `api_id`, `api_hash`, `team_id` и свой `bundle_id`, потом создай проект для Xcode:

```
python3 build-system/Make/Make.py \
    --cacheDir="$HOME/luxgram-cache" \
    generateProject \
    --configurationPath="$HOME/luxgram.json" \
    --xcodeManagedCodesigning
```

## Где код LuxGram

- `submodules/TelegramCore/Sources/Lux` – настройки, удалённые сообщения, копирование, очистка файлов
- `submodules/SettingsUI/Sources/Lux` – страница настроек, стили, снег
- `submodules/TelegramUI/Sources/LuxContextMenu.swift` – меню сообщения
- `submodules/Camera/CameraNeo/Sources/LuxRoundVideo.swift` и `submodules/TelegramUI/Components/VideoMessageCameraScreen/Sources/LuxRecordingViews.swift` – видеосообщения

## На чём основано

LuxGram сделан из открытого кода [Telegram для iOS](https://github.com/TelegramMessenger/Telegram-iOS). Его авторы не имеют отношения к LuxGram и не отвечают за него.

## Лицензия

Код доступен по GNU GPL версии 2 или новее, как и Telegram для iOS. Лицензии библиотек лежат в их папках.
