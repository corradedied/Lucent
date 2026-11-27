# Changelog

All notable changes to Lucent will be documented here.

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