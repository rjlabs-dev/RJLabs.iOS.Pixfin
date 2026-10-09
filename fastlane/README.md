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

Make the App Store assets: capture the screenshots, record the preview's takes, render both through the studio (all of it, or a slice via test:/take:/device:/lang:)

### ios web_screenshots

```sh
[bundle exec] fastlane ios web_screenshots
```

Render the landing pages' screenshots into the rjlabs.app repo through the studio, and commit them (push:true to publish)

### ios metadata

```sh
[bundle exec] fastlane ios metadata
```

Upload App Store metadata, screenshots and App Previews for the MARKETING_VERSION in Shared.xcconfig, then the creative assets (stage_only:true stages them and stops)

### ios web_store_links

```sh
[bundle exec] fastlane ios web_store_links
```

Refresh the App Store links the landing pages use, from what the store serves now

### ios listing

```sh
[bundle exec] fastlane ios listing
```

Make every App Store asset and upload it: the screenshots, previews and creative assets (screenshots), the landing pages' screenshots (web_screenshots), then the copy with them (metadata)

----

This README.md is auto-generated and will be re-generated every time [_fastlane_](https://fastlane.tools) is run.

More information about _fastlane_ can be found on [fastlane.tools](https://fastlane.tools).

The documentation of _fastlane_ can be found on [docs.fastlane.tools](https://docs.fastlane.tools).
