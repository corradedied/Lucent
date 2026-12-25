# Changelog

Every version has up to three sections: what is **New**, what **Changed**, and what was **Fixed or removed**. The newest version is first.

## How to read it

```diff
+   New: a feature or an addition
!   Changed: an improvement or a tweak (a change that can break an old script says BREAKING)
-   Fixed or removed: a bug fix, a removal or a deprecation
```

A line that goes on for more than one row starts every row with the same symbol.

## 0.9.0

*2026-12-25. Real backdrop blur, particles, and depth with Roblox's native UIBlur, ParticleEmitter2D, and UIShadow.*

### New

```diff
+ Blur: the window, the tab panels, the Keybind Menu and the background of a dialog have a UIBlur. Lucent gives it to at most 9 panels
+   covering 1.5 screens, the ones in front first, to stay under Roblox's limits.
+   NOTE: UIBlur is still a Roblox Studio beta and isn't drawn in live games yet. Until it is, the full-screen blur stays on next to it.
+ Blur modes: Blur = "Auto" (default, same as true), "Native", or "Screen" in CreateNavigation and window:SetBlur.
+ Particles: faint dust in notifications, dialogs, and the loading panel. At most 4 emitters run at once.
+ Depth: inset shadows (UIShadow) in toggles, checkboxes, the knobs of toggles and sliders, buttons, dropdown lists, the KeyPicker menu, the
+   Colorpicker, the Settings menu, and the card of a dialog. Slight ones in the core window, tab and sub-tab buttons,
+   the search list and its results. The drop shadows behind the panels haven't changed.
+ Lucent.Effects: Blur, Particles, and Depth for your own frames.
+ Theme: BlurStrength, BlurColor, BlurTransparency, ParticleTransparency, and InsetShadowTransparency.
```

### Changed

```diff
! Systems/Blur moved to Systems/Effects, next to Particles, Depth, and Effects.
! Quality "Low" also turns off the native blurs, the particles, and the inset shadows.
```

## 0.8.3

*2026-12-23. Fixes installs and credits the projects that inspired Lucent.*

### New

```diff
+ Docs: the README and the wiki have an Inspirations section that credits the projects and ideas behind Lucent, and explains how Lucent follows the Rule of Modularity.
```

### Changed

```diff
! Refactored the changelog to account for the details of v0.8.1 only being available on GitHub, and not documented in the changelogs, resulting in version numbers being off by 0.0.1.
```

### Fixed or removed

```diff
- Installer: installing/updating failed with "src/init.lua does not match its checksum in manifest.json". The version was raised in
-   src/init.lua for 0.8.2 without regenerating manifest.json, so its checksum was out of date.
```

## 0.8.2

*2026-12-23. Fixes fresh installs and US English throughout.*

### Changed

```diff
! US English spelling in comments, code, and docs (for example: neighbor, toward, canceling). Roblox's own names, such as Enum.PlaybackState.Cancelled, are unchanged.
```

### Fixed or removed

```diff
- Installer: a fresh install stopped with "manifest.json has no checksum for src/Assets/Bundled.lua". tools/Manifest.lua had stopped
-   writing checksums, so it now writes a "sha256" for every file again, and manifest.json has been regenerated.
```

## 0.8.1

*2026-12-19. New example images and documentation for every element.*

### New

```diff
+ Docs: wiki pages for 14 elements: Button, Colorpicker, Dependency Box, Dialog, Divider, Dropdown, Image, Input, KeyPicker, Notification, Search, Settings, Slider, and Toggle.
+ Docs: a Performance and Quality page that covers the quality modes, with measured benchmarks.
+ Docs: new screenshots and GIFs.
```

### Changed

```diff
! Example.lua: the AddImage examples and two comments in src/Elements/Image.lua no longer use the example image from Obsidian's docs (135666356081915 is now 91379394635182).
! manifest.json has the new file sizes.
! Docs: the wording of every wiki page was refactored to be friendlier and easier to read.
```

### Fixed or removed

```diff
- The warning about the old loader options and getgenv().LucentConfig is gone. Lucent:CreateNavigation and its options table replaced them.
- Docs: the Roadmap and Release History wiki pages. This changelog covers the release history.
```

## 0.8.0

*2026-12-12. A global search bar, improved startup, and Lucent file validation.*

### New

