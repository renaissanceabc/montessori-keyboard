# Montessori Keyboard for iOS

You need Xcode 27 and the tools from `mise install` at the repo root. Run `bun run ios:generate` from the repo root, then open `MontessoriKeyboard.xcworkspace`. Never commit the generated `.xcodeproj` or `.xcworkspace`.

| Target             | Product                                                               |
| ------------------ | --------------------------------------------------------------------- |
| MontessoriKeyboard | The companion app, `com.renaissance.montessorikeyboard`               |
| Keyboard           | The keyboard extension, `com.renaissance.montessorikeyboard.keyboard` |
| MontessoriCore     | Static framework, no UI                                               |
| MontessoriUI       | Static framework, the SwiftUI keyboard                                |
| CoreTests          | Swift Testing unit tests for MontessoriCore                           |
| KeyboardTests      | Swift Testing unit tests for MontessoriUI's state and key presses     |

The app and the keyboard share settings through the App Group `group.com.renaissance.montessorikeyboard`. To try the keyboard in the simulator, run the app, then add it in Settings, General, Keyboard, Keyboards.

Property tests draw random cases from a fixed seed (`Tests/Support/Property.swift`), and each suite names the fix it guards. The site does the same in `apps/site/test/fixes.test.tsx`.

Debug builds can open straight to one screen with a launch argument, such as `-screen settings`. The screens are listed in `Sources/App/DebugScreens.swift`.

## On your own device

The simulator needs no signing. To run on your own iPhone or iPad, set `developmentTeam` and `bundleIdPrefix` at the top of `Project.swift` to your own team and a prefix you own (the App Group follows the prefix), then generate again. Keep that change out of pull requests.

## TestFlight

For maintainers: contributors don't need any of this, and the workflow can't run from a fork. The `TestFlight` workflow archives the app and the keyboard, signs them with [match](https://docs.fastlane.tools/actions/match/), and uploads the build. It's manual: run it from the Actions tab, or `gh workflow run testflight.yml --ref develop`. It only runs from `develop` or `main`. Internal testers get the build once Apple finishes processing it, usually 5 to 15 minutes later. Each build number is the UTC time of the run (`202611171430`); the version is `marketingVersion` in `Project.swift`.

The lanes are in `fastlane/Fastfile`. `mise install` installs the Ruby they run on (the same as CI's), and `bundle install` here installs fastlane into `vendor/bundle`, never a system Ruby folder. Locally, `bundle exec fastlane release` does the same as the workflow, signed with your own keychain.

### One-time setup

1. In the [developer portal](https://developer.apple.com/account/resources/identifiers/list), register the App Group `group.com.renaissance.montessorikeyboard`, then the App IDs `com.renaissance.montessorikeyboard` and `com.renaissance.montessorikeyboard.keyboard`, each with App Groups on and that group selected. fastlane can't do this step: Apple's API can't assign an App Group, and signing in with an Apple ID fails for federated and passkey accounts.
2. In [App Store Connect](https://appstoreconnect.apple.com/apps), add a new iOS app: name Montessori Keyboard, bundle id `com.renaissance.montessorikeyboard`, SKU `montessorikeyboard`.
3. Run the `TestFlight` workflow with **lane** set to `setup`. It makes the App Store profiles in the match repo, signing in with the App Store Connect API key, never an Apple ID. Run it again only when you add a bundle id or capability, or when the certificate expires. The token in `MATCH_GIT_BASIC_AUTHORIZATION` needs write access to the match repo for this.

The workflow reads these GitHub Actions secrets. To run a lane on a Mac instead, export them (`APP_STORE_CONNECT_API_KEY_PATH` can point at the `.p8` file in place of the base64) and run `bundle exec fastlane setup` or `release` here.

| Secret                             | What it is                                                      |
| ---------------------------------- | --------------------------------------------------------------- |
| `MATCH_PASSWORD`                   | The match repo's passphrase                                     |
| `MATCH_GIT_BASIC_AUTHORIZATION`    | Base64 of `user:token` for a token that can read the match repo |
| `APP_STORE_CONNECT_API_KEY_ID`     | The App Store Connect API key's id                              |
| `APP_STORE_CONNECT_API_ISSUER_ID`  | Its issuer id                                                   |
| `APP_STORE_CONNECT_API_KEY_BASE64` | Base64 of the `.p8` key file                                    |

The match repo is set in `fastlane/Matchfile`. Set `MATCH_GIT_URL` to use another.

## Price

Montessori Keyboard is a paid download: $1.99 (USD), once. There are no in-app purchases, subscriptions or ads, so the app has no StoreKit code. The source stays MIT. The price lives only in App Store Connect, not in this repo or in fastlane, so changing it never needs a build. A maintainer sets it once:

1. In App Store Connect, under [Business](https://appstoreconnect.apple.com/business), the Account Holder accepts the **Paid Apps Agreement** and fills in its **tax forms** and **bank account**. Until the agreement is active, the app can only be priced free.
2. In the app's **Pricing and Availability**, set the base country to the United States and the price to **$1.99**. Apple fills in the other storefronts' prices from that.
3. Leave **In-App Purchases** empty, and leave the app out of Volume Purchase / Apple School Manager discounts unless Renaissance decides otherwise.

App copy never says "free": the app, the screenshots and the site say "open source" instead.

## App Store

The store listing lives in this repo, so a change to it is a pull request. `fastlane/metadata` holds the copy (name, subtitle, description, keywords, URLs, categories and the App Review notes), `fastlane/screenshots/en-US` the three iPhone (6.9-inch) and three iPad (13-inch) screenshots, and `fastlane/age_rating.json` the age rating answers. The screenshots are built in Stageshow from real simulator captures of a Debug build's `-screen` views (`pad`, `welcome`, `settings`): each is a caption in Allo Learner Bold over the capture in a device frame, rendered at the store's exact sizes as a JPEG with no alpha channel, because App Store Connect rejects screenshots that have one. [`fastlane/stageshow`](fastlane/stageshow/README.md) holds the scene and the steps to remake them. Run the `TestFlight` workflow with lane `metadata` to upload them all; App Store Connect then matches the repo. Lane `submit` does the same, attaches the newest processed build and sends it to App Review, so run it only after that build has been tested on a device.

The answers, and why:

| Question          | Answer                                                                                                      |
| ----------------- | ----------------------------------------------------------------------------------------------------------- |
| Age rating        | Every content question None, every feature question No: no web access, chat, ads, user content or purchases |
| Kids category     | Not in it (`kidsAgeBand` null). Apple won't let an app leave Kids once it's approved                        |
| Export compliance | No non-exempt encryption (`ITSAppUsesNonExemptEncryption` is false in the Info.plist)                       |
| Content rights    | Yes, third-party content with the rights to it: the Allo and Playwrite typefaces, under the SIL OFL         |
| App Privacy       | Data Not Collected                                                                                          |

A maintainer sets these by hand in App Store Connect, because the API key can't:

1. **App Privacy:** Get Started, then "No, we do not collect data from this app", then Publish.
2. **App Review contact phone**, in the version's App Review Information.
3. **EU Digital Services Act trader status**, under Business.
4. **Price**, as [Price](#price) says.
