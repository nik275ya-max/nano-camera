# Nano Camera

Android-приложение на Flutter: снимает, хранит снимки и (опционально) обрабатывает
их через **Nano Banana 3** (`nano-banana-3`) на [plusvibeapi.ru](https://plusvibeapi.ru/).

## Возможности

- Полноэкранный предпросмотр камеры, вспышка (off / auto / torch), смена
  фронтальной и основной камеры.
- Снимок автоматически сохраняется в локальном хранилище приложения и в системную
  галерею (альбом `NanoCamera`).
- Локальная галерея с отбором, просмотром, удалением и повторным сохранением в
  системную галерею.
- **AI-генерация** (по желанию): после съёмки кадр отправляется в Nano Banana 3
  с сохранённым промптом, сохраняется только обработанный результат. В этом режиме
  приложение не показывает дополнительных уведомлений/диалогов.
- Если AI-генерация выключена или API-ключ не задан — работает обычная съёмка.

## Настройки

- **API-ключ PlusVibe**: каждый пользователь вводит свой ключ в настройках.
  Ключ хранится локально в `flutter_secure_storage` и никуда не вшивается в
  приложение.
- **AI-генерация**: переключатель + поле промпта (сохраняется и применяется к
  каждому снимку).

API:
- Создание задачи: `POST https://plusvibeapi.ru/api/media/generate`
  (`model: nano-banana-3`, исходное изображение в `opts.input_base64`).
- Опрос: `GET https://plusvibeapi.ru/api/media/jobs/{jobId}` каждые 3 секунды.
- Баланс: `GET https://plusvibeapi.ru/v1/balance`.

## Запуск

```bash
flutter pub get
flutter run -d <android-device>
```

## Сборка APK

```bash
flutter build apk --release --target-platform android-arm64
# результат: build/app/outputs/flutter-apk/app-release.apk
```

Чтобы в APK попали библиотеки только одной архитектуры, задайте её в
`android/gradle.properties`:

```properties
nanoCamera.abi=arm64-v8a
```

Значение — список ABI через запятую (например `arm64-v8a,armeabi-v7a`).
Если строки нет, собирается универсальный APK со всеми архитектурами.
`ndk.abiFilters` в этом проекте не срабатывает для `.so` внутри AAR-плагинов,
поэтому архитектуры отфильтровываются через `packaging.jniLibs.excludes` в
`android/app/build.gradle.kts`.

Если сборка падает с ошибкой нехватки памяти (`ninja: fatal: CreateProcess`),
собирайте только 64-битную версию (arm64) и используйте настройки из
`android/gradle.properties`.

В `pubspec.yaml` закреплены `path_provider_foundation: 2.5.1` и
`path_provider_android: 2.2.23` (через `dependency_overrides`). Более новые
версии тянут пакеты `objective_c` и `jni` с native build-хуками, из-за которых
Android-сборка компилирует C++ и скачивает NDK без необходимости.

## Структура

```
lib/
├── main.dart                     # точка входа, загрузка настроек
├── app.dart                      # MaterialApp
├── app_scope.dart                # доступ к сервисам из любого экрана
├── config/                       # адреса API, тема
├── data/                         # api-клиент, фото, настройки
└── features/
    ├── camera/                   # камера и съёмка
    ├── photo/                    # просмотр снимка
    ├── gallery/                  # локальная галерея
    └── settings/                 # ключ, AI-генерация, промпт, баланс
```

## Примечания

- Подпись сборки — отладочный ключ из шаблона Flutter (`signingConfig = debug`),
  для установки на телефон и раздачи «напрямую» этого достаточно; для Google
  Play нужен собственный release-keystore.
- Для работы AI-генерации нужен интернет и положительный баланс PlusVibe.