```diff
+ Search: window:AddToSearch(row, { Name, Keywords, Kind }) (and search:Add) makes a custom-made row, outside the Builder, findable too.
+ Quality: Lucent:SetQuality("Low") (or Quality = "Low" in CreateNavigation) turns off what costs the most frame time on a low-end device.
+   Measured with 400 elements: about 11% fewer UI objects drawn and 7-14% less GPU time per frame (FPS +1-6%). You can measure using tools/QualityBenchmark.lua.
+ Search: a global search bar. Every named option you add, and every tab/sub-tab, is found by a fuzzy search: typos, missing letters, partial
+   words and words in any order still match, the best match comes first and the matching letters are highlighted.
+   The bar sits at the top of the core window, above the tabs or floats at the top of the screen.
+   Click a result to clear the search and jump to the option: its tab/sub-tab open and the option lights up with a flickering glow and a gradient so it catches your eye.
+   "/" or Ctrl+F focuses the bar.
+   CreateNavigation({ Search = { Position, AnchorPoint, Offset, Width, Placeholder, MaxResults, Draggable, HighlightDuration, FocusKey, Enabled } }).
+   Elements take GlobalSearch = false to stay out of the search and Keywords = { "..." } as extra words that find them.
+ Lucent.Icons.Builtin has "lucent:search", the magnifier of the search bar.
+ Systems/Integrity: SHA-256 (crypt.hash when available, falling back to plain Luau). manifest.json now lists a "sha256" for every file.
+ .gitattributes (* text=auto eol=lf), so every text file stays LF.
```

### Changed

```diff
! Startup is more efficient: elements are now loaded on their first usage. A script with only toggles and buttons no longer compiles about 8,000 lines it never runs.
! Everything Lucent downloads is checked before it's ran:
!   The installer keeps a download only when its SHA-256 hash matches the hash in manifest.json, and retries it otherwise.
!   Every later load checks the installed files against the manifest (present, the right size and, when possible, the right SHA-256)
!   and installs again by itself when one is wrong.
! Lucide icons: Molto's loader and its icon list are using SHA-256 inside Lucent, and a non-matching file is not run. The loader kept in the
!   cache folder is used as it is, so it's no longer downloaded every session.
! Icons.Register checks its arguments, returns true or false, and warns instead of registering a name that can never be reached: only digits, "lucent:" names and links.
! Fonts: the theme's Font and FontBold are Font values instead of the deprecated Enum.Font.Gotham* values, and every text
!   in Lucent uses FontFace. Theme.Set("Font", Enum.Font.Code) still works, it's converted with Font.fromEnum. Theme.Get("Font") now returns a Font.
! Every text file is LF, and manifest.json holds the sizes of the files as they are on disk.
! Changelog overhaul: This changelog is organized by what changed (New, Changed, Fixed or removed) with one meaning for every symbol and everything below v0.8.0 has been rewritten.
```

### Fixed or removed

```diff
- Window: window:Destroy() now doesn't leave behind its ScreenGui.
- The Janitor now also cancels the tweens of an instance it destroys and can hold a delayed call (Janitor:Delay) or a thread.
- A window, a dialog, a notification and the tooltip stop the tweens inside them when they dismiss, and the delayed calls of a notification and a dependency box are canceled with them.
- BREAKING: the positional forms of AddLabel and AddDivider are gone and now use a configuration table like the other elements. Passing anything but a table raises an error.
- BREAKING: Toggle:SetState(state, true) is gone. Use Toggle:SetState(state, { Callback = false }) to change the state without firing the callbacks.
- ToggleKey: a key name that doesn't exist ("RightShft") now prints a warning before falling back to RightShift, like an unknown CreateNavigation option does.
- Installer: It now shows the oldest file still downloading, which is the one that is in progress.
- Docs: the README example loaded "Lucent/src/init.lua" while the default dev folder is "lucent", and the custom folder example said "lucante".
-   The element list of the README names all 14 elements, and "Screenshots will be added" links to docs/gallery.md.
- Typos: "coimplete" in a comment of init.lua. The typos in previous changelogs ("a their own", the double period after AddInput) were fixed in the changelog rewrite addressed above.
- Janitor: a cleanup step that errors no longer stops the ones after it. Every item is cleaned up and the failed one is announced with a warning.
- Icons: icon:SetTransparency now dims the letter and dot fallbacks too, so a disabled element looks the same whether its icon loaded or not.
- Line endings: Windows turned some files into CRLF, so the sizes in manifest.json didn't match the files on disk.
```

## 0.7.5

