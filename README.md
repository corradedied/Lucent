<img width="2172" height="724" alt="LUCENT - BANNER (BG)" src="https://github.com/user-attachments/assets/86108d81-5643-4c9b-8c67-d52e664a1d20" />

Lucent is a customizable Roblox UI library focused on a modern glass/glassmorphism-inspired appearance, smooth animations, expandable vertical navigation, and independently managed interface components.

Designed with modularity and maintainability in mind, Lucent makes it possible to build feature-rich interfaces without having to manage everything inside one massive script.

## Planned components

- Notifications
- Dialogs
- Buttons
- Toggles
- Labels
- Text inputs
- Sliders
- Dropdowns
- Color pickers
- Keybinds
- Dividers
- Settings

## Preview

Interface screenshots and demonstrations will be added as development progresses.

## Installation

Load `src/init.lua` from your executor. Set `getgenv().LucentConfig` first to customise the window; every key is optional.

```lua
getgenv().LucentConfig = {
	LocalPath = "Lucent/src", -- executor workspace folder; omit to load from GitHub
	Title = "Lucent",
	Subtitle = "My script",
	Logo = nil, -- nil = built-in logo, false = none, or any icon source
	ToggleKey = Enum.KeyCode.RightShift,
	Blur = true, -- animated background blur while the menu is open
	Theme = { Accent = Color3.fromRGB(104, 196, 255) },
}

local Lucent = loadstring(readfile("Lucent/src/init.lua"))()
local tab = Lucent:CreateTab({ Name = "Combat", Icon = "Lucent/assets/logo.png", IconTint = false })
```

`Example.lua` in the repository root demonstrates the options and APIs the library currently has.

## Sub-tabs

A tab can hold several pages. A strip under the panel header switches between them; the selected one gets a glowing underline that grows from the center.

```lua
local combat = Lucent:CreateTab({ Name = "Combat" })
local aim = combat:AddSubTab({ Name = "Aim" })
local visuals = combat:AddSubTab({ Name = "Visuals", Icon = "Lucent/assets/logo.png", IconTint = false })

aim:GetContainer()             -- page-specific elements go here
combat:GetContainer()          -- elements here show on every page
combat:SelectSubTab("Visuals") -- or visuals:Select()
```

Also available: `GetSubTab`, `GetSubTabs`, `GetSelectedSubTab`, `RemoveSubTab`, the `Tab.SubTabChanged` / `SubTab.Selected` signals and `SubTab:SetName` / `SetIcon`.

## Animations

Everything that changes animates by default; pass `false` as the last argument to snap instead.

```lua
Lucent:SetWidth(300)                -- the core window eases to its new width
Lucent:SetPosition(Vector2.new(300, 140))
Lucent:SetLogoSize(56)              -- header, logo and text re-layout together
Lucent:SetLogoTint(true)            -- logo fades to the accent color
Lucent:SetTitle("Prism")            -- text fades out, swaps, fades in
tab:SetWidth(320)
tab:SetIconTint(false)
tab:SelectSubTab("Visuals")         -- old page fades out, new one fades in while the panel resizes
Lucent.Animation.SetText(anyTextLabel, "New text")
```

Panels get drop shadows and key elements a soft glow; adjust them with the Theme keys `ShadowTransparency`, `ShadowSize`, `ShadowOffset`, `ShadowColor` and `GlowTransparency` (set transparency to `1` to disable it).

## Icons

`Icon` (tabs and the window `Logo`) accepts:

- an asset id (`123`, `"123"`, `"rbxassetid://123"`, `rbxthumb://`)
- the result of `getcustomasset(...)`, or a workspace file path such as `"Lucent/assets/logo.png"`
- an `https://` URL (downloaded once into the cache folder, then loaded with `getcustomasset`)
- a name registered with `Lucent.Icons.Register("name", source)`
- `{ Image = ..., RectOffset = Vector2, RectSize = Vector2, Tint = false }` for sprite sheets or untinted icons

Icons that fail to load (bad id, Decal id, missing file) fall back to a lettered badge.

## Project structure

| Path                                      | Responsibility                                     |
| ----------------------------------------- | -------------------------------------------------- |
| `src/Core`                                | Main window, tabs, navigation, and window behavior |
| `src/Systems`                             | Animation, acrylic effects, themes, and cleanup    |
| `src/Assets`                              | Icon resolution and executor file/asset helpers    |
| `assets`                                  | Bundled images, including the Lucent logo           |
| `Example.lua`                             | Runnable example demonstrating the current API     |
| `README.md`, `CHANGELOG.md`, `CONTRIBUTING.md` | Project documentation                         |

## Runtime compatibility

- Lucent is designed for supported Roblox executor environments.
- Some functionality depends on environment-specific APIs, including filesystem access and interface parenting methods. Availability varies between environments.
- The library uses supported fallbacks where possible rather than assuming every executor contains identical functionality.
- Local and downloaded icons need `getcustomasset` (plus `writefile` for URLs); without them the lettered badge is used.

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