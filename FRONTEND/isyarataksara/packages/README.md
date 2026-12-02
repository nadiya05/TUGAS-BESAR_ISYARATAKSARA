# Local Android plugin compatibility

`flutter_tts` is vendored from upstream version 4.2.5 because its published Android Gradle file still applies the Kotlin Gradle Plugin. The local copy changes only its Android Gradle configuration to use AGP's built-in Kotlin support; Dart, iOS, macOS, Windows, and web plugin sources are unchanged.

When upgrading `flutter_tts`, preserve this Android build migration or replace the path dependency once upstream adopts built-in Kotlin.