*2026-12-08. Lucide icons, and the icons of Lucent's own interface.*

### New

```diff
+ Lucide icons: an icon can be the name of a Lucide icon, so setting one is just a string: Icon = "home". The icons are loaded through Molto
+   (https://molto.pages.dev), which stores the sprite sheets locally. Names are case-insensitive, "lucide:moon" works too, and a registered name or a file in the
+   workspace takes priority over a Lucide icon with the same name. Lucent.Icons.Lucide has Fetch, Get, List and more.
+   Loading Molto never blocks an icon: errors are caught, a wait for a stuck load times out after 20 seconds, and the icon shows its fallback.
+ Lucent.Icons.Builtin: the icons of Lucent's own interface ("lucent:x", "lucent:check", "lucent:chevron-right", "lucent:settings", "lucent:square-plus").
+   They are Lucide images hosted on Roblox, so they need no Molto, download or getcustomasset and show on any executor, offline too. They are the close button of a
+   notification, the gear of Settings, the chevron of tab rows and panel headers, the badge of an unbound KeyPicker and the check mark of checkboxes and dropdown lists.
+ Icons: Fallback = "none" draws nothing while the icon is missing, icon:SetTransparency(value, preset), and a Quiet flag on resolved specs.
```

### Changed

```diff
! The Example uses Lucide names for its tab icons.
```

### Fixed or removed

```diff
- KeyPicker: Escape no longer also opens the Roblox menu while waiting for a key. A hidden TextBox holds the keyboard while waiting, so Escape only cancels the
-   wait and the pressed key does not reach the game.
```

## 0.7.0

*2026-12-06. Settings, dialogs, notifications, images and colorpickers.*

### New

```diff
+ Settings: element:AddSettings({}) adds a gear next to a Toggle, Label, Button, SubButton, Input or Dropdown. It opens a floating box that takes every Add method
+   of a tab. An element can have one Settings.
+ Dialogs: window:AddDialog({}) opens a modal overlay and takes every Add method of a tab. The screen darkens and takes every click, so nothing behind the dialog
+   can be used until it closes.
+   Footer buttons start from left to right in ascending Order. A WaitTime fills an animated progress bar in the button and blocks it until the time is up.
+ Window: AddDialog (alias CreateDialog), GetDialogs and DismissDialogs. window:Destroy() dismisses any open dialogs. The mouse stays unlocked while a dialog is open.
+ Theme key DialogBackdropTransparency (0.45) for the dark layer behind a dialog. Glass.Apply takes a Look function and glass handles have SetDisabled.
+ Notifications: Lucent:Notify({}) shows timed or persistent toasts that are always visible, no matter the menu visibility. They use the same translucent surface as
+   the panels (SurfaceTransparency).
+   Queue: how many notifications can be on screen at a time; the rest wait, the most important first, and none is ever lost. Side: TopLeft, TopRight, BottomLeft or BottomRight.
+   CreateNavigation({ Notifications = { Side, Cap, Priority, CloseMethod, OnError } }), with Priority = { Urgent = 0, Warning = 1, Low = 2 }.
+   Theme keys NotifyUrgent, NotifyWarning and NotifyLow.
+ Images: tab:AddImage({}) shows a picture.
+ Colorpickers: toggle:AddColorpicker({}) chains a color swatch onto a toggle. Labels have AddColorpicker too, and tabs, sub-tabs and boxes add their own label row.
+   Click the swatch to open a dialog with a saturation / brightness selector, a hue bar, a preview and a hex / RGB box.
+   Rainbow: double click the swatch to toggle rainbow. Every rainbow picker stays in sync.
+   With a transparency slider, the color selector and hue bar go away while the transparency is 1 and come back when it is less than 1.
+ CreateNavigation({ RainbowRestoreColor = true }): a Colorpicker whose rainbow is switched off goes back to its Default color. Also Lucent.Colorpicker.ResetOnRainbowOff.
```

### Changed

```diff
! shared.LucentDev no longer downloads or copies the bundled images: they are read straight from the local assets/ folder. A missing local file is simply missing.
!   https:// icons are still downloaded and cached as usual.
! Toggles, Sliders and Inputs accept Text as another name for Name (Dropdowns and Buttons already did).
! Hiding the menu closes any open dropdown list, keybind menu or colorpicker dialog (Overlay.Close).
```

## 0.6.0

*2026-12-04. Sliders, dependency boxes, key pickers and dropdowns.*

### New

