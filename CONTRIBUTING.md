# Contribution Guidelines

**Note:** If these contribution guidelines are not followed your issue or PR might be closed, so
please read these instructions carefully.


## Do I need to open an issue first?

Usually not. If you intend to open a PR yourself, you can go straight to the PR, there is no need
to first open an issue for it. Describe the problem and the solution in the PR description instead.

An issue is needed when:

- You have found a bug or have an idea that you don't intend to work on yourself.
- The change is big, like a larger new feature or a breaking change to the API.
- The change needs to be discussed before it is implemented, for example when it's not clear if it
  aligns with the direction of the project or if there are several ways to solve it.

If you are unsure, feel free to ask on [Discord] first.


## Working on an existing issue

If you want to work on something that already has an issue, check that the issue isn't assigned to
anyone before you start. If it's unassigned, comment on the issue and wait for a maintainer to
assign it to you. Issues that are already assigned are not open for other contributors. If an
assigned issue has seen no activity from its assignee for a long time, you can comment on it and ask
a maintainer to reassign it to you.

This avoids several people doing the same work, and PRs for issues that are assigned to someone
else might be closed.


## Contribution types


### Bug Reports

- If you find a bug that you don't intend to fix yourself, please report it using
  [Github issues].
  - First check if there is not already an issue for it; duplicated issues will be closed.


### Bug Fix

- If you'd like to submit a fix for a bug, please read the [How To](#how-to-contribute) for how to
   send a Pull Request.
- You don't need to open an issue before sending a fix, you can describe the bug directly in the
   PR.
