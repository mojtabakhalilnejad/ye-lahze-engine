# UI and gesture prototype

Flutter 3.50.4 on top of `packages/stage_contract`, with made-up demo stages only.

```sh
cd app
flutter pub get --enforce-lockfile
flutter analyze
flutter test
flutter build apk --release --split-per-abi --target-platform android-arm64
```

Test builds are signed with the debug key. Nothing has been tried on a real device yet.
