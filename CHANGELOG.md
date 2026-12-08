# Changelog

## Understanding the changelogs

```diff
+   =   New features and additions
-   =   Removals, deprecations, or bug fixes
!   =   Changes, improvements, and tweaks

```

## 0.7.5

```diff
+ Lucide icons: an icon can be the name of a Lucide icon, so setting one is just a string: Icon = "home". The icons are loaded through Molto (https://molto.pages.dev),
+   which stores the sprite sheets locally; Lucent keeps a copy of Molto's loader in case the site is down. Names are case-insensitive, "lucide:moon" works too, and a
+   registered name or a file in the workspace takes priority over a Lucide icon with the same name. Lucent.Icons.Lucide has Fetch, Get, List and more.
+   Loading Molto never blocks an icon: errors are caught, a wait for a stuck load times out after 20 seconds, and the icon shows its fallback.
+ Lucent.Icons.Builtin: the icons of Lucent's own interface ("lucent:x", "lucent:check", "lucent:chevron-right", "lucent:settings", "lucent:square-plus"). They are Lucide
+   images hosted on Roblox, so they need no Molto, download or getcustomasset and show on any executor, offline too. They are the close button of a notification, the gear of
+   Settings, the chevron of tab rows and panel headers, the badge of an unbound KeyPicker and the check mark of checkboxes and dropdown lists.
+ Icons: Fallback = "none" draws nothing while the icon is missing, icon:SetTransparency(value, preset), and a Quiet flag on resolved specs.
! The Example uses Lucide names for its tab icons.
- KeyPicker: fixed Escape also opening the Roblox menu while waiting for a key. A hidden TextBox holds the keyboard while waiting, so Escape only cancels the wait and the
-   pressed key does not reach the game.
```

## 0.7.0

```diff
+ Settings: element:AddSettings({}) adds a gear next to a Toggle, Label, Button, SubButton, Input or Dropdown. It opens a floating box that takes
+   every Add method of a tab. An element can have one Settings.
+ shared.LucentDev no longer downloads or copies the bundled images: they're read straight from the local assets/ folder. A missing local file is simply missing.
+   https:// icons are still downloaded and cached as usual.
+ Dialogs: window:AddDialog({}) opens a modal overlay and takes every Add method of a tab. The screen darkens and takes every click, so nothing behind the dialog can be used until it closes.
+   Footer buttons: Buttons start from left to right in ascending Order. A WaitTime fills an animated progress bar in the button and blocks it until the time is up.
+ Window: AddDialog (alias CreateDialog), GetDialogs and DismissDialogs. window:Destroy() dismisses any open dialogs. The mouse stays unlocked while a dialog is open.
+ Theme key DialogBackdropTransparency (0.45) for the dark layer behind a dialog. Glass.Apply takes a Look function and glass handles have SetDisabled.
+ Notifications: Lucent:Notify({}) shows timed or persistent toasts that are always visible, no matter the menu visibility. They use the same translucent surface as the panels (SurfaceTransparency).
+   Queue: how much notifications can be on screen at a time, the rest wait, the most important first - none is ever lost. Side: TopLeft, TopRight, BottomLeft or BottomRight.
+   CreateNavigation({ Notifications = { Side, Cap, Priority, CloseMethod, OnError } }): Priority = { Urgent = 0, Warning = 1, Low = 2 }.
+   Theme keys NotifyUrgent, NotifyWarning and NotifyLow.
+ Images: tab:AddImage({}) shows a picture.
+ Colorpickers: toggle:AddColorpicker({}) chains a color swatch onto a toggle. Labels have AddColorpicker too, and tabs/sub-tabs and
+   boxes add a their own label row. Click the swatch to open a dialog with a saturation / brightness selector, a hue bar, a preview and a hex / RGB box.
+   Rainbow: double click the swatch to toggle rainbow. Every rainbow picker stays in sync.
+   With a transparency slider, the color selector and hue bar go away while the transparency is 1 and come back when the transparency is less than 1.
+ CreateNavigation({ RainbowRestoreColor = true }): a Colorpicker whose rainbow is disabled goes back to its Default color.
+   Also Lucent.Colorpicker.ResetOnRainbowOff.
! Toggles, Sliders and Inputs accept Text as another name for Name (Dropdowns and Buttons already support this).
! Hiding the menu now closes any open dropdown list, keybind menu or colorpicker dialog (Overlay.Close).
```

## 0.6.0