```diff
+ Sliders: tab:AddSlider({}) adds a row with a name, the current value and a line you drag.
+   Step moves the slider in fixed jumps (2s, 5s, 10s...). When Max cannot be reached in whole steps from Min (for example Step 10 with a Max of 99), Lucent prints a
+   warning and removes the Step.
+ Dependency boxes: tab:AddDependencyBox({}) creates an invisible container (tabs, sub-tabs and boxes can all make one, so they nest) that shows the elements inside it
+   only while its dependencies are met.
+   DependsOn = { element, condition } (or a list of them) in any element's config wraps just that element in a box of its own.
+   Box methods: SetupDependencies, AddDependency, ClearDependencies, SetRequire, Refresh, IsRevealed and OnRevealed. Also Lucent.DependencyBox.new(parent, config).
+ KeyPickers: toggle:AddKeyPicker({}) chains a key badge onto a toggle. Buttons and labels have AddKeyPicker too, and tabs add a label row of their own.
+   Click the badge and press a key to bind it, or press Escape to cancel. Right click it for a menu with the modes and Remove, which unbinds the key.
+   Modes: Toggle (flips on every press), Hold (active while the key is down), Always (always active) and Press (fires the callback once per press).
+   Modes lists the ones the menu allows. KeyPicker.Changed(key, mode, state) fires whenever the key, the mode or the state changes.
+   Badges wipe when their text changes: the old key is wiped away to the right and the new one is written in from the left.
+ Keybind Menu: a floating list of every KeyPicker with its state. It is made together with the window, hidden by default, and shown with Lucent:ToggleKeybindMenu()
+   (or CreateNavigation({ KeybindMenu = true })). SetVisible, ToggleVisible, SetCollapsed and ToggleCollapsed control it. KeyPickers with NoUI = true never appear in it.
+ Dropdowns: tab:AddDropdown({}) adds a row with a field that opens a floating list. Values is an array or a dictionary. Default takes an array index.
+   Disabled values cannot be picked and move to the end of their section, unless KeepDisabledPosition is true.
+   Lists can be split with dividers: Lucent:DropdownDivider() is a line, Lucent:DropdownDivider("Rare items") a line with a title.
```

### Changed

```diff
! Elements are used through their actual control instead of their whole row: a Toggle flips from its switch or checkbox, a Slider drags from its line and dot,
!   and a Dropdown opens from its field.
```

## 0.5.0

*2026-12-02. The first interactive elements, and settings tables everywhere.*

### New

```diff
+ Inputs: tab:AddInput adds a glass text box with its name above it. Settings: Name, Default, InputMode, ClearOnFocus, Placeholder, AllowEmpty, MaxLength, Tooltip,
+   DisabledTooltip, Callback, CallbackOnEnter, Disabled and Visible.
+   Numeric inputs take Minimum and Maximum and a Stepper = { Step = 1, Rounding = 0 } setting. The box shrinks to half the row and gets a "-" and a "+" button.
+   Methods: SetName, SetText, SetDisabled, SetVisible, OnChanged, AddButton and Destroy. input.Value is the current value.
+   input:OnChanged(function(value) ... end) is the recommended way to listen. SetText runs the callbacks when the value changes, unless you pass { Callback = false }.
+ Toggles: tab:AddToggle({ Name = "Auto farm", Callback = function(state) ... end }) adds a row with a switch that flips between on and off.
+   Settings: Name, Default, Tooltip, DisabledTooltip, Checkbox, Callback, Dangerous, Disabled and Visible.
+   Methods: SetState, SetName, SetDisabled, SetVisible, OnChanged and Destroy. toggle.Value is the current state.
+   toggle:OnChanged(function(state) ... end) is the recommended way to listen; it returns a connection you can Disconnect.
+   SetState runs the callbacks when the state really changes, unless you pass { Callback = false } as the second argument.
+ Buttons: tab:AddButton adds a glass button that runs your function when it is clicked. Settings: Text, Func, Icon, Safety, Tooltip, DisabledTooltip, Dangerous,
+   Disabled and Visible. A ripple spreads from where you click. Methods: SetIcon, SetDisabled, SetVisible and Destroy.
+   Sub buttons: button:AddButton puts a second button in the same row and the two share it equally.
+ Tooltips: hovering over a button for a moment shows its Tooltip text next to the cursor (DisabledTooltip while it is disabled).
+ Theme: a new Danger color (red) for risky actions, used by Dangerous buttons.
+ Divider (src/Elements/Divider.lua): a separator between elements, drawn as a groove etched into the glass that fades at both ends. It has no options and no callbacks;
+   its only method is Destroy. Divider.new: text defaults to nil, margin to 0, marginTop and marginBottom to margin.
+ Tab:AddDivider and SubTab:AddDivider add a divider to a tab or sub-tab page.
```

