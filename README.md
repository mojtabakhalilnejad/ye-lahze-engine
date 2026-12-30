# ye-lahze-engine

Stage contract, validator and solver for a small puzzle game (pure Dart), and a Flutter prototype of its screen in `app/`.

A stage is plain JSON: objects with a finite set of states, actions that change them, and a win condition. The validator visits every reachable world and reports unsolvable stages, dead ends and ambiguous touches. The format is described in [docs/STAGE_CONTRACT.md](docs/STAGE_CONTRACT.md).

The pack in `example/` is made-up demo data. Game content is not part of this repository.

## Run

Needs Dart 3.14.

```sh
cd packages/stage_contract
dart pub get --enforce-lockfile
dart test
dart run bin/validate.dart example
```

The app is described in [app/README.md](app/README.md).

## License

No license has been chosen for the code yet, so all rights are reserved. The Vazirmatn font in `app/assets/fonts` is under the SIL Open Font License, see `OFL.txt` there.
