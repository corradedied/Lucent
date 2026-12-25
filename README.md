<img width="2172" height="724" alt="lucent_banner_bg" src="https://github.com/user-attachments/assets/3101db32-3e6c-4a37-b575-be4cd79cbebd" />

Lucent is a customizable Roblox UI library focused on a modern glass/glassmorphism-inspired appearance, smooth animations, expandable vertical navigation, and independently managed interface components.

Designed with modularity and maintainability in mind, Lucent makes it possible to build feature-rich interfaces without having to manage everything inside one massive script.

## Preview

See the [screenshot gallery](docs/gallery.md) for the window, themes, icon sources and more.

## Installation

Load the library first, then create the window from one options table. Every option is optional.

```lua
local Lucent = loadstring(game:HttpGet("https://raw.githubusercontent.com/corradedied/Lucent/main/src/init.lua"), "=Lucent")()

local window = Lucent:CreateNavigation({
	Title = "Lucent",
	Subtitle = "My script",
	Logo = nil, -- nil = built-in logo, false = none, or any icon source
	Compact = false, -- true = icons only in the core window (no title, subtitle or tab names)
	ToggleKey = Enum.KeyCode.RightShift,
	Blur = true, -- background blur while the menu is open
	Theme = { Accent = Color3.fromRGB(104, 196, 255) },
})

local tab = window:CreateTab({ Name = "Combat", Icon = Lucent.Assets.Path("lucent_logo.png"), IconTint = false })
```

Loading the library creates nothing; `Lucent:CreateNavigation` builds the core window and returns it, so `window` is the
window itself (`window:Hide()`, `window:SetTitle(...)`, `window.VisibleChanged`, `window:GetTab(...)`, ...). There is one
navigation window at a time: calling `CreateNavigation` again replaces the previous one. `Lucent:GetNavigation()` returns
the current one and `Lucent:Destroy()` removes it.

### First run, then local

Lucent installs itself. The first time it loads, a loading panel at the top of the screen shows the modules and images
being downloaded into the `LucentLib` folder of your executor workspace: the percentage, the estimated time left and the
file being downloaded. Every later load reads that folder with `readfile`, so there is no HTTP request for the modules.
Lucent installs the new files the same way when its version changes.

### Developing Lucent

Set `shared.LucentDev` **before** the `loadstring` call and Lucent will load straight from your local Lucent repository in the
workspace (via `readfile`).

```lua
-- Use one of these two lines:
shared.LucentDev = true           -- the Lucent files are in the "lucent" folder of the workspace
shared.LucentDev = "my-lucent"    -- the Lucent files are in another workspace folder (here "my-lucent")

-- Then load init.lua from that same folder ("lucent" when LucentDev is true). Folder names are case-sensitive
-- on some systems, so the folder you set here, the folder on disk and the path below must all be spelled the same.
local Lucent = loadstring(readfile("lucent/src/init.lua"), "=Lucent")()
```

While it's on, Lucent also keeps `manifest.json` (the list of files the installer downloads) up to date; commit it with
your changes. `tools/QualityBenchmark.lua` measures what `Lucent:SetQuality("Low")` saves on your computer. `tools/PreviewLoading.lua` shows the loading panel as a user sees it on a first run. Leave `shared.LucentDev`
unset in anything you hand to other people.

`Example.lua` in the repository root demonstrates the options and APIs the library currently has.

## Project structure

