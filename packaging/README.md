# Vector Fall playtest distribution

## Build the desktop clients

Install the Godot 4.5 standard editor and its **4.5.stable** export templates via **Editor → Manage Export Templates**. Run the following from the checkout with Python 3.9 or newer. Set `--godot` to the editor executable on your system.

```sh
python packaging/build.py export --godot /path/to/godot
```

To rebuild one platform, append `--platform windows`, `--platform linux`, or `--platform macos`. The export script stages fresh, separate OS depots under `build/content`. Use a POSIX host for staging the final Linux and macOS depots so executable permissions are retained. Stock macOS exports use ad hoc signing. Set the publisher's bundle ID, signing identity, and notarization options in the macOS preset for a signed public build. [Godot macOS export guide](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_macos.html)

The **Build Vector Fall playtest** manual GitHub Actions workflow downloads the matching official editor and templates, exports all three platforms, and boots each client headlessly on its native OS. Download the `vector-fall-depots` artifact after all launch jobs pass. Extract its tarball into the checkout's `build` directory to restore the depot layout and permissions.

Raise `config/version` in `project.godot` for every build you give to players. Only matching versions can play together. Each depot carries the Steam libraries and `Third-party-licenses.txt`; the export fails if a Steam library is missing.

## Configure the Steam Playtest

Set `app_id` under `[steam]` in `project.godot` to the child Playtest application's ID. Steam also supplies it when it launches the game.

In the base game's **Associated Packages & DLC**, create the child Playtest application. In its Steamworks settings, create three OS-filtered depots and include them in the developer and playtester packages. Publish the configuration. Under **Installation → General Installation**, create these OS-specific launch entries. The executable path is relative to the installed game directory. [Steam Playtest setup](https://partner.steamgames.com/doc/features/playtest) · [SteamPipe app and depot configuration](https://partner.steamgames.com/doc/sdk/uploading)

| Depot | OS filter | Executable |
| --- | --- | --- |
| Windows x86-64 | Windows | `VectorFall.exe` |
| Linux x86-64 | Linux + SteamOS | `VectorFall.x86_64` |
| macOS universal | macOS | `VectorFall.app` |

Generate the SteamPipe scripts using the actual numeric IDs from the child Playtest application. The argument names in angle brackets below represent the four values to substitute.

```sh
python packaging/build.py manifests --app <playtest-app-id> --windows <windows-depot-id> --linux <linux-depot-id> --macos <macos-depot-id>
```

Leave out the option for any platform you are not releasing yet. The generator checks for each chosen launcher and its game pack. It writes a local `build/steam/preview.vdf`, an uploadable `build/steam/app.vdf`, and one mapping per depot. Using the Steamworks SDK ContentBuilder's SteamCMD, log in with the build account. Run these in the interactive SteamCMD prompt, substituting full paths on the upload host.

```text
login BUILD_ACCOUNT
run_app_build "/absolute/path/to/build/steam/preview.vdf"
run_app_build "/absolute/path/to/build/steam/app.vdf"
quit
```

Inspect the preview in `build/steam-cache` before running the upload. In **SteamPipe → Builds**, select the uploaded build for the internal test branch. On each desktop OS, sign in with a tester account entitled to the Playtest, select the branch, install from the Library, launch a host and join from another machine. Check the display, input, and match controls on native hardware. Release the approved Playtest build to its intended branch, complete its library assets and review, set the Playtest to playable, and grant access to the testing cohort. [Uploading and setting builds live](https://partner.steamgames.com/doc/sdk/uploading) · [Playtest review and access](https://partner.steamgames.com/doc/features/playtest)
