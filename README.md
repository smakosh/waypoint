<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/waypoint-dark.png">
  <img src="docs/images/waypoint-light.png" width="100%" alt="Waypoint for Mac. The menu bar shows US, with New York selected in the list of Tailscale exit nodes.">
</picture>

<p align="center">
  <a href="#install"><strong>Install</strong></a> &nbsp; · &nbsp;
  <a href="#pick-a-route">Demo</a> &nbsp; · &nbsp;
  <a href="#how-it-works">How it works</a> &nbsp; · &nbsp;
  <a href="#troubleshooting">Troubleshooting</a> &nbsp; · &nbsp;
  <a href="CONTRIBUTING.md">Contribute</a>
</p>

**Waypoint** is a native Mac menu bar app for switching [Tailscale exit nodes](https://tailscale.com/docs/features/exit-nodes). Find a city, star the exits you use most and check which public IP a website sees. Tailscale handles the tunnel, so there’s no second VPN or extra account.

## Install

You need **macOS 14 or later**, **Xcode 26 or later** to build, and [Tailscale for Mac](https://tailscale.com/download/mac). Sign in to Tailscale and allow its VPN configuration.

```sh
git clone https://github.com/smakosh/waypoint.git
cd waypoint
make run
```

Look for the **location arrow** in the menu bar. To keep Waypoint in Applications, quit it, run `open .build` and drag `Waypoint.app` into Applications. The build is signed locally for your Mac. There are no third-party Swift packages to install.

### Where do the locations come from?

Waypoint shows the exit nodes on your Tailscale network. It doesn’t come with a list of servers.

| If you have… | Set it up once |
| --- | --- |
| A device in the location you want | [Configure it as an exit node](https://tailscale.com/docs/features/exit-nodes/configure), approve it in Tailscale and give this Mac access. Devices without a city appear by name. |
| No device there | Tailscale’s optional [Mullvad VPN add-on](https://tailscale.com/docs/features/exit-nodes/mullvad-exit-nodes) provides exit nodes in multiple countries. It’s paid, and an admin must enable access for this Mac. |

## Pick a route

1. **Find an exit.** Open Waypoint and search for a city, a device or a country. `US`, `USA` and `United States` all find US locations. Star a city to keep it near the top.
2. **Connect.** Click a row to route through that exit. If an online US exit is available, **Connect to US** picks one for you, preferring a starred location.
3. **Verify.** Click **Check via Cloudflare** to see the public IP and country Cloudflare reports. Click the address to copy it.
4. **Go back.** Click **Disconnect** to clear the exit node without leaving Tailscale. Quitting Waypoint by itself keeps the current route.

<details>
<summary><strong>Watch the 9-second demo</strong> · Star New York, connect, then return to the direct route</summary>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/menu-dark.gif">
    <img src="docs/images/menu-light.gif" width="380" alt="Waypoint demo using test data: star New York, choose Connect to US, then Disconnect to restore the direct route.">
  </picture>
</p>

The demo uses Waypoint’s test network. Your list comes from your own Tailscale account.

</details>

## How it works

Pick New York and Tailscale sends your Mac’s public internet traffic through the selected device there. Websites see the exit’s public IP. **Your traffic never passes through Waypoint.**

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/route-dark.png">
  <img src="docs/images/route-light.png" width="100%" alt="Your Mac sends traffic through an encrypted Tailscale tunnel to an exit node in New York. The exit connects to the website, which sees the exit’s IP address.">
</picture>

- **Discover.** [Tailscale.swift](Sources/Tailscale.swift) runs the local `tailscale status --json` command. [Tailnet.swift](Sources/Tailnet.swift) groups Mullvad servers by city and filters out expired or withdrawn exits.
- **Switch.** [Router.swift](Sources/Router.swift) checks that the selected device is still available, runs `tailscale set --exit-node=<ip>`, then reads the status again. Disconnect uses `tailscale set --exit-node=`.
- **Recover.** An exit can disappear while Tailscale still blocks traffic. If no selected peer is visible, Waypoint checks the exit settings in `tailscale debug prefs` locally. It keeps **Disconnect** available if the exit is missing or its settings can’t be verified.

### Privacy

Waypoint stores favorites locally. It has no analytics, backend or API keys. The [optional IP check](Sources/PublicIP.swift) sends one HTTPS request to [Cloudflare’s trace endpoint](https://developers.cloudflare.com/fundamentals/reference/cdn-cgi-endpoint/), which sees your public IP. Waypoint clears the result when you close the panel or switch routes. It does not save Tailscale’s preference output.

Use an exit you trust. It handles your internet traffic, just as your local network normally would.

## Troubleshooting

| What you see | What to do |
| --- | --- |
| **Add your first location** | Check that the exit is approved and this Mac has access. Press `⌘R` to refresh. |
| **System tunnel required** | Tailscale is in userspace proxy mode. Use the Mac VPN configuration or a system tunnel so other apps use the route too. |
| **Exit unavailable** or **Exit key expired** | Disconnect to restore your usual connection, or select another available exit. |
| **Exit active**, but a site still shows another region | Check the public IP, then reopen the site or app. An IP change doesn’t change GPS, account country or a service’s region rules. |

## Development

Waypoint uses SwiftUI and AppKit. Run `make test` to build the app, verify its signature and exercise the real CLI adapter against an [isolated client](Tests/client). The tests write light and dark snapshots to `.build/` without changing your Mac’s route. See [Contributing](CONTRIBUTING.md) and the [design notes](design_system/README.md).

## License

[MIT](LICENSE). The globe uses public-domain land outlines from [Natural Earth](https://www.naturalearthdata.com/about/terms-of-use/). Waypoint is an independent project, not affiliated with Tailscale, Mullvad or Cloudflare.
