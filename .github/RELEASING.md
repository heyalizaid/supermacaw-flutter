# Releasing SuperMacaw for Flutter

The pub.dev package name is `supermacaw`. This repository also supports pinned Git installs. The GitHub Release and pub.dev upload have separate permissions. Pushing a tag makes it installable via Git even if registry publishing is disabled.

## Test the candidate

Synchronize the version in `pubspec.yaml`, `android/build.gradle`, `ios/supermacaw.podspec`, `example/pubspec.yaml`, README, changelog and agent instructions. In a clean checkout run the commands below using the same Flutter version as CI.

```sh
flutter pub get
dart format --output=none --set-exit-if-changed lib test example/lib tool
flutter analyze
flutter test
flutter pub publish --dry-run
```

Read the full archive listing. Confirm it contains the public plugin, examples, tests, documentation and license. Reject credentials, private contact details, signing material, caches or backend code. Keep the CI directory excluded by `.pubignore`. Run the native example jobs and test on devices before customer rollout.

## Protect the release path

Restrict changes to `main`, release tags and `.github/workflows` to trusted maintainers. Use a tag ruleset that limits creation and blocks updates and deletion. Require a reviewed change for the release commit. [Create a GitHub environment](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments) called `release` with required reviewers and release tags only. Disable bypass and self-review when a second reviewer is available.

CI runs with read-only repository access. The preflight checks package metadata, the license, changelog order and common credential patterns. Tag builds must point to a commit on `main`. Review the files yourself as well. Automated checks cannot identify every kind of private data.

## Approve a GitHub release

1. Pick a new numeric `major.minor.patch` version. Increment the patch for fixes, the minor for compatible additions and the major for incompatible API changes. During the 0.x beta, call out breaking changes and migration steps explicitly.
2. Add a new `## X.Y.Z` section at the top of `CHANGELOG.md` with at least one bullet. Update the version in the README and the agent instructions. Run `python3 .github/check_release.py --tag X.Y.Z` with the intended version.
3. Review the passing CI run on the exact release commit. To create a GitHub Release, set the repository Actions variable `RELEASE_APPROVED_TAG` to the approved version before pushing its tag. Leave it unset for Git-only distribution.
4. Push a single new numeric tag, for example `0.1.2`, with no prefix. Never move an existing tag. A GitHub Release, if requested, requires the protected environment approval. Review the tag and commit before approving it.
5. Verify the release page and a fresh consumer installation. Clear the approval variable. Rerunning a completed GitHub release leaves existing release notes untouched. Manual workflow dispatch runs checks only.

## First pub.dev upload

[Pub.dev requires a first manual publication](https://dart.dev/tools/pub/automated-publishing) before it supports GitHub Actions. Keep `PUB_DEV_PUBLISH_ENABLED` and `PUB_DEV_APPROVED_TAG` unset. Confirm package availability, account ownership and distribution rights. Read the [publishing policy](https://pub.dev/policy). Published versions are normally permanent.

From a clean checkout of the exact approved tag, rerun the dry run. The authorized account holder can then run `flutter pub publish`, review the file list, confirm the package, version and destination, and complete Google authentication. Use the existing individual account. Pub.dev labels an individual uploader as unverified. A verified publisher transfer is a separate decision. Never share the account email, authorization URLs, OAuth codes or credentials in logs, chat or Actions secrets.

Confirm that the published package links to this repository and lists the intended SDK license. Install the first registry version in an empty application using `flutter pub add supermacaw:0.1.2`. Check the lockfile and build both targets before updating public installation status.

## Future pub.dev uploads

1. Configure a second protected GitHub environment named `pub.dev` with required reviewers and only approved release tags.
2. In the package's pub.dev Admin settings, enable GitHub Actions publishing for `heyalizaid/supermacaw-flutter`. Select `{{version}}` as the tag pattern and require the `pub.dev` environment. This requirement binds the short-lived OpenID Connect identity to that environment.
3. Set the repository Actions variable `PUB_DEV_PUBLISH_ENABLED` to `true` after the trusted publisher is configured. Set `PUB_DEV_APPROVED_TAG` to the exact next version before creating its tag. No registry password or long-lived token is required.
4. Review the successful tag tests, package listing and intended Git commit before approving the pub.dev environment. The pinned Dart team workflow validates and packages the selected source, then publishes with an ephemeral token.
5. Check pub.dev's audit log and install the exact version in an empty app. Clear `PUB_DEV_APPROVED_TAG`. For a failed upload, first check whether the version already exists. Retry the original authorized tag run only if it was never published. Do not move the tag or overwrite published versions.
