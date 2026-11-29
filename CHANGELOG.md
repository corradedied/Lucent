# Changelog

## Understanding the changelogs

```diff
+   =   New features and additions
-   =   Removals, deprecations, or bug fixes
!   =   Changes, improvements, and tweaks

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