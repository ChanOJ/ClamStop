# Contributing

Thank you for helping. Sleep Steward is a small project: please open an issue or an idea before a large
change, so that we can agree on it first.

- **Bugs**: [Issues](https://github.com/ChanOJ/SleepSteward/issues). The app fills one for you:
  Diagnostics tab > **Report on GitHub…**.
- **Ideas**: [Discussions > Ideas](https://github.com/ChanOJ/SleepSteward/discussions/categories/ideas).
- **Security issues**: never in public, see [SECURITY.md](SECURITY.md).

## Pull requests

1. Build and test as in the README, [Build from source](docs/building.md).
2. Read [docs/architecture.md](docs/architecture.md) for the part you change.
3. Every UI string change carries its translations in all six languages (`scripts/localization.py`
   reports missing ones; terms in [docs/localization.md](docs/localization.md)).
4. Write in English, with neutral, inclusive wording.

Before opening the pull request, check that it carries, in the same change (the pull request
template lists these; [AGENTS.md](AGENTS.md) has the details):

- the translations of every new or changed string;
- the section of `docs/architecture.md` for the feature, and any fact found in
  `docs/macos-behavior.md`;
- the UI test plans in `docs/test-plans/` when what a window shows changes;
- a note in the pull request when the About tagline changes: the website (ChanOJ/SleepSteward-site)
  takes it at the next release.

The check **Build, test, package** must pass; [docs/testing.md](docs/testing.md) says what runs
when. By contributing, you agree that your work is published under the [MIT license](LICENSE).
