# LuxGram для iOS

![LuxGram](Telegram/Telegram-iOS/LuxViolet.alticon/LuxViolet@3x.png)

[ [English](README.md) | Русский ]

LuxGram – неофициальный клиент Telegram. Всё в нём бесплатно и включается в настройках. Денег стоят только звёзды Telegram, они принадлежат самому Telegram.

Другие версии: [Android](https://github.com/LumixX-Mensy/LuxGram-Android), [Windows](https://github.com/LumixX-Mensy/LuxGram-Desktop).

> **Эту версию ещё ни разу не запускали на айфоне.** У автора нет мака. Код написан поверх Telegram для iOS 13.5, его ещё нужно собрать и проверить. Если ты это сделаешь, открой issue и расскажи, что получилось.

## Поставить

Нужны iPhone с iOS 15 или новее (iPhone 6s и все новее), компьютер на один раз и Apple ID, подойдёт бесплатный. Если на странице [Releases](https://github.com/LumixX-Mensy/LuxGram-iOS/releases) пусто, готовой сборки ещё нет.

**Один раз на компьютере с Windows**

1. Поставь [iTunes с сайта Apple](https://www.apple.com/itunes/download/win64): без него компьютер не видит iPhone.
2. Поставь [iloader](https://github.com/nab138/iloader/releases/latest). Эту программу советует сам [SideStore](https://docs.sidestore.io/docs/installation/prerequisites). С 22 декабря 2026 Apple не пускает в Apple ID через iloader до версии 2.4.5 включительно: ошибка −29004. Нужна версия новее. Другой путь: скачай `LuxGram-iOS-….ipa` со страницы Releases и поставь его через [Sideloadly](https://sideloadly.io), тогда SideStore не нужен.
3. Подключи iPhone кабелем и нажми на нём «Доверять».
4. В iloader войди в Apple ID, выбери iPhone и нажми «SideStore (Стабильная)».

**На iPhone**

1. Настройки → Основные → VPN и управление устройством: нажми на свой Apple ID и «Доверять».
2. Настройки → Конфиденциальность и безопасность → «Режим разработчика» (iOS 16 и новее): включи. iPhone перезагрузится.
3. Поставь [LocalDevVPN](https://apps.apple.com/app/localdevvpn/id6755608044) из App Store, открой его и нажми Connect.
4. Открой SideStore, войди в тот же Apple ID, на вкладке My Apps нажми «7 DAYS».
5. На вкладке Sources нажми «+» и вставь адрес:

```
https://raw.githubusercontent.com/LumixX-Mensy/LuxGram-iOS/updates/apps.json
```

6. Нажми на LuxGram и поставь его. Новые версии потом появятся там же.

С бесплатным Apple ID программу нужно продлевать раз в семь дней: включи LocalDevVPN, открой SideStore и нажми Refresh All. Уведомления в закрытую программу с бесплатным Apple ID не приходят, это ограничение Apple. Виджеты и меню «Поделиться» в этой сборке тоже не работают.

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

**Подмена голоса**

- Пять голосов для голосовых и кружков: ребёнок, девушка, мужчина, грубый мужчина и демон. Голос выбирается в настройках или кнопкой с маской во время записи.
- Твои слова произносит искусственный голос, твоего в сообщении нет совсем, поэтому никакая программа его не вернёт. Слова, акцент и манера говорить остаются: по ним близкий человек может догадаться.
- Всё происходит на твоём устройстве, звук для этого никуда не отправляется.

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
