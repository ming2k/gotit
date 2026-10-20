# Developer Rules & Style Guides

> Before writing, modifying, or archiving any documentation, please read and follow the `docs/dev/documentation/style-guide.md` file in the project root.

## Architecture & Code Discipline

- Follow pure Flutter/Dart idioms and clean architecture principles.
- Avoid platform bridges or hacked implementations. Use standard Flutter packages (`sqflite`, `provider`, `flutter_secure_storage`, `flutter_math_fork`, `audioplayers`, `confetti`).
- Ensure all tests pass: `flutter test` and zero issues in `flutter analyze`.
- All manual verification procedures must follow `docs/dev/manual-testing.md`.
