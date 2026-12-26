<img src="assets/icon.png" alt="Bloodcast" width="80">

# Bloodcast

A small macOS launcher written in [Blood](https://github.com/anomalyco/blood), with native Liquid Glass. It opens apps, does quick math, keeps your clipboard history and runs your own commands. What you copy stays in memory, on your Mac.

## Install

The same Bloodcast.app runs on Apple silicon Macs with macOS 15 or later. It automatically uses Liquid Glass on macOS 26 and later and draws its own controls on macOS 15.

Version 0.1.1 predates this change and requires macOS 26 or later.

Download the zip from [Releases](https://github.com/ChloeVPin/Bloodcast/releases/latest), open it and move Bloodcast to Applications.

The app is not signed with an Apple certificate, so macOS blocks it the first time. Try to open it once, then choose Open Anyway in System Settings, Privacy & Security.

## Build from source

You need Apple's command line tools and Blood 0.0.23. Use the macOS 26 SDK or newer to include both appearances in one app. With an older SDK, Bloodcast draws its own controls on every supported version of macOS.

```sh
git clone https://github.com/ChloeVPin/Bloodcast
cd Bloodcast
./scripts/make-app.sh
cp -R dist/Bloodcast.app /Applications/
open /Applications/Bloodcast.app
```

## Usage

Press **Option+Space**, type a few letters, press **Return**. **Cmd+K** or a right click shows what else you can do with a result.

<img src="docs/screenshot.png" alt="Bloodcast with the menu of an app open" width="480">

## Documentation

[Guide](docs/guide.md) · [Architecture](docs/architecture.md) · [Changelog](CHANGELOG.md) · [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md)

## License

[MIT](LICENSE). Icons, and the bolt in the logo, by [IconMCP](https://iconmcp.com), also [MIT](THIRD_PARTY.md). Inspired by [Tinycast](https://github.com/abue-ammar/tinycast), with [no shared code or assets](docs/tinycast-study.md) and no affiliation.
