<img width="2172" height="724" alt="LUCENT - BANNER (BG)" src="https://github.com/user-attachments/assets/86108d81-5643-4c9b-8c67-d52e664a1d20" />

Lucent is a customizable Roblox UI library focused on a modern glass/glassmorphism-inspired appearance, smooth animations, expandable vertical navigation, and independently managed interface components.

Designed with modularity and maintainability in mind, Lucent makes it possible to build feature-rich interfaces without having to manage everything inside one massive script.

## Preview

Interface screenshots and demonstrations will be added as development progresses.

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
	Blur = true, -- animated background blur while the menu is open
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
shared.LucentDev = true             -- Lucent searched the "lucent" folder of the workspace for its files
shared.LucentDev = "lucante"    -- wherever the Lucent files are located if you have them placed in a custom location in the workspace

local Lucent = loadstring(readfile("Lucent/src/init.lua"), "=Lucent")()
```

While it is on, Lucent also keeps `manifest.json` (the list of files the installer downloads) up to date; commit it with
your changes. `tools/PreviewLoading.lua` shows the loading panel as a user sees it on a first run. Leave `shared.LucentDev`
unset in anything you hand to other people.

`Example.lua` in the repository root demonstrates the options and APIs the library currently has.

## Sub-tabs

A tab can hold several pages. A strip under the panel header switches between them; the selected one gets a glowing underline that grows from the center.

```lua
local combat = window:CreateTab({ Name = "Combat" })
local aim = combat:AddSubTab({ Name = "Aim" })
local visuals = combat:AddSubTab({ Name = "Visuals", Icon = Lucent.Assets.Path("lucent_logo.png"), IconTint = false })

aim:GetContainer()             -- page-specific elements go here
combat:GetContainer()          -- elements here show on every page
combat:SelectSubTab("Visuals") -- or visuals:Select()
```

Also available: `GetSubTab`, `GetSubTabs`, `GetSelectedSubTab`, `RemoveSubTab`, the `Tab.SubTabChanged` / `SubTab.Selected` signals and `SubTab:SetName` / `SetIcon`.

## Labels

`Label` is the first component. Every label supports Roblox RichText, so any text can use markup such as `<b>`, `<i>` or
`<font color="...">`.

```lua
-- Arguments: text (default nil), wrap (default true), size (default 14), visible (default true)
local label = tab:CreateLabel('[<font color="rgb(73, 230, 133)">Lucent</font>] every text component supports <b>Rich Text</b> by default!')
local page = subTab:CreateLabel("Only shown on this page", true, 13)
local custom = Lucent.Label.new(someFrame, "Any parent works too", false, 12, true)

label:SetText("New <b>text</b>") -- the old text fades out, the new one fades in
label:SetSize(18) -- text size in pixels (1-100)
label:SetVisible(false) -- fades out, then stops taking space in the layout
label:Destroy()
```

`SetText`, `SetSize`, `SetWrap` and `SetVisible` animate by default; pass `false` as the last argument to snap. With
`wrap = false` the text stays on one line and is cut off with an ellipsis. `label:SetWrap(false)` deletes the characters
that no longer fit backwards (like backspacing) while the label shrinks, then shows the ellipsis; `label:SetWrap(true)`
types them back in while it grows. Labels follow the `Text` and `Font` Theme keys; their size is the one
you give them (14 by default).

## Animations

Everything that changes animates by default; pass `false` as the last argument to snap instead.

```lua
window:SetWidth(300)                -- the core window eases to its new width
window:SetCompact(true)             -- icons only: text fades out, tab icons center, the window narrows
window:SetPosition(Vector2.new(300, 140))
window:SetLogoSize(56)              -- header, logo and text re-layout together
window:SetLogoTint(true)            -- logo fades to the accent color
window:SetTitle("Prism")            -- text fades out, swaps, fades in
tab:SetWidth(320)
tab:SetIconTint(false)
tab:SelectSubTab("Visuals")         -- old page fades out, new one fades in while the panel resizes
Lucent.Animation.SetText(anyTextLabel, "New text")
```

Panels get drop shadows and key elements a soft glow; adjust them with the Theme keys `ShadowTransparency`, `ShadowSize`, `ShadowOffset`, `ShadowColor` and `GlowTransparency` (set transparency to `1` to disable it).

## Icons

`Icon` (tabs and the window `Logo`) accepts:

- an asset id (`123`, `"123"`, `"rbxassetid://123"`, `rbxthumb://`)
- the result of `getcustomasset(...)`, or a workspace file path such as `Lucent.Assets.Path("lucent_logo.png")`
- an `https://` URL (downloaded once into the cache folder, then loaded with `getcustomasset`)
- a name registered with `Lucent.Icons.Register("name", source)`
- `{ Image = ..., RectOffset = Vector2, RectSize = Vector2, Tint = false }` for sprite sheets or untinted icons

Icons that fail to load (bad id, Decal id, missing file) fall back to a lettered badge.

## Project structure

| Path                                      | Responsibility                                     |
| ----------------------------------------- | -------------------------------------------------- |
| `src/Core`                                | Main window, tabs, navigation, and window behavior |
| `src/Elements`                            | Components: `Label` (more to come)                 |
| `src/Systems`                             | Animation, acrylic effects, themes, cleanup, installer and loading panel |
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

## License

Lucent is distributed under the MIT License. See [LICENSE](LICENSE) for details.

---

**Lucent** — A clearer way to build interfaces.

[Lucent Roadmap (trello.com)](https://trello.com/b/gkyggKTa/lucent-glassmorphic-ui-library)