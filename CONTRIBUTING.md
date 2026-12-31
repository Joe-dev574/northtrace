# Contributing to NorthTrace

Thanks for helping with NorthTrace. Bug fixes, documentation improvements, and well-discussed features are welcome.

## Getting started

Follow the [README](README.md) to build the apps and packages. Search existing [issues](https://github.com/Joe-dev574/north_trace/issues) before opening a new one. For a large change, open an issue first so we can agree on the approach. Report security issues privately through [SECURITY.md](SECURITY.md).

## Making changes

1. Create a branch from `main`.
2. Follow the architecture and coding rules in [AGENTS.md](AGENTS.md). Put shared code in a local package, use semantic text styles, and discuss new third-party dependencies before adding them.
3. Add or update tests. Swift Testing is used for unit tests. Tests must not open the real database, and issues and tests must not contain personal notes or exports.
4. Update the in-app help in `Packages/Core/Sources/Core/Help/` when user-visible behavior changes.
5. Run the tests for the packages you changed. This repository's workflow and `main` branch are authoritative for contributors; the maintainer's private notes and older Helix project mentioned in AGENTS.md are not required.

```bash
for package in Design Core Editor Connector; do
  swift build --package-path "Packages/$package" &&
  swift test --package-path "Packages/$package"
done
```

Keep pull requests focused and use clear, small commits. Check that CloudKit schema changes follow the rules in AGENTS.md.

## Contributor license agreement

By submitting a contribution, including code, documentation, or assets, you agree to the following:

1. You keep the copyright to your contribution. You certify that it is your original work or that you have the right to submit it.
2. You license your contribution to everyone under the [GNU General Public License v3.0](LICENSE).
3. You also grant Joseph DeWeese, and his successors to the NorthTrace project, a perpetual, worldwide, non-exclusive, irrevocable, royalty-free license to use, reproduce, modify, distribute, and sublicense your contribution under any license. This includes distributing it in the official NorthTrace apps through the Mac App Store and the App Store, and granting any patent rights you hold that are necessary to do so.

This additional grant is needed because a plain [Developer Certificate of Origin](https://developercertificate.org/) sign-off only certifies where a contribution came from. The grant lets the maintainer continue to distribute the official apps, including through Apple's app stores. Everyone else receives the project under GPLv3.

Sign off each commit to record your agreement:

```bash
git commit -s -m "Describe the change"
```

This adds a `Signed-off-by` line with your Git name and email. You can use your GitHub noreply email address to keep a personal email private. Also check the confirmation box in the pull request template.

## Code of conduct

Please follow the [Code of Conduct](CODE_OF_CONDUCT.md).
