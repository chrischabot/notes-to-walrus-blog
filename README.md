# Notes Publisher

Notes Publisher is a macOS prototype for publishing a folder from Apple Notes as a blog on [Walrus Sites](https://docs.wal.app/), a web hosting system built on Walrus storage and the Sui blockchain. Putting a site on Walrus normally means installing the `sui`, `walrus` and `site-builder` command-line tools and looking after a wallet's private key, which is a lot to ask of someone who only wants to publish what they have written. This app is aimed at people who already write in Notes: you choose a folder, it renders the notes as a site styled after iCloud Notes, and Sign in with Apple gives you a Sui wallet with no seed phrase or browser extension.

Reading a folder, previewing the site and signing in are built and connected in the app, but the last step is not finished: the Publish button runs the whole pipeline, and a publish cannot complete yet for the reasons under [Current state](#current-state). For developers the project is also a worked example of zkLogin in a native Mac app, and [blog.md](blog.md) documents the Apple, Enoki and signing setup in full.

## How it works

Apple Notes has no public API, so the app drives it with AppleScript through `osascript`, which is why it runs only on macOS. Each note comes back with its title, HTML body and dates. `HTMLGenerator` moves images embedded in those bodies out to content-hashed files and writes a single `index.html` holding every note, with a sidebar grouped by date, search and light and dark themes, along with a `ws-resources.json` describing the site's name, routes and cache headers. The Preview button renders a similar page locally in a web view.

The wallet is a [zkLogin](https://docs.sui.io/concepts/cryptography/zklogin) address from [Enoki](https://docs.enoki.mystenlabs.com/). The app generates an ephemeral Ed25519 key, gets a nonce for it from Enoki, passes that nonce to Sign in with Apple and exchanges the identity token Apple returns for a Sui address, keeping the session in the Keychain.

That wallet shapes the rest of the design. The official command-line tools expect a private key on disk, while zkLogin offers only a short-lived key and a zero-knowledge proof, so they cannot sign for it. The app therefore bundles Node.js and runs two scripts as child processes, passing JSON as an argument and reading JSON from stdout. `walrus-sites-sdk`, a TypeScript implementation of the publishing steps written for this project, indexes the site, uploads it through a Walrus publisher's HTTP API and builds the Sui transaction that creates the site object. `sui-bridge.js` then uses `@mysten/sui` to sign that transaction with the ephemeral key and a proof from Enoki, and submits it.

## Current state

Publishing stops in the SDK. In a built app, its entry point compares `import.meta.url` with its script path to decide whether it was launched directly, and the space in `Notes Publisher.app` makes that comparison fail, so every SDK command exits silently and the app reports `SDK command produced empty output`. Past that, `build-create-tx` calls `Transaction.build()` with neither a sender nor a Sui client, which throws `Missing transaction sender` before anything is signed.

A finished publish would still need somewhere to be served from. The app builds an address from the site's object ID, but the Walrus Foundation's public portal, `wal.app`, [serves only Mainnet sites linked to a SuiNS name, and there is no public Testnet portal](https://docs.wal.app/docs/sites/portals/mainnet-testnet). A Testnet site needs a local or self-hosted portal. A Mainnet site can use `wal.app` with a SuiNS name, or a local or self-hosted portal without one. Mainnet also needs a paid Enoki plan and a working publisher, since the configured host, `publisher.walrus.space`, did not resolve when this was written.

## Try it

You need macOS 14 or later and Xcode 16 or later. Reading notes and previewing do not touch the wallet, so the quickest way to see the app needs no accounts and no signing:

1. In Apple Notes, create a folder called `Blog` and add a few notes. The first line of each note becomes its title.
2. Build and open an unsigned copy. The clone is large because Node.js binaries for both Mac architectures are committed.

   ```bash
   git clone https://github.com/chrischabot/notes-to-walrus-blog.git
   cd notes-to-walrus-blog
   xcodebuild -project NotesPublisher.xcodeproj -target NotesPublisher CODE_SIGNING_ALLOWED=NO build
   open "build/Debug/Notes Publisher.app"
   ```

3. Allow the app to control Notes when macOS asks, then click **Preview**.

## Set up the wallet

Sign in with Apple needs a paid Apple Developer membership, an Enoki project of your own and a signed build, which is why this path uses Xcode rather than `swift build`: an unsigned executable fails with `ASAuthorizationError 1000`. For a native app the identity token's audience is the bundle ID, and Enoki rejects any bundle ID its project does not allow, so you need your own ID and key rather than the ones committed here. [blog.md](blog.md) covers each step in detail; in short:

1. In the Apple Developer portal, create an App ID with Sign in with Apple enabled, and a Services ID with the domain `api.enoki.mystenlabs.com` and the return URL `https://api.enoki.mystenlabs.com/v1/zklogin/callback/apple`.
2. In the [Enoki portal](https://portal.enoki.mystenlabs.com), create a project, add Apple as an auth provider, and add your bundle ID, not the Services ID, as an allowed client ID.
3. Set `apiKey` in `Shared/Services/Auth/EnokiService.swift` to your project's public key, and replace `com.chrischabot.notespublisher` with your bundle ID in the target's build settings, `project.yml` and `macOS/Info.plist`.
4. Replace `macOS/NotesPublisher.entitlements` with the property list under [Commands in CLAUDE.md](CLAUDE.md#commands), using your bundle ID in its keychain group. The committed copy has lost its XML tags and is not valid, and `xcodegen generate` clears the file, so restore it after regenerating the project as well.
5. Install the Node.js dependencies and build the SDK, which **Get WAL** and **Publish** run through. You need Node.js 18 or later with npm. `node_modules/` and `dist/` are not committed, and the build copies `Resources/CLI` into the app bundle, so do this before building the app:

   ```bash
   (cd Resources/CLI/scripts && npm install)
   (cd Resources/CLI/scripts/walrus-sites-sdk && npm install && npm run build)
   ```

6. Run `open NotesPublisher.xcodeproj`, select your team under Signing & Capabilities and press Cmd+R.

## Using the app

The window has Wallet, Notes and Publish panels beside the preview.

- **Change Folder** lists the folders in your default Notes account. Every note in the selected folder goes into the site, so keep anything private out of it.
- **Sign In** in the toolbar creates the wallet. On Testnet, **Get SUI** opens the faucet and **Get WAL** swaps 0.5 SUI for WAL through the Walrus Testnet exchange.
- **Publish** stays disabled until the wallet holds at least 0.01 SUI and 0.1 WAL. It requests storage for five Walrus epochs, about five days on Testnet and ten weeks on Mainnet.
- The gear icon opens Settings for the blog title, author name and network: Local, Testnet or Mainnet, with Testnet the default. Changing network signs you out and reconfigures Enoki for the selected network.

To restyle the published site, edit `styles.css` in `~/Library/Application Support/NotesPublisher/Templates/`, which the app creates when you publish or open the Output folder from Settings. Page markup comes from `HTMLGenerator.swift`; nothing reads the `index.html` and `note.html` files written beside the stylesheet, and Preview has its own embedded styles, so it will not show your changes.

## Troubleshooting

- `AppleScript execution failed`: allow the app under System Settings > Privacy & Security > Automation, and check that the selected folder exists in your default Notes account.
- `No notes found in the selected folder`: add a note to the folder or choose another with **Change Folder**.
- `ASAuthorizationError 1000`: the build is unsigned, or its team or Sign in with Apple entitlement is missing.
- `Invalid client ID` from Enoki: add your bundle ID, not the Services ID, to the project's allowed client IDs.

To watch the app's logs:

```bash
log stream --predicate 'subsystem == "com.walrus.notes-publisher"' --level debug
```

## Development

The Xcode project is generated from `project.yml` with [XcodeGen](https://github.com/yonaskolb/XcodeGen), so run `xcodegen generate` after changing that file and then restore the entitlements. `Scripts/download_binaries.sh` refreshes the bundled Node.js, and `Scripts/sign_binaries.sh` signs it as a post-build step.

The SDK can be built, tested and called on its own. There is no Swift test target.

```bash
cd Resources/CLI/scripts/walrus-sites-sdk
npm install
npm run build
npm test
node dist/index.js help --params '{}'
```

To follow the live publishing path, start at `publish()` in `Shared/ViewModels/DashboardViewModel.swift`, which calls `SitePublisherServiceV2`. `SitePublisherService`, `PublishingCoordinator` and `SiteBuilderService` are earlier approaches.

Further reading in this repository:

- [blog.md](blog.md): Sign in with Apple, Enoki zkLogin and transaction signing in a native macOS app.
- [walrus-sites-implementation.md](walrus-sites-implementation.md): how Walrus Sites publishing works.
- [walrus-sites-sdk.md](Resources/CLI/scripts/walrus-sites-sdk/walrus-sites-sdk.md): the SDK's commands and API.
- [app-design.md](app-design.md) and [html-design.md](html-design.md): design specifications for the app and the generated site.

The [Sui documentation](https://docs.sui.io/) covers the chain itself.

## Project background

- [Notes Publisher project overview](https://chabot.dev/projects/#notes-to-walrus-blog) on Chris Chabot’s site.

## License

MIT.

The app bundles Node.js (MIT) and depends on `@mysten/sui` (Apache-2.0), `@noble/hashes` and `@noble/ed25519` (MIT) and `minimatch` (ISC). The publishing SDK is based on an analysis of the [Walrus Sites repository](https://github.com/MystenLabs/walrus-sites) by Mysten Labs, whose Move contract it targets. `Shared/Resources/site-builder`, a Mysten Labs binary under Apache-2.0, is left over from an earlier approach and is not part of the app's build. Notices for bundled components are in [Resources/CLI/LICENSES](Resources/CLI/LICENSES).
