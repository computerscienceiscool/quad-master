# 050 Platform runners and publisher identity

## Problem
The repository has no `windows/`, `android/`, `ios/`, `web/`, `linux/` or `macos/` folder. Only the Dart code and the unit tests exist, so the app has never run on a device. Generating the runners requires identity values that only JJ can choose.

## Decided by JJ (2026-12-10)
- Publisher and company name: GameShoutOut
- Support email: support@gameshoutout.com
- Privacy email: privacy@gameshoutout.com
- Product page: gameshoutout.com/quadmaster
- Privacy policy page: gameshoutout.com/quadmaster-privacy
- Support page: gameshoutout.com/quadmaster-support

- Application ID (2026-12-11): `com.gameshoutout.quadmaster` on every platform. iOS app group: `group.com.gameshoutout.quadmaster`. The ID is permanent once the app is published on Google Play or the App Store.
- Kindle range (2026-12-11): Fire OS 8 and newer (Android 11, API 30). Fire OS 5 is not supported. Android minSdk stays 23 for phones.

## Waiting on JJ
- Windows notification identity (041): flutter_local_notifications 19.5 needs an app name, an AppUserModelID and a GUID for `WindowsInitializationSettings`.

## Status (2026-12-11)
- `windows/` was created with CompanyName "GameShoutOut", ProductName "Quad Master", the window title "Quad Master" and a single-instance guard: a second launch focuses the running window and exits. Data lives in `%APPDATA%\GameShoutOut\Quad Master`. It has not been built yet, since this machine has no Windows toolchain.
- The other runners can now be created with the application ID above.

## Notes for creating the runners
- Windows: no reverse-DNS ID is needed. The runner's `Runner.rc` CompanyName and ProductName also name the app data folder (`%APPDATA%\<CompanyName>\<ProductName>`) that path_provider returns.
- `flutter create .` adds `test/widget_test.dart` referencing `MyApp`, which does not exist in this app; delete it.
- Android (095): AGP 8.6 or newer (Gradle 8.7+), core library desugaring with desugar_jdk_libs, ndkVersion 27.0.12077973, and ScheduledNotificationReceiver, ScheduledNotificationBootReceiver and RECEIVE_BOOT_COMPLETED in AndroidManifest.xml as the flutter_local_notifications README shows.
- The pages above must be live before any store submission; both stores reject a privacy policy link that does not load.
