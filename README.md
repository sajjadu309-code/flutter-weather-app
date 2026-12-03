# 🌦️ Flutter Weather App

![Flutter](https://img.shields.io/badge/Flutter-3.47+-02569B?logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-3.13+-0175C2?logo=dart&logoColor=white)
![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20iOS%20%7C%20Web-blue)
![License](https://img.shields.io/badge/License-MIT-green)

A modern, good-looking weather app built with Flutter. Check the current weather, hourly forecast and 5-day forecast for any city in the world — including every Pakistani city.

## 📸 Screenshots

| Home | 5-Day Forecast |
| --- | --- |
| ![Home](screenshots/home.png) | ![5-Day Forecast](screenshots/forecast.png) |

## ✨ Features

- 🔍 Search any city (e.g. Karachi, Lahore, Islamabad, Hunza)
- 🌡️ Current temperature with a large, elegant display, feels-like, high / low
- 🕐 Hourly forecast strip (next 24 hours)
- 📅 5-day forecast with Apple Weather-style temperature range bars
- 💧 Humidity, wind speed, pressure, visibility, sunrise & sunset
- 🎨 Dynamic gradient backgrounds that change with the weather (sunny, rainy, cloudy, snowy, haze)
- ✨ Glassmorphism cards, Poppins typography, smooth animations

## 🛠️ Tech stack

- **Flutter** 3.47+ / **Dart** 3.13+
- `material_ui` (Material 3), `google_fonts` (Poppins), `http`, `intl`
- **Data:** OpenWeatherMap Current Weather + 5-Day Forecast APIs

## 🚀 Getting started

### Prerequisites

- Flutter SDK 3.47 or newer (Dart 3.13+)
- A free OpenWeatherMap API key — get one at https://openweathermap.org/api

### Run

```bash
git clone https://github.com/sajjadu309-code/flutter-weather-app.git
cd flutter-weather-app
flutter pub get
flutter run -d chrome
```

On Windows, enable Developer Mode first if Flutter asks for symlink support:

```text
start ms-settings:developers
```

### Build the Android APK

```bash
flutter build apk --release
```

The APK is created at `build/app/outputs/flutter-apk/app-release.apk`. The Android manifest already includes the `INTERNET` permission, which a release APK needs for the weather API calls.

### 🔑 API key

The demo key lives in `lib/main.dart` (top of the file, `apiKey`). Replace it with your own OpenWeatherMap key for your own use.

## 📁 Project structure

```text
lib/
  main.dart            # Whole app: models, API service, home + forecast screens
android/ ios/ web/    # Platform folders (Flutter template)
windows/ macos/ linux/
screenshots/          # README screenshots
```

## 🤝 Contributing

Contributions are welcome! See [CONTRIBUTING.md](CONTRIBUTING.md) for how to get started.

## 📄 License

This project is licensed under the MIT License — see the [LICENSE](LICENSE) file for details.