- If there is already an open issue, ask to have it assigned to you before you start, as described
   in [Working on an existing issue](#working-on-an-existing-issue).
- Write `Fixes #xxxx` in your PR text, where xxxx is the issue number (if there is one).
- Include a test that isolates the bug and verifies that it was fixed.


### New Features

- If you'd like to add a feature to the library that doesn't already exist, feel free to describe
   the feature in a new [GitHub issue].
  - You can also join us on [Discord] to discuss some initials thoughts.
- Smaller features can be sent directly as a PR, without opening an issue first.
- For bigger features, please open an issue and wait for feedback from the project maintainers
   before spending too much time writing the code. In some cases, enhancements may not align well
   with the project's future development direction.
- Implement the code for the new feature and please read the [How To](#how-to-contribute).


### Documentation & Miscellaneous

- If you have suggestions for improvements to the documentation, tutorial or examples (or something
   else), we would love to hear about it.
- You can either describe your suggestion in a [GitHub issue], or implement the changes directly
   and send a PR, please read the [How To](#how-to-contribute).


## How To Contribute


### Requirements

For a contribution to be accepted:

- Follow the [Style Guide] when writing the code;
- Format the code using `dart format .`;
- Lint the code with `melos analyze`;
- Check that all tests pass: `melos test` (after
  `dart pub global activate very_good_cli`);
- Documentation should always be updated or added (if applicable);
- Examples should always be updated or added (if applicable);
- Tests should always be updated or added (if applicable) -- check the [Test writing guide] for
  more details;
- The PR title should start with a [conventional commit] prefix (`feat:`, `fix:` etc);
- The commits and the PR description shouldn't contain any AI attribution, see
  [Using AI tools](#using-ai-tools).

If the contribution doesn't meet these criteria, a maintainer will discuss it with you on the issue
or PR. You can still continue to add more commits to the branch you have sent the Pull Request from
and it will be automatically reflected in the PR.


### Using AI tools

You are welcome to use AI tools when contributing to Flame, the same requirements apply to your
contribution no matter how it was written.

What we don't want is AI attribution cluttering the git history. Don't include `Co-authored-by`
trailers or "Generated with" footers for AI tools in your commits or in the PR description, and
don't commit with an AI tool as the author. This is checked by the CI, which will tell you what has
to be removed.


## Fork the repository

- If it is a bigger change that needs to be discussed, first of all
   [file a bug or feature report][GitHub issue], so that we can discuss what direction to follow.
   For smaller changes you can skip this step and go directly to the PR.
- [Fork the project][fork guide] on GitHub.
- Clone the forked repository to your local development machine
   (e.g. `git clone git@github.com:<YOUR_GITHUB_USER>/flame.git`).


### Environment Setup

Flame is setup to run with the most recent `stable` version of Flutter, so make sure your version
matches that:

```shell
flutter channel stable
```

Also, Flame uses [Melos] to manage the project and dependencies.

To install Melos, run the following command from your terminal:

```shell
flutter pub global activate melos
```

Next, at the root of your locally cloned repository bootstrap the projects dependencies:

```shell
melos bootstrap
```

The bootstrap command locally links all dependencies within the project without having to
provide manual [`dependency_overrides`][pubspec doc]. This allows all
plugins, examples and tests to build from the local clone project. You should only need to run this
command once.

> You do not need to run `flutter pub get` once bootstrap has been completed.


#### CSpell

If you want to run the spellchecker locally, you will have to install
[cspell](https://github.com/streetsidesoftware/cspell/tree/main/packages/cspell);
you can do so using npm or yarn:

```bash
npm install -g cspell
```

Then you can run it using the provided script:

```bash
./scripts/cspell-run.sh
```


#### Markdown Lint

If you want to lint the markdown files you have to install
[markdownlint-cli](https://github.com/igorshubovych/markdownlint-cli) and once that is installed
(check the CI pinned version in case there are divergences) you can run `melos markdown-check` to
check if the markdown follows the rules. Some markdown linting errors can be automatically fixed
with `melos markdown-fix`.

Note that, sadly, a particularly laborious rule, MD013, [does not provide an auto-fix
option](https://github.com/DavidAnson/markdownlint/issues/535). However, you can use other tools to
circumvent this. For example, the extension [Rewrap](https://stkb.github.io/Rewrap/) for VSCode, when
[configured with](https://stkb.github.io/Rewrap/configuration/) `rewrap.wrappingColumn=100`, will do
the trick for you.


### Performing changes

- Create a new local branch from `main` (e.g. `git checkout -b my-new-feature`)
- Make your changes (try to split them up with one PR per feature/fix).
- When committing your changes, make sure that each commit message is clear
 (e.g. `git commit -m 'Take in an optional Camera as a parameter to FlameGame'`).
- Push your new branch to your own fork into the same remote branch
 (e.g. `git push origin my-username.my-new-feature`, replace `origin` if you use another remote.)


### Breaking changes

When doing breaking changes a deprecation tag should be added when possible and contain a message
that conveys to the user what which version that the deprecated method/field will be removed in and
what method they should use instead to perform the task. The version specified should be at least
two versions after the current one, such that there will be at least one stable release where the
users get to see the deprecation warning and in the version after that (or a later version) the
deprecated entity should be removed.

Example (if the current version is v1.3.0):

```dart
@Deprecated('Will be removed in v1.5.0, use nonDeprecatedFeature() instead')
void deprecatedFeature() {}
```


### Open a pull request

Go to the [pull request page of Flame][PRs] and in the top
of the page it will ask you if you want to open a pull request from your newly created branch.

The title of the pull request should start with a [conventional commit] type.

Allowed types are:

- `fix:` -- patches a bug and is not a new feature;
- `feat:` -- introduces a new feature;
- `docs:` -- updates or adds documentation or examples;
- `test:` -- updates or adds tests;
- `refactor:` -- refactors code but doesn't introduce any changes or additions to the public API;
- `perf:` -- code change that improves performance;
- `build:` -- code change that affects the build system or external dependencies;
- `ci:` -- changes to the CI configuration files and scripts;
- `chore:` -- other changes that don't modify source or test files;
- `revert:` -- reverts a previous commit.

If you introduce a **breaking change** the conventional commit type MUST end with an exclamation
mark (e.g. `feat!: Remove the position argument from PositionComponent`).

The sentence of the commit (after the `:`) should start with a verb in the present tense; as a rule
of thumb, think that the commit message will complete the sentence "This commit will ...".
For example, "Add support for ..." or "Fix bug with ...".

Examples of PR titles:

- feat: Component.childrenFactory can be used to set up a global ComponentSet factory
- fix: Avoid infinite loop in `FlameGame`
- docs: Add a `JoystickComponent` example
- docs: Improve the Mandarin README
- test: Add infinity test for `MoveEffect.to`
- refactor: Optimize the structure of the game loop


## Maintainers

These instructions are for the maintainers of Flame.


### Merging a pull request

When merging a pull request, make sure that the title of the merge commit has the correct
conventional commit tag and a descriptive title. This is extra important since sometimes the title
of the PR doesn't reflect what GitHub defaults to for the merge commit title (if the title has been
changed during the life time of the PR for example).

All the default text should be removed from the commit message and the PR description and the
instructions from the "Migration instruction" (if the PR is breaking) should be copied into the
commit message.


### Creating a release

There are a few things to think about when doing a release:

- Search through the codebase for `@Deprecated` methods/fields and remove the ones that are marked
   for removal in the version that you are intending to release.
- Create a PR containing the changes for removing the deprecated entities.
- Run `melos version -V <package1>:<version> -V <package2>:<version>` for Melos to generate
   `CHANGELOG.md` files.
- Go through the PRs with breaking changes and add migration documentation to the changelog.
   There should be migration docs on each PR, if they haven't been copied to the commit message.
- Run `melos publish` to make sure that there aren't any problems with any of the packages and make
   sure that all the versions are correct.
- Once you are satisfied with the result of the dry run, run `melos publish --no-dry-run`
- Create a PR containing the updated changelog and `pubspec.yaml` files.


[GitHub issue]: https://github.com/flame-engine/flame/issues
[GitHub issues]: https://github.com/flame-engine/flame/issues
[PRs]: https://github.com/flame-engine/flame/pulls
[fork guide]: https://docs.github.com/en/get-started/quickstart/contributing-to-projects
[Discord]: https://discord.com/invite/pxrBmy4
[Melos]: https://github.com/invertase/melos
[pubspec doc]: https://dart.dev/tools/pub/pubspec
[conventional commit]: https://www.conventionalcommits.org
[style guide]: https://docs.flame-engine.org/main/development/style_guide
[test writing guide]: https://docs.flame-engine.org/main/development/testing_guide
