# Security Policy

This is an unofficial, community-maintained project. Not affiliated with,
endorsed by, or sponsored by Anthropic.

## Reporting a Vulnerability

Please report security issues **privately** — do not open a public issue.

Preferred: use GitHub's private vulnerability reporting
([Security tab → Report a vulnerability](https://github.com/minhnhut0602/claude-switch/security/advisories/new)).

Alternatively, email **minhnhut0602@gmail.com** with:

- A description of the issue and its impact
- Steps to reproduce
- Affected version / commit

You'll get an acknowledgement as soon as possible. Once a fix is available,
the report will be disclosed publicly with credit (unless you prefer to remain
anonymous).

## Scope

This tool launches the locally installed `Claude.app` with per-profile
`--user-data-dir` paths. It does not bundle, patch, or redistribute Claude, and
handles no credentials or network traffic itself. Reports about the Claude
Desktop app should go to Anthropic, not here.