### Changed

```diff
! BREAKING: Tab:CreateLabel and Tab:CreateDivider (and the same on sub-tabs) are now Tab:AddLabel and Tab:AddDivider, to match AddButton, AddToggle and AddInput.
! Every element takes a settings table: tab:AddLabel({ Text = "...", Wrap = false, Size = 12, Visible = true }). The old positional form is deprecated but still
!   works exactly as before.
```

## 0.4.0

*2026-12-01. Lucent installs itself.*

### New

```diff
+ Loading panel (src/Systems/LoadingUI.lua): while Lucent installs, a panel at the top-middle of the screen shows the percentage downloaded, the estimated time left,
+   how many files are done and the file being downloaded. It appears as soon as the files it is made of have arrived, and shows the reason if something cannot be downloaded.
+ shared.LucentDev: set it before the loadstring call (to true, or to the folder with Lucent's files) and Lucent loads straight from your local repository with
+   readfile instead of installing anything. It is meant for developing Lucent.
+ manifest.json lists the files the installer downloads. It is generated by tools/Manifest.lua, which runs by itself whenever Lucent loads with shared.LucentDev on.
+ Label, the first component (src/Elements/Label.lua). RichText is on by default, so every label supports markup such as <b>, <i> and <font color="...">.
+   Label.new(parent, text, wrap, size, visible): text defaults to nil, wrap to true, size to 14 and visible to true.
+   Methods: SetText, SetSize, SetWrap, SetVisible and Destroy; the first four animate by default (pass false as the last argument to snap).
+   SetWrap(wrap, animate): turning wrapping off types the text backward, deleting the characters that no longer fit one line while the label shrinks, then cuts the
+   line off with "..."; turning it on types them back in while the label grows.
+ Tab:AddLabel and SubTab:AddLabel add a label to a tab (every page) or to one sub-tab page, and Lucent.Label exposes the class.
+ Example.lua: a "Labels" tab that shows RichText, SetText, SetSize, SetWrap, SetVisible and Destroy.
+ Lucent.Assets.Path(name) gives the workspace path of a bundled image.
```

### Changed

```diff
! BREAKING: Lucent installs itself. The first load downloads every module and image into the LucentLib folder of the executor workspace, and every later load reads that
!   folder with readfile instead of fetching around 30 files from GitHub (only init.lua is still fetched).
! The asset system was rewritten around the loading panel. The library's own images (assets/lucent_logo.png and lucent_glow.png) come with the install and are read
!   locally, so they no longer appear a moment after the menu. Assets/Bundled is new, Files.Repo is replaced by it, and Files has Read, Write, Delete and Fetch.
```

### Fixed or removed

```diff
- Lucent.Version said 0.2.1; it now says 0.4.0. It also decides whether the installed files are current, so raise it whenever users should download the files again.
```

## 0.3.0

*2026-11-29. The navigation window API, compact mode and smooth dragging.*

### New

```diff
+ Window:CreateTab and a Window.Destroyed signal. Calling CreateNavigation again replaces the previous navigation window.
+ Smooth dragging: the core window and tab panels ease toward the pointer and come to a stop after release.
+   New config key DragSmoothing and Window:SetDragSmoothing / GetDragSmoothing; Draggable takes a Smoothing option.
+ Cursor unlock: while the menu is open, the mouse is unlocked and shown, so it works in first person and shift lock.
+ Compact mode: icons only. The core window header keeps just the logo, every tab row keeps just its icon, and the window narrows.
+   New config key Compact, Window:SetCompact / ToggleCompact / IsCompact and the CompactChanged signal.
```

### Changed

```diff
! BREAKING: the core window is no longer created from getgenv().LucentConfig when the library loads. Lucent:CreateNavigation builds it from an options table and
!   returns it, so the window can be held in a variable instead of reached through Lucent:GetTab("Window").Panel.
! BREAKING: the window methods and the re-exported signals live only on the window returned by CreateNavigation. Lucent.Window and Lucent.Gui are replaced by
!   Lucent.Navigation / Lucent:GetNavigation() and Window.Gui.
! BREAKING: the assets/ files have a lucent_ prefix so they cannot collide with other scripts. Give your own icon files unique names too (for example prism_logo.png).
! Window:Destroy is safe to call twice.
! The core window title is shown exactly as given instead of being forced to capitals.
```

