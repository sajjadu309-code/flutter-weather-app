# Contributing to Flutter Weather App

Thanks for your interest in contributing! This is a small open-source project, and every improvement is welcome — bug fixes, new features, better UI, or documentation.

## How to contribute

1. Fork the repository.
2. Create a branch for your change: `git checkout -b feature/your-feature-name`.
3. Make your changes and test them (`flutter analyze` and `flutter test` should pass).
4. Commit with a clear message and open a pull request against `main`, describing what you changed and why.

## Guidelines

- Follow the existing code style. Run `dart format lib/` before committing.
- Keep changes focused: one feature or fix per pull request.
- If you add a feature, update the README if the user-facing behaviour changes.
- Do not commit API keys or secrets. The demo key in `lib/main.dart` is a placeholder — use your own OpenWeatherMap key for development.

## Reporting issues

Open an issue with a clear title, steps to reproduce, what you expected, and what happened instead. Screenshots help a lot for UI problems.
