# Security

Report a vulnerability privately: open the Security tab of the repository and
choose "Report a vulnerability" (private vulnerability reporting must be
enabled in the repository settings). Please do not open a public issue for it.

Include the commit, what you did, what happened and what you expected. Fixes
go to the `main` branch.

## Scope

In scope: anything that lets a web page, a tag in a music file, a search result
or another local user run code, read files or reach the Apple session.

Out of scope: the behaviour of Apple's, Google's or SoundCloud's own sites.

## What the code relies on

- The engine listens on a Unix socket readable by your user only.
- Its pages navigate only to https addresses on Apple's hosts. This does not
  filter the scripts, images or requests those pages load.
- Only the script the engine injects can report state and answers.
- TLS verification is never disabled.
- Programs are started with argument lists, never through a shell.

## Known limits

- CI actions are pinned by tag; pin by SHA before a release. The pip packages
  used in CI are not pinned either, except ruff.
- The sub-resources of Apple's pages are not filtered.