```diff
+ Sliders: tab:AddSlider({}) adds a row with a name, the current value and a line you drag.
+ Step moves the slider in fixed jumps (2s, 5s, 10s...). When Max cannot be reached in whole steps from Min (e.g. Step 10 with a
+   slider Max of 99), Lucent prints a warning and removes the Step.
+ Dependency boxes: tab:AddDependencyBox({}) creates an invisible container (tabs, sub-tabs, and boxes can all make one, so they nest) that
+   shows the elements inside it only while its dependencies/requirements are met.
+ DependsOn = { element, condition } (or a list of them) in any element's config wraps just that element in its box.
+ Box methods: SetupDependencies, AddDependency, ClearDependencies, SetRequire, Refresh, IsRevealed, OnRevealed. Lucent.DependencyBox.new(parent, config).
+ KeyPicker.Changed(key, mode, state) fires whenever the key, the mode or the state changes.
+ KeyPicker badges wipe when their text changes: the old key is wiped away from the right and the new one is written in from the left.
+ KeyPicker: toggle:AddKeyPicker({}) chains a key badge onto a toggle. Buttons and labels have AddKeyPicker too, and tabs add a label row of its own.
+   Click the badge and press a key to bind it or press Escape to cancel. Right click it for a menu with the modes and Remove, which unbinds the key.
+ Modes: Toggle (flips on every press), Hold (active while the key is down), Always (always active) and Press (fires the callback once
+   per press). Modes lists the ones the menu allows.
+ Keybind Menu: a floating list of every KeyPicker with its state. It is made together with the window, hidden by default, and shown with
+   Lucent:ToggleKeybindMenu() (or CreateNavigation({ KeybindMenu = true })). SetVisible, ToggleVisible, SetCollapsed and ToggleCollapsed control it.
+   KeyPickers with NoUI = true never appear in the KeybindMenu.
+ Dropdowns: tab:AddDropdown({}) adds a row with a field that opens a floating list. Values is an array or a dictionary. Default takes an array index.
+ Disabled values cannot be picked and move to the end of their section, unless KeepDisabledPosition is true.
+ Lists can be split with dividers: Lucent:DropdownDivider() is a line, Lucent:DropdownDivider("Rare items") a line with a title.
! Elements are now interacted with through their actual control instead of their whole row: a Toggle flips from its switch or checkbox, a Slider
!   drags from its line and dot, and a Dropdown opens from its field.
```

## 0.5.0

```diff
! Tab:CreateLabel and Tab:CreateDivider (and the same on sub-tabs) are now Tab:AddLabel and Tab:AddDivider, to match AddButton,
!   AddToggle and AddInput..
+ Inputs: tab:AddInput adds a glass text box with its name above it. Settings: Name, Default, InputMode, ClearOnFocus, Placeholder,
+   AllowEmpty, MaxLength, Tooltip, DisabledTooltip, Callback, CallbackOnEnter, Disabled, and Visible.
+ Numeric inputs take Minimum and Maximum and a Stepper = { Step = 1, Rounding = 0 } setting. The box shrinks to half the row and
+   gets a "-" and "+" button.
+ Inputs have SetName, SetText, SetDisabled, SetVisible, OnChanged, AddButton and Destroy. input.Value is the current value.
+   input:OnChanged(function(value) ... end) is the recommended way to listen. SetText runs the callbacks when the value changes,
+   unless you pass { Callback = false } as the second argument.
! Every element now takes a settings table: tab:AddLabel({ Text = "...", Wrap = false, Size = 12, Visible = true }). The old positional
!   form is deprecated but still works exactly as before.
+ Toggles: tab:AddToggle({ Name = "Auto farm", Callback = function(state) ... end }) adds a row with a switch that flips
+   between on and off. Settings: Name, Default, Tooltip, DisabledTooltip, Checkbox, Callback, Dangerous, Disabled
+   and Visible.
+ Toggles have SetState, SetName, SetDisabled, SetVisible, OnChanged and Destroy. toggle.Value is the current state.
+   toggle:OnChanged(function(state) ... end) is the recommended way to listen; it returns a connection you can Disconnect.
+   SetState runs the callbacks when the state really changes, unless you pass { Callback = false } as the second argument.
+ Buttons: tab:AddButton adds a glass button that runs your function when it's clicked. Settings: Text, Func, Icon, Safety, Tooltip,
+   DisabledTooltip, Dangerous, Disabled, and Visible. A ripple spreads from where you click.
+ Buttons have SetIcon, SetDisabled, SetVisible and Destroy.
+ Sub buttons: button:AddButton puts a second button in the same row and the two share it equally.
+ Tooltips: hovering over a button for a moment shows its Tooltip text next to the cursor (DisabledTooltip while it's disabled).
+ Theme: a new Danger color (red) for risky actions, used by Dangerous buttons.
+ Divider (src/Elements/Divider.lua): a visual separator between elements, drawn as a groove etched into the glass that fades
+   at both ends. It has no options and no callbacks; its only method is Destroy.
+   Divider.new: text defaults to nil, margin to 0, marginTop and marginBottom to margin.
+ Tab:AddDivider and SubTab:AddDivider add a divider to a tab/sub-tab page.
```

