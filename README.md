# SpotifyBar

**EN:** A tiny Spotify mini player for the macOS menu bar: cover art, track and artist, previous / play-pause / next buttons.

**RU:** Маленький мини-плеер Spotify для верхней панели macOS: обложка, трек и исполнитель, кнопки «назад», «плей/пауза», «вперёд».

## Features / Функции

**EN**
- Cover art and scrolling title in the menu bar
- Large player on hover
- Previous, play/pause, next
- Volume, shuffle, repeat one song
- Add to / remove from Liked Songs (Premium, setup required)
- Skip hidden tracks automatically, restore them from the menu

**RU**
- Обложка и бегущая строка с названием в верхней панели
- Большой плеер при наведении
- Назад, плей/пауза, вперёд
- Громкость, перемешивание, повтор одной песни
- Добавить в избранное или убрать (нужен Premium и настройка)
- Автопропуск скрытых треков и их возврат через меню

## Install / Установка

```bash
xcode-select --install   # once / один раз
bash build.sh
```

**EN:** Allow the app to control Spotify when macOS asks. ⌘-drag the player to move it next to the notch. Hover to open the large player; right-click for the menu.

**RU:** Когда macOS спросит, разреши управление Spotify. Чтобы подвинуть плеер к вырезу, перетащи его с зажатой ⌘. Наведи курсор для большого плеера; правый клик открывает меню.

## Liked Songs / Избранное

**EN:** Requires Premium. Create an app at developer.spotify.com/dashboard (Web API), add redirect URI `http://127.0.0.1:8888/callback`, copy the Client ID, then press + in the player. "Hide" is local: the player just skips that track.

**RU:** Нужен Premium. Создай приложение на developer.spotify.com/dashboard (Web API), добавь redirect URI `http://127.0.0.1:8888/callback`, скопируй Client ID и нажми «+» в плеере. «Скрыть» работает локально: плеер просто пропускает этот трек.
