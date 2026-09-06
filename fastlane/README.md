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

Capture App Store screenshots (all frames × both devices × nine localizations, or a slice via test:/device:/lang:)

### ios cards

```sh
[bundle exec] fastlane ios cards
```

Render the marketing card carousel (day 1 → mature → roster, both aspects) into marketing/cards/

### ios store_screenshots

```sh
[bundle exec] fastlane ios store_screenshots
```

Compose App Store-ready screenshots from the raw captures (all locales, or a slice via lang:/device:/frame:)

### ios web_screenshots

```sh
[bundle exec] fastlane ios web_screenshots
```

Render framed landing-page screenshots into the rjlabs.app repo and commit them (push:true to publish)

### ios metadata

```sh
[bundle exec] fastlane ios metadata
```

Upload App Store metadata + screenshots for the MARKETING_VERSION in Shared.xcconfig

### ios web_store_links

```sh
[bundle exec] fastlane ios web_store_links
```

Refresh the App Store links the landing pages use, from what the store serves now

### ios listing

```sh
[bundle exec] fastlane ios listing
```

Capture, compose and ship everything the captures feed: App Store frames, the landing pages, then the upload

----

This README.md is auto-generated and will be re-generated every time [_fastlane_](https://fastlane.tools) is run.

More information about _fastlane_ can be found on [fastlane.tools](https://fastlane.tools).

The documentation of _fastlane_ can be found on [docs.fastlane.tools](https://docs.fastlane.tools).