## 0.4.0

```diff
! BREAKING: Lucent now installs itself. The first load downloads every module and image into the LucentLib folder of
!   the executor workspace, and every later load reads that folder with readfile instead of fetching around 30 files
!   from GitHub (only init.lua is still fetched).
+ Loading panel (src/Systems/LoadingUI.lua): while Lucent installs, a panel at the top-middle of the screen shows the
+   percentage downloaded, the estimated time left, how many files are done and the file being currently downloaded.
+   It appears as soon as the files it is made of have arrived, and shows the reason if something cannot be downloaded.
+ shared.LucentDev: set it before the loadstring call (to true, or to the folder with Lucent's files) and Lucent loads
+   straight from your local repository with readfile instead of installing anything. Intended for developing Lucent only.
+ manifest.json lists the files the installer downloads. It is generated by tools/Manifest.lua, which runs by itself
+   whenever Lucent loads with shared.LucentDev on.

+ Label, the first component (src/Elements/Label.lua). RichText is enabled by default, so every label supports markup
+   such as <b>, <i> and <font color="...">.
+   Label.new(parent, text, wrap, size, visible): text defaults to nil, wrap to true, size to 14 and visible to true.
+   Methods: SetText, SetSize, SetWrap, SetVisible and Destroy; the first four animate by default (pass false as the last argument to snap).
+ Label:SetWrap(wrap, animate): disabling wrapping types the text backwards, deleting the characters that no longer
+   fit one line while the label shrinks, then cuts the line off with "..."; turning it on types them back in while the
+   label grows. The label's height follows the characters on screen. Pass false as the second argument to snap.
+ Tab:AddLabel and SubTab:AddLabel add a label to a tab (every page) or to one sub-tab page, and Lucent.Label
+   exposes the class.
+ Example.lua: a "Labels" tab that shows RichText, SetText, SetSize, SetWrap, SetVisible and Destroy.
! The asset system was rewritten around the new loading panel. The library's own images (assets/lucent_logo.png and
!   lucent_glow.png) come with the install and are read locally, so they no longer appear a moment after the menu.
!   New Lucent.Assets.Path(name) gives the workspace path of one. Assets/Bundled is new, Files.Repo is replaced by it,
!   and Files now have Read, Write, Delete and Fetch.
! Resolved outdated Lucent.Version. It said 0.2.1; it now says 0.4.0. It also decides whether the installed files are current, so raise it
!   whenever users should download the files again.
```

## 0.3.0 - 11.29.2026

```diff
! BREAKING: the core window is no longer created from getgenv().LucentConfig when the library loads.
!   Lucent:CreateNavigation builds the core window from an options table and returns it, so the window can be
!   held in a variable instead of reaching it through Lucent:GetTab("Window").Panel.
! BREAKING: the window methods and the re-exported signals now live only on the window returned by CreateNavigation.
!   Lucent.Window and Lucent.Gui are replaced by Lucent.Navigation / Lucent:GetNavigation() and Window.Gui.
+ Window:CreateTab, a Window.Destroyed signal, and Window:Destroy is now safe to call twice. Calling CreateNavigation again
+   replaces the previous navigation window.
+ Smooth dragging: the core window and tab panels now ease toward the pointer and comes to a stop after release.
+   New config key DragSmoothing and Window:SetDragSmoothing/GetDragSmoothing; Draggable takes a Smoothing option.
+ Cursor unlock: while the menu is open, the mouse is unlocked and shown, so it works in first person and shift lock.
+ Compact mode: icons only. The core window header keeps just the logo, every tab row keeps just its icon, and the
+   window narrows. New config key Compact and Window:SetCompact/ToggleCompact/IsCompact, and the CompactChanged signal.
! The assets/ files now contain a lucent_ prefix so they can't collide with other scripts. Give your own icon files
!   unique names too (e.g. prism_logo.png).
! The core window title is shown exactly as given instead of forcing capitals.
- Icons: fixed the built-in Lucent logo and glow/shadow textures showing another script's image, e.g.
-   infiniteyield/assets/logo.png.
- Tab buttons: fixed a tab button staying stuck in its pressed state after holding the mouse down on it, moving off
-   it, and releasing elsewhere. It now returns to normal as soon as the cursor leaves or the mouse is released.
- Tab content and sub-tab buttons: fixed their left and right sides being slightly cut off by the tab's container,
-   which hid the rim and rounded corners.
```

