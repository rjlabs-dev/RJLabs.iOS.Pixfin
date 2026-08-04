fastlane documentation
----

# Installation

Make sure you have the latest version of the Xcode command line tools installed:

```sh
xcode-select --install
```

For _fastlane_ installation instructions, see [Installing _fastlane_](https://docs.fastlane.tools/#installing-fastlane)

# Available Actions

## iOS

### ios beta

```sh
[bundle exec] fastlane ios beta
```

Build a Release archive, upload to TestFlight, then commit the build-number bump on success

### ios screenshots

```sh
[bundle exec] fastlane ios screenshots
```

Capture App Store screenshots (iPhone 6.9" + iPad 13", en-US) from the ScreenshotUITests UI tests

### ios cards

```sh
[bundle exec] fastlane ios cards
```

Render the marketing card carousel (day 1 → mature → roster, both aspects) into marketing/cards/

### ios clips

```sh
[bundle exec] fastlane ios clips
```

Record marketing video clips (scripted screen-recordings from VideoUITests) into marketing/clips/

----

This README.md is auto-generated and will be re-generated every time [_fastlane_](https://fastlane.tools) is run.

More information about _fastlane_ can be found on [fastlane.tools](https://fastlane.tools).

The documentation of _fastlane_ can be found on [docs.fastlane.tools](https://docs.fastlane.tools).