### Fixed or removed

```diff
- Icons: the built-in Lucent logo and glow / shadow textures no longer show another script's image (for example infiniteyield/assets/logo.png).
- Tab buttons: a tab button no longer stays stuck in its pressed state after holding the mouse down on it, moving off it and releasing elsewhere.
- Tab content and sub-tab buttons: their left and right sides are no longer slightly cut off by the tab's container, which hid the rim and rounded corners.
```

## 0.2.1

*2026-11-27. A glassier look and a lot more animation.*

### New

```diff
+ Sub-tabs: Tab:AddSubTab / SelectSubTab / RemoveSubTab, a strip under the panel header, and a container per page.
+ Drop shadows behind every panel and soft glows (sub-tab underline, open-tab indicator, logo halo). Theme keys ShadowColor, ShadowTransparency, ShadowSize,
+   ShadowOffset and GlowTransparency. It uses the Lucent glow.png asset.
+ Lucent.Glass (Apply, Interactive, Chip, FadeDivider): tab rows, sub-tabs and option rows are panes of glass with hover and press states. Panels gain sheen, accent
+   bloom, a specular edge and fading rim layers. Theme keys TintTransparency, SpecularTransparency, Glass(Hover/Press/Rim/Sheen)Transparency and
+   GlassInsetColor / GlassInsetTransparency.
+ Animations: Animation.SetText (fading text changes), page cross-fades between sub-tabs, eased header and panel resizing (Window:SetWidth / SetPosition / SetLogoSize,
+   Tab:SetWidth), icon cross-fades, animated tint changes (Tab:SetIconTint, Window:SetLogoTint) and animated theme surface changes.
+   The sub-tab underline grows from the bottom center outward and collapses back to the center.
+   The tab list unfolds downward from the header when the menu opens, folds back up when it closes, and eases to its new height as tabs are added or removed.
+ Window:SetCollapsed / ToggleCollapsed / IsCollapsed and a CollapsedChanged signal fold the tab list up into the header.
+ An optional animate argument (false = snap) on Window:SetTitle / SetSubtitle / SetLogo / SetLogoSize / SetPosition / SetWidth, Tab:SetWidth and Icon:SetSize.
+   New Animation.Snap sets properties after canceling any running tween.
+ Example.lua: rows for folding the core window, snapping vs gliding, adding and removing several tabs at once, glass rows, and a CollapsedChanged event line.
```

### Changed

```diff
! The tab / panel chevron is a Lucide asset, tinted with the icon color, instead of two hand-drawn bars. It falls back to a dot if the asset fails to load.
! The default surface, stroke, divider and sheen values were adjusted.
```

### Fixed or removed

```diff
- Sub-tab buttons no longer create extra space on the right while the underline tweens outward; the width is sized from the content instead of AutomaticSize, which was
-   measuring the growing line and its glow.
- Panel borders fade together with the panel instead of staying fully lit until it is hidden.
- The chevron no longer shows a small notch where two connecting frames met.
```

## 0.2.0

*2026-11-26.*

### New

```diff
+ The core window header shows a large logo image (assets/logo.png) instead of the accent dot.
+ Window options: Subtitle, Logo, LogoSize, Width, Draggable, ToggleKey, Visible, Blur and BlurSize.
+ Window API: Show, Hide, Toggle, SetTitle, SetSubtitle, SetLogo, SetLogoSize, SetPosition, SetWidth, SetDraggable, SetToggleKey, SetBlur, SetBlurSize and a
+   VisibleChanged signal.
+ An animated acrylic blur and backdrop tint when the menu is toggled (Systems/Blur).
+ Icons: getcustomasset results, workspace file paths, https URLs (cached), registered names and sprite-sheet tables. Icons that fail to load fall back to a badge,
+   and there is an IconTint option.
+ Theme.Apply and Theme.Reset, the BlurSize and Backdrop keys, and live Font / Text / Accent updates in panels.
+ Example.lua, which shows the current options and API.
```

### Fixed or removed

```diff
- Tab icons given as file paths or custom assets no longer render blank.
```

## Initial release

*2026-11-26.*

```diff
+ The modular UI library architecture, the core window and navigation systems, and the animation and theme foundations.
```