## 0.2.1 - 11.27.2026

```diff
+ Sub-tabs: Tab:AddSubTab/SelectSubTab/RemoveSubTab, a strip under the panel header, per-page containers.
+ Drop shadows behind every panel and soft glows (sub-tab underline, open-tab indicator, logo halo); Theme keys
+   ShadowColor/ShadowTransparency/ShadowSize/ShadowOffset/GlowTransparency. Uses the Lucent assets/glow.png.
+ The sub-tab underline grows from the bottom center outward and collapses back to the center.
+ Animations: Animation.SetText (fading text changes), page cross-fades between sub-tabs, eased header/panel
+   resizing (Window:SetWidth/SetPosition/SetLogoSize, Tab:SetWidth), icon cross-fades, animated tint changes
+   (Tab:SetIconTint, Window:SetLogoTint) and animated theme surface changes.
+ Core window animations: the tab list unfolds downward from the header when the menu opens, folds back up when it
+   closes, and eases to its new height as tabs are added or removed.
+ Window:SetCollapsed/ToggleCollapsed/IsCollapsed and a CollapsedChanged signal fold the tab list
+   up into the header.
+ Optional animate argument (false = snap) on Window:SetTitle/SetSubtitle/SetLogo/SetLogoSize/SetPosition/
+   SetWidth, Tab:SetWidth and Icon:SetSize. New Animation.Snap sets properties after cancelling any running tween.
+ Lucent.Glass (Apply, Interactive, Chip, FadeDivider): tab rows, sub-tabs and option rows are now panes of glass with
+   hover/press states. Panels gain sheen, accent bloom, specular edge and fading rim layers; Theme keys TintTransparency,
+   SpecularTransparency, Glass(Hover/Press/Rim/Sheen)Transparency and GlassInsetColor/GlassInsetTransparency. The default
+   surface, stroke, divider and sheen values were also adjusted.
+ Example.lua: rows for folding the core window, snapping vs gliding, adding/removing several tabs at once, glass rows
+   with keybind labels (non-interactable), and a CollapsedChanged event line.
+ The tab/panel chevron is a Lucide asset, tinted with the icon color, instead of two hand-drawn bars;
+   it no longer shows a small notch where the strokes met due to the chevron being two, connecting frames. It
+   falls back to a dot if the asset fails to load
- Sub-tab buttons no longer create extra space on the right while the underline tweens outward; the button width is now
-   sized from its content instead of AutomaticSize, which was measuring the growing line and its glow.
- Panel borders now fade together with the panel instead of staying fully lit until it is hidden.
```

## 0.2.0 - 11.26.2026

```diff
+ Core window header now shows a large logo image (assets/logo.png) instead of the accent dot.
+ Window options: Subtitle, Logo, LogoSize, Width, Draggable, ToggleKey, Visible, Blur, BlurSize.
+ Window API: Show/Hide/Toggle, SetTitle, SetSubtitle, SetLogo, SetLogoSize, SetPosition, SetWidth,
+   SetDraggable, SetToggleKey, SetBlur, SetBlurSize and a VisibleChanged signal.
+ Animated acrylic blur + backdrop tint when the menu is toggled (Systems/Blur).
+ Icons: getcustomasset results, workspace file paths, https URLs (cached), registered names and
+   sprite-sheet tables; icons that fail to load fall back to a badge; IconTint option.
+ Theme.Apply / Theme.Reset, BlurSize and Backdrop keys, live Font/Text/Accent updates in panels.
+ Lucent/Example.lua demonstrating the current options and API.
- Tab icons given as file paths or custom assets no longer render blank.
```

## 11.26.2026

```diff
+ Initial modular UI library architecture.
+ Core window and navigation systems.
+ Animation and theme foundations.
```