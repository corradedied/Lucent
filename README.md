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

The exact public initialization API will be documented as the library stabilizes.

## Project structure

| Directory      | Responsibility                                     |
| -------------- | -------------------------------------------------- |
| `src/Core`     | Main window, tabs, navigation, and window behavior |
| `src/Systems`  | Animation, acrylic effects, themes, and cleanup    |
| `src/Assets`   | Built-in icons and asset resolution                |
| `src/Overlays` | Overlay manager, floating windows, and examples    |
| `docs`         | Installation instructions and API documentation    |
| `examples`     | Demonstrations of library functionality            |

## Runtime compatibility

- Lucent is designed for supported Roblox executor environments.
- Some functionality depends on environment-specific APIs, including filesystem access and interface parenting methods. Availability varies between environments.
- The library uses supported fallbacks where possible rather than assuming every executor contains identical functionality.
- Local custom icon loading through `getcustomasset` is planned but is not yet part of the initial implementation.

## Development principles

Lucent follows a few core design principles:

- **Modularity:** Each system should have a clear responsibility.
- **Consistency:** Components should share common styling, animation, and behavior conventions.
- **Maintainability:** Avoid unnecessary duplication and tightly coupled components.
- **Extensibility:** Make it straightforward to introduce new components and systems.
- **Performance:** Avoid unnecessary connections, instances, and repeated calculations.

## Roadmap

- [x] Initial modular project structure
- [x] Main draggable window
- [x] Expandable vertical navigation
- [x] Animated navigation indicators
- [x] Theme management foundation
- [x] Animation system
- [x] Overlay manager foundation
- [x] Independent overlay windows
- [ ] Custom asset loading with `getcustomasset`
- [ ] Complete icon resolution system
- [ ] Notification system
- [ ] Dialog system
- [ ] Component library
- [ ] Keybind management
- [ ] Settings interface
- [ ] Configuration system
- [ ] API documentation
- [ ] Additional examples

## License

Lucent is distributed under the MIT License. See [LICENSE](LICENSE) for details.

---

**Lucent** — A clearer way to build interfaces.