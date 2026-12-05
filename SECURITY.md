# Security policy

## Supported versions

Security fixes go into the latest release only.

## Reporting a vulnerability

Please do **not** open a public issue for a security problem.

Report it privately through GitHub instead: open the repository's **Security** tab and choose
**Report a vulnerability**.

Please include the steps to reproduce, the impact you expect, and your macOS and Money
versions. You can expect a first reply within a week. Once a fix is released, you will be
credited in the release notes unless you prefer not to be.

## Scope

Money is a sandboxed macOS app with Hardened Runtime. It talks only to the rate sources
listed in the README, or to a custom archive server the user sets. Relevant reports include:

- API keys leaking out of the Keychain, into logs, or into request URLs that get logged;
- a rate source or custom archive response that can crash Money or make it show a wrong
  rate as current;
- the widget or the `sk-misia-money://` link handler doing anything other than showing a pair;
- entitlements broader than the app needs.

Rate accuracy at the source, and the availability of third-party rate services, are not
security issues; please report those as normal issues.
