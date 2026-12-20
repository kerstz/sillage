# Security

Report a vulnerability privately: open the Security tab of the repository and
choose "Report a vulnerability". Please do not open a public issue for it.

Include the commit, what you did, what happened and what you expected. Fixes
go to the `main` branch.

## Scope

In scope: anything that lets a web page, a tag in a music file, a search result
or another local user run code, read files or reach the Apple session.

Out of scope: the behaviour of Apple's, Google's or SoundCloud's own sites.

## What the code relies on

- The engine listens on a Unix socket readable by your user only.
- Its window loads https pages on Apple's hosts and refuses the rest.
- TLS verification is never disabled.
- Programs are started with argument lists, never through a shell.
