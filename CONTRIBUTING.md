# Contributing

Issues and pull requests are welcome.

## Before you open a pull request

1. Run `swift test`. All tests must pass.
2. Put decision logic in `SahiCore` and add a test for it. The app stays thin.
3. Do not add anything that needs root or a background helper.
4. Write every user-facing string in both languages with `tr("عربي", "English")`. Use plain, everyday words.

## Build

```bash
swift test
scripts/build.sh
```

`scripts/build.sh` signs with the first Apple Development certificate it finds. Set `SAHI_IDENTITY` to use another one.
