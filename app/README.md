# UI and gesture prototype

Flutter 3.50.4 on top of `packages/stage_contract`, with made-up demo stages only.

```sh
cd app
flutter pub get --enforce-lockfile
flutter analyze
flutter test
bash tool/test_build_apk.sh   # tests the build script with a fake flutter
tool/build_apk.sh OUT_DIR     # APKs marked with their source commit
```

Progress is saved on the phone only, and cloud backup is off. Test builds are signed with the debug key. Nothing has been tried on a real device yet.