| Path                                      | Responsibility                                     |
| ----------------------------------------- | -------------------------------------------------- |
| `src/Core`                                | Main window, tabs, navigation, and window behavior |
| `src/Elements`                            | Components: `Label`, `Divider`, `Button`, `Toggle`, `Input`, `Slider`, `Dropdown`, `KeyPicker`, `Colorpicker`, `DependencyBox`, `Image`, `Settings`, `Dialog`, and `Notification` |
| `src/Systems`                             | Animation, acrylic effects, themes, cleanup, installer and loading panel |
| `src/Systems/Effects`                     | Native Roblox effects: `UIBlur`, `ParticleEmitter2D`, and inset `UIShadow` |
| `src/Assets`                              | Icon resolution, bundled images, executor file helpers |
| `manifest.json`                           | The files the installer downloads (generated)       |
| `tools`                                   | Manifest generator and loading panel preview        |
| `assets`                                  | Bundled images, including the Lucent logo           |
| `Example.lua`                             | Runnable example demonstrating the current API     |
| `README.md`, `CHANGELOG.md`, `CONTRIBUTING.md` | Project documentation                         |

## Runtime compatibility

- Lucent is designed for supported Roblox executor environments.
- Some functionality depends on environment-specific APIs, including filesystem access and interface parenting methods. Availability varies between environments.
- The library uses supported fallbacks where possible rather than assuming every executor contains identical functionality.
- Installing requires `readfile`, `writefile`, `isfile`, `makefolder` and `isfolder`; without them Lucent downloads its modules on every load-causing significantly longer load times.
- Images (bundled logo and glows, local and downloaded icons) need `getcustomasset` (plus `writefile` for URLs); without it a lettered badge is used.

## Development principles

Lucent follows a few core design principles:

- **Modularity:** Each system should have a clear responsibility.
- **Consistency:** Components should share common styling, animation, and behavior conventions.
- **Maintainability:** Avoid unnecessary duplication and tightly coupled components.
- **Extensibility:** Make it straightforward to introduce new components and systems.
- **Performance:** Avoid unnecessary connections, instances, and repeated calculations.

## Inspirations

Lucent is its own project, with its own design and its own code. The work below inspired it, but Lucent is not a copy, fork or port of any of it, and it is not affiliated with or endorsed by the people and companies named here.

- [Vape V4 for Roblox](https://7granddadpgn.github.io/) by @7granddad
- [Vape V4 for Minecraft](http://vape.gg/) by Manthe (Manthe Industries, LLC)
- [Liquid Glass](https://developer.apple.com/documentation/technologyoverviews/liquid-glass) by [Apple Inc.](https://www.apple.com/), with design led by [Alan Dye](https://en.wikipedia.org/wiki/Alan_Dye)
- [Obsidian](https://github.com/deividcomsono/Obsidian) by [@deividcomsono](https://github.com/deividcomsono/) and [mstudio45](https://mstudio45.com/)
- [Cascade](https://cascadeui.github.io/Cascade/) by [@biggaboy212](https://github.com/biggaboy212)
- [Linoria](https://github.com/violin-suzutsuki/LinoriaLib/tree/main) by [@violin-suzutsuki](https://github.com/violin-suzutsuki/)
- The [Rule of Modularity](https://www.catb.org/~esr/writings/taoup/html/) from *The Art of Unix Programming* by Eric S. Raymond

### How Lucent follows the Rule of Modularity

The [Rule of Modularity](https://www.catb.org/~esr/writings/taoup/html/) says to build simple parts that connect through clean interfaces. In Lucent, that means:

- **One job per folder.** Window logic (`src/Core`), UI controls (`src/Elements`), visual and runtime helpers (`src/Systems`) and icon loading (`src/Assets`) are kept apart.
- **A small public interface.** Scripts create windows and tabs through `Lucent:CreateNavigation` and `window:CreateTab`, and never have to write the animation, blur or workspace installer code themselves.
- **Independent components.** `Toggle`, `Slider`, `Dropdown`, `Dialog`, `Notification` and the other elements are managed separately, which keeps Lucent from becoming one giant library script.

## License

Lucent is distributed under the MIT License. See [LICENSE](LICENSE) for details.

---

**Lucent** — A clearer way to build interfaces.

[Lucent Roadmap (trello.com)](https://trello.com/b/gkyggKTa/lucent-glassmorphic-ui-library)