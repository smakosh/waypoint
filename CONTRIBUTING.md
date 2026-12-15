# Contributing to Waypoint

Build with Xcode 26 or newer. The app uses SwiftUI and AppKit directly. There are no packages to resolve.

```sh
make test
```

`make test` builds and verifies the app, then runs the real command adapter against [a local stand-in for Tailscale](Tests/client). It does not switch your routes or perform a public IP check. Open `.build/` to inspect the light and dark snapshots. `make run`, on the other hand, launches the real app and can change your route when you pick a location.

## Sending a change

- **Routing:** add a failing scenario to `Tests/client` and exercise it in `Tests/Checks.swift`. Include what happens when a peer changes between listing and selection. A successful command alone is not proof that traffic switched.
- **Interface:** check both appearances, including the empty list and unavailable exit. Keep Disconnect accessible when traffic may be blocked.
- **Bug reports:** include your macOS and Tailscale versions, the steps to reproduce, and what you expected. Never post raw `status --json` or `debug prefs` output. Use invented device names and [documentation IP addresses](https://www.rfc-editor.org/rfc/rfc5737).

Keep pull requests focused. Tell reviewers what changed and how you verified it. For screenshots, use the test client rather than your personal network.
