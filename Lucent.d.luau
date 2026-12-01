--[[
	Lucent.d.luau - Luau LSP type definitions for the Lucent UI library.

	SETUP (VS Code, settings.json - use the path to this file):

		"luau-lsp.types.definitionFiles": {"lucent-ui-library": "C:/path/to/lucent/Lucent.d.luau"}

	Then reload the window. Every type below is a global type prefixed with "Lucent", so nothing
	collides with Roblox's own types (for example, Roblox already has a global Animation class).

	USAGE: loadstring returns any for the library itself and a nullable function, so assert it and
	annotate the result once - everything reached from it is then typed:

		local loader, loadError = loadstring(source, "=Lucent")
		assert(loader, loadError)

		local Lucent: Lucent = (loader :: any)()
		local window = Lucent:CreateNavigation({ Title = "Lucent" }) -- window: LucentWindow
		local tab = window:CreateTab({ Name = "Combat" }) -- tab: LucentTab

	The definitions only use export type aliases (no declare), so the file is also valid if your
	editor analyzes it as a normal module.
]]

-- Signals ---------------------------------------------------------------------------------------

export type LucentConnection = {
	Connected: boolean,
	Disconnect: (self: LucentConnection) -> (),
}

-- Lucent's own event class (Systems/Signal). Callbacks run via task.spawn.
export type LucentSignal<T...> = {
	Connect: (self: LucentSignal<T...>, callback: (T...) -> ()) -> LucentConnection,
	Once: (self: LucentSignal<T...>, callback: (T...) -> ()) -> LucentConnection,
	Fire: (self: LucentSignal<T...>, T...) -> (),
	Destroy: (self: LucentSignal<T...>) -> (),
}

-- Theme -----------------------------------------------------------------------------------------

export type LucentThemeKey =
	| "Accent"
	| "Surface"
	| "SurfaceTransparency"
	| "Text"
	| "TextMuted"
	| "Highlight"
	| "HoverTransparency"
	| "PressTransparency"
	| "StrokeColor"
	| "StrokeTransparency"
	| "DividerTransparency"
	| "SheenTransparency"
	| "TintTransparency"
	| "SpecularTransparency"
	| "GlassTransparency"
	| "GlassHoverTransparency"
	| "GlassPressTransparency"
	| "GlassRimTransparency"
	| "GlassSheenTransparency"
	| "GlassInsetColor"
	| "GlassInsetTransparency"
	| "TextSize"
	| "Font"
	| "FontBold"
	| "BlurSize"
	| "BackdropColor"
	| "BackdropTransparency"
	| "ShadowColor"
	| "ShadowTransparency"
	| "ShadowSize"
	| "ShadowOffset"
	| "GlowTransparency"

-- Every key is optional: used by Theme.Apply and by the Theme option of CreateNavigation.
export type LucentThemeOverrides = {
	Accent: Color3?,
	Surface: Color3?,
	SurfaceTransparency: number?,
	Text: Color3?,
	TextMuted: Color3?,
	Highlight: Color3?,
	HoverTransparency: number?,
	PressTransparency: number?,
	StrokeColor: Color3?,
	StrokeTransparency: number?,
	DividerTransparency: number?,
	SheenTransparency: number?,
	TintTransparency: number?,
	SpecularTransparency: number?,
	GlassTransparency: number?,
	GlassHoverTransparency: number?,
	GlassPressTransparency: number?,
	GlassRimTransparency: number?,
	GlassSheenTransparency: number?,
	GlassInsetColor: Color3?,
	GlassInsetTransparency: number?,
	TextSize: number?,
	Font: Enum.Font?,
	FontBold: Enum.Font?,
	BlurSize: number?,
	BackdropColor: Color3?,
	BackdropTransparency: number?,
	ShadowColor: Color3?,
	ShadowTransparency: number?,
	ShadowSize: number?,
	ShadowOffset: number?,
	GlowTransparency: number?,
}

export type LucentLayout = {
	PanelWidth: number,
	HeaderHeight: number,
	RowHeight: number,
	Padding: number,
	Gap: number,
	Corner: number,
	RowCorner: number,
	RimBleedX: number,
	RimBleedY: number,
	IconSize: number,
	LogoSize: number,
	TitleSize: number,
	SubtitleSize: number,
}

export type LucentTheme = {
	-- Fires (key, value) whenever a key changes; components rely on it to re-apply themselves.
	Changed: LucentSignal<LucentThemeKey, any>,
	Layout: LucentLayout,
	Get: (
		((key: "Accent") -> Color3) &
		((key: "Surface") -> Color3) &
		((key: "SurfaceTransparency") -> number) &
		((key: "Text") -> Color3) &
		((key: "TextMuted") -> Color3) &
		((key: "Highlight") -> Color3) &
		((key: "HoverTransparency") -> number) &
		((key: "PressTransparency") -> number) &
		((key: "StrokeColor") -> Color3) &
		((key: "StrokeTransparency") -> number) &
		((key: "DividerTransparency") -> number) &
		((key: "SheenTransparency") -> number) &
		((key: "TintTransparency") -> number) &
		((key: "SpecularTransparency") -> number) &
		((key: "GlassTransparency") -> number) &
		((key: "GlassHoverTransparency") -> number) &
		((key: "GlassPressTransparency") -> number) &
		((key: "GlassRimTransparency") -> number) &
		((key: "GlassSheenTransparency") -> number) &
		((key: "GlassInsetColor") -> Color3) &
		((key: "GlassInsetTransparency") -> number) &
		((key: "TextSize") -> number) &
		((key: "Font") -> Enum.Font) &
		((key: "FontBold") -> Enum.Font) &
		((key: "BlurSize") -> number) &
		((key: "BackdropColor") -> Color3) &
		((key: "BackdropTransparency") -> number) &
		((key: "ShadowColor") -> Color3) &
		((key: "ShadowTransparency") -> number) &
		((key: "ShadowSize") -> number) &
		((key: "ShadowOffset") -> number) &
		((key: "GlowTransparency") -> number)
	),
	Set: (
		((key: "Accent", value: Color3) -> ()) &
		((key: "Surface", value: Color3) -> ()) &
		((key: "SurfaceTransparency", value: number) -> ()) &
		((key: "Text", value: Color3) -> ()) &
		((key: "TextMuted", value: Color3) -> ()) &
		((key: "Highlight", value: Color3) -> ()) &
		((key: "HoverTransparency", value: number) -> ()) &
		((key: "PressTransparency", value: number) -> ()) &
		((key: "StrokeColor", value: Color3) -> ()) &
		((key: "StrokeTransparency", value: number) -> ()) &
		((key: "DividerTransparency", value: number) -> ()) &
		((key: "SheenTransparency", value: number) -> ()) &
		((key: "TintTransparency", value: number) -> ()) &
		((key: "SpecularTransparency", value: number) -> ()) &
		((key: "GlassTransparency", value: number) -> ()) &
		((key: "GlassHoverTransparency", value: number) -> ()) &
		((key: "GlassPressTransparency", value: number) -> ()) &
		((key: "GlassRimTransparency", value: number) -> ()) &
		((key: "GlassSheenTransparency", value: number) -> ()) &
		((key: "GlassInsetColor", value: Color3) -> ()) &
		((key: "GlassInsetTransparency", value: number) -> ()) &
		((key: "TextSize", value: number) -> ()) &
		((key: "Font", value: Enum.Font) -> ()) &
		((key: "FontBold", value: Enum.Font) -> ()) &
		((key: "BlurSize", value: number) -> ()) &
		((key: "BackdropColor", value: Color3) -> ()) &
		((key: "BackdropTransparency", value: number) -> ()) &
		((key: "ShadowColor", value: Color3) -> ()) &
		((key: "ShadowTransparency", value: number) -> ()) &
		((key: "ShadowSize", value: number) -> ()) &
		((key: "ShadowOffset", value: number) -> ()) &
		((key: "GlowTransparency", value: number) -> ())
	),
	Apply: (overrides: LucentThemeOverrides) -> (),
	Reset: () -> (),
}

-- Animation -------------------------------------------------------------------------------------

export type LucentAnimationPreset =
	| "Instant"
	| "Fast"
	| "Smooth"
	| "Expand"
	| "Collapse"
	| "Show"
	| "Hide"
	| "BlurIn"
	| "BlurOut"
	| "Glide"
	| "Page"
	| "PageOut"
	| "Line"
	| "LineOut"

export type LucentAnimation = {
	Presets: {
		Instant: TweenInfo,
		Fast: TweenInfo,
		Smooth: TweenInfo,
		Expand: TweenInfo,
		Collapse: TweenInfo,
		Show: TweenInfo,
		Hide: TweenInfo,
		BlurIn: TweenInfo,
		BlurOut: TweenInfo,
		Glide: TweenInfo,
		Page: TweenInfo,
		PageOut: TweenInfo,
		Line: TweenInfo,
		LineOut: TweenInfo,
	},
	To: (instance: Instance, info: LucentAnimationPreset | TweenInfo, properties: { [string]: any }) -> Tween,
	Snap: (instance: Instance, properties: { [string]: any }) -> (),
	SetText: (label: TextLabel | TextButton | TextBox, text: any, instant: boolean?) -> (),
}

-- Glass -----------------------------------------------------------------------------------------

export type LucentGlassKind = "Raised" | "Inset"

export type LucentGlassOptions = {
	Kind: LucentGlassKind?,
	Accent: boolean?,
	Active: boolean?,
	Corner: number?,
}

export type LucentChipOptions = {
	Height: number?,
	AnchorPoint: Vector2?,
	Position: UDim2?,
	LayoutOrder: number?,
	Accent: boolean?,
}

export type LucentGlassHandle = {
	Object: GuiObject,
	Kind: LucentGlassKind,
	Accent: boolean,
	Sheen: Frame,
	Rim: UIStroke,
	Refresh: (self: LucentGlassHandle, instant: boolean?) -> (),
	SetHover: (self: LucentGlassHandle, hover: boolean) -> (),
	SetPressed: (self: LucentGlassHandle, pressed: boolean) -> (),
	SetActive: (self: LucentGlassHandle, active: boolean) -> (),
	Destroy: (self: LucentGlassHandle) -> (),
}

export type LucentGlass = {
	Apply: (object: GuiObject, options: LucentGlassOptions?) -> LucentGlassHandle,
	Interactive: (button: GuiButton, options: LucentGlassOptions?) -> LucentGlassHandle,
	Chip: (parent: Instance, text: string, options: LucentChipOptions?) -> (Frame, LucentGlassHandle, TextLabel),
	FadeDivider: (divider: GuiObject) -> UIGradient,
}

-- Icons -----------------------------------------------------------------------------------------

-- { Image = ..., RectOffset = Vector2, RectSize = Vector2, Tint = false } for sprite sheets or untinted icons.
export type LucentIconSpec = {
	Image: (string | number)?,
	Id: (string | number)?,
	Asset: (string | number)?,
	Source: (string | number)?,
	RectOffset: Vector2?,
	RectSize: Vector2?,
	Tint: boolean?,
}

-- Anything an `Icon` / `Logo` option accepts: an asset id, getcustomasset result, HTTPS url, Icons.Register name, or a LucentIconSpec
export type LucentIconSource = string | number | LucentIconSpec

export type LucentResolvedIcon = {
	Image: string?,
	Pending: (() -> string?)?,
	RectOffset: Vector2?,
	RectSize: Vector2?,
	Tint: boolean?,
}

export type LucentIconProperties = {
	Icon: LucentIconSource?,
	Name: string?,
	Size: number?,
	Color: Color3?,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	Tint: boolean?,
	Fallback: ("letter" | "dot")?,
}

export type LucentIcon = {
	Root: Frame,
	Set: (self: LucentIcon, icon: LucentIconSource?, name: string?, tint: boolean?) -> (),
	SetColor: (self: LucentIcon, color: Color3, preset: (LucentAnimationPreset | TweenInfo)?) -> (),
	SetName: (self: LucentIcon, name: string?) -> (),
	SetTint: (self: LucentIcon, tint: boolean) -> (),
	SetSize: (self: LucentIcon, size: number, animate: boolean?) -> (),
	IsFallback: (self: LucentIcon) -> boolean,
	Destroy: (self: LucentIcon) -> (),
}

export type LucentIcons = {
	-- the built-in Lucent mark
	Logo: string,
	Register: (name: string, source: LucentIconSource) -> (),
	Unregister: (name: string) -> (),
	Has: (name: string) -> boolean,
	Resolve: (icon: any, depth: number?) -> LucentResolvedIcon?,
	new: (parent: Instance, properties: LucentIconProperties) -> LucentIcon,
}

-- Building blocks -------------------------------------------------------------------------------

export type LucentChevron = {
	Root: Frame,
	SetRotation: (self: LucentChevron, degrees: number, animate: boolean?) -> (),
	SetColor: (self: LucentChevron, color: Color3) -> (),
	Destroy: (self: LucentChevron) -> (),
}

-- The animated background blur + dark tint behind the menu (window.Blur).
export type LucentBlur = {
	Enabled: boolean,
	Size: number?,
	Visible: boolean,
	Backdrop: Frame,
	Effect: BlurEffect?,
	SetVisible: (self: LucentBlur, visible: boolean) -> (),
	SetEnabled: (self: LucentBlur, enabled: boolean) -> (),
	SetSize: (self: LucentBlur, size: number?) -> (),
	Destroy: (self: LucentBlur) -> (),
}

-- A tab's row in the core window.
export type LucentTabButton = {
	Tab: LucentTab,
	Clicked: LucentSignal<()>,
	Root: TextButton,
	Icon: LucentIcon,
	Label: TextLabel,
	Chevron: LucentChevron,
	SetOpen: (self: LucentTabButton, open: boolean) -> (),
	SetCompact: (self: LucentTabButton, compact: boolean, animate: boolean?) -> (),
	SetName: (self: LucentTabButton, name: string) -> (),
	SetIcon: (self: LucentTabButton, icon: LucentIconSource?, tint: boolean?) -> (),
	Destroy: (self: LucentTabButton) -> (),
}

-- The floating, draggable panel a tab opens.
export type LucentTabPanel = {
	Tab: LucentTab,
	Window: LucentWindow,
	Shown: boolean,
	MenuVisible: boolean,
	Collapsed: boolean,
	Placed: boolean,
	CollapsedChanged: LucentSignal<boolean>,
	Root: CanvasGroup,
	Icon: LucentIcon,
	Title: TextLabel,
	Chevron: LucentChevron,
	Content: Frame,
	Strip: ScrollingFrame,
	SetPosition: (self: LucentTabPanel, x: number, y: number) -> (),
	Show: (self: LucentTabPanel) -> (),
	Hide: (self: LucentTabPanel) -> (),
	SetMenuVisible: (self: LucentTabPanel, visible: boolean) -> (),
	SetStripVisible: (self: LucentTabPanel, visible: boolean) -> (),
	SetCollapsed: (self: LucentTabPanel, collapsed: boolean) -> (),
	SetWidth: (self: LucentTabPanel, width: number, animate: boolean?) -> (),
	SetName: (self: LucentTabPanel, name: string) -> (),
	SetIcon: (self: LucentTabPanel, icon: LucentIconSource?, tint: boolean?) -> (),
	Destroy: (self: LucentTabPanel) -> (),
}

-- Elements --------------------------------------------------------------------------------------

-- A piece of text with RichText on by default (Elements/Label). Changes animate unless animate is disabled.
export type LucentLabel = {
	Root: TextLabel,
	Text: string, -- the current text, markup included ("" when cleared)
	Wrapped: boolean,
	Size: number,
	Visible: boolean,
	SetText: (self: LucentLabel, text: string?, animate: boolean?) -> (),
	SetSize: (self: LucentLabel, size: number, animate: boolean?) -> (),
	SetVisible: (self: LucentLabel, visible: boolean, animate: boolean?) -> (),
	Destroy: (self: LucentLabel) -> (),
}

export type LucentLabelClass = {
	-- text: default nil (empty) | wrap: default true | size: default 14 | visible: default true
	new: (parent: Instance, text: string?, wrap: boolean?, size: number?, visible: boolean?) -> LucentLabel,
}

-- Sub-tabs --------------------------------------------------------------------------------------

export type LucentSubTabOptions = {
	Name: string,
	Icon: LucentIconSource?,
	IconTint: boolean?,
	Select: boolean?,
}

export type LucentSubTab = {
	Tab: LucentTab,
	Name: string,
	Icon: LucentIconSource?,
	IconTint: boolean,
	Order: number,
	Selected: LucentSignal<()>,
	Button: TextButton,
	Label: TextLabel,
	Page: CanvasGroup,
	GetContainer: (self: LucentSubTab) -> CanvasGroup,
	CreateLabel: (self: LucentSubTab, text: string?, wrap: boolean?, size: number?, visible: boolean?) -> LucentLabel,
	IsSelected: (self: LucentSubTab) -> boolean,
	Select: (self: LucentSubTab) -> (),
	SetName: (self: LucentSubTab, name: string) -> (),
	SetIcon: (self: LucentSubTab, icon: LucentIconSource?, tint: boolean?) -> (),
	Destroy: (self: LucentSubTab) -> (),
}

-- Tabs ------------------------------------------------------------------------------------------

export type LucentTabOptions = {
	Name: string,
	Icon: LucentIconSource?,
	IconTint: boolean?,
	Open: boolean?,
}

export type LucentTab = {
	Window: LucentWindow,
	Name: string,
	Icon: LucentIconSource?,
	IconTint: boolean,
	Order: number,
	Opened: LucentSignal<()>,
	Closed: LucentSignal<()>,
	SubTabs: { LucentSubTab },
	SubTabChanged: LucentSignal<LucentSubTab>,
	Button: LucentTabButton,
	Panel: LucentTabPanel,
	GetContainer: (self: LucentTab) -> Frame,
	CreateLabel: (self: LucentTab, text: string?, wrap: boolean?, size: number?, visible: boolean?) -> LucentLabel,
	IsOpen: (self: LucentTab) -> boolean,
	Open: (self: LucentTab) -> (),
	Close: (self: LucentTab) -> (),
	Toggle: (self: LucentTab) -> (),
	SetWidth: (self: LucentTab, width: number, animate: boolean?) -> (),
	SetIconTint: (self: LucentTab, tint: boolean) -> (),
	SetName: (self: LucentTab, name: string) -> (),
	SetIcon: (self: LucentTab, icon: LucentIconSource?, tint: boolean?) -> (),
	AddSubTab: (self: LucentTab, config: LucentSubTabOptions) -> LucentSubTab,
	GetSubTabs: (self: LucentTab) -> { LucentSubTab },
	GetSubTab: (self: LucentTab, name: string) -> LucentSubTab?,
	GetSelectedSubTab: (self: LucentTab) -> LucentSubTab?,
	SelectSubTab: (self: LucentTab, target: (LucentSubTab | string)?) -> (),
	RemoveSubTab: (self: LucentTab, target: (LucentSubTab | string)?) -> (),
	Destroy: (self: LucentTab) -> (),
}

-- Window (the core navigation window) ------------------------------------------------------------

export type LucentToggleKey = Enum.KeyCode | string | false

export type LucentNavigationOptions = {
	Title: string?,
	Subtitle: string?,
	Logo: (LucentIconSource | false)?,
	LogoSize: number?,
	Position: Vector2?,
	Width: number?,
	Compact: boolean?,
	Draggable: boolean?,
	UnlockCursor: boolean?,
	DragSmoothing: (number | false)?,
	ToggleKey: LucentToggleKey?,
	Visible: boolean?,
	Blur: boolean?,
	BlurSize: number?,
	Theme: LucentThemeOverrides?,
}

export type LucentWindow = {
	Gui: ScreenGui,
	Root: CanvasGroup,
	Tabs: { LucentTab },
	Blur: LucentBlur,
	TabAdded: LucentSignal<LucentTab>,
	TabRemoved: LucentSignal<LucentTab>,
	VisibleChanged: LucentSignal<boolean>,
	CollapsedChanged: LucentSignal<boolean>,
	CompactChanged: LucentSignal<boolean>,
	Destroyed: LucentSignal<()>,

	-- Header
	SetTitle: (self: LucentWindow, text: string, animate: boolean?) -> (),
	SetSubtitle: (self: LucentWindow, text: (string | false)?, animate: boolean?) -> (),
	SetLogo: (self: LucentWindow, source: (LucentIconSource | false)?, tint: boolean?, animate: boolean?) -> (),
	SetLogoSize: (self: LucentWindow, size: number, animate: boolean?) -> (),
	SetLogoTint: (self: LucentWindow, tint: boolean) -> (),

	-- Window
	GetGui: (self: LucentWindow) -> ScreenGui,
	GetList: (self: LucentWindow) -> Frame,
	GetTabs: (self: LucentWindow) -> { LucentTab },
	GetTab: (self: LucentWindow, name: string) -> LucentTab?,
	SetPosition: (self: LucentWindow, position: Vector2, animate: boolean?) -> (),
	GetPosition: (self: LucentWindow) -> Vector2,
	SetWidth: (self: LucentWindow, width: number, animate: boolean?) -> (),
	SetCompact: (self: LucentWindow, compact: boolean, animate: boolean?) -> (),
	IsCompact: (self: LucentWindow) -> boolean,
	ToggleCompact: (self: LucentWindow, animate: boolean?) -> (),
	SetCollapsed: (self: LucentWindow, collapsed: boolean, animate: boolean?) -> (),
	IsCollapsed: (self: LucentWindow) -> boolean,
	ToggleCollapsed: (self: LucentWindow, animate: boolean?) -> (),
	SetDraggable: (self: LucentWindow, enabled: boolean) -> (),
	IsDraggable: (self: LucentWindow) -> boolean,
	SetDragSmoothing: (self: LucentWindow, smoothing: (number | false)?) -> (),
	GetDragSmoothing: (self: LucentWindow) -> (number | false)?,
	SetUnlockCursor: (self: LucentWindow, enabled: boolean) -> (),
	GetUnlockCursor: (self: LucentWindow) -> boolean,
	Raise: (self: LucentWindow, guiObject: GuiObject) -> (),

	-- Visibility
	IsVisible: (self: LucentWindow) -> boolean,
	SetVisible: (self: LucentWindow, visible: boolean) -> (),
	Show: (self: LucentWindow) -> (),
	Hide: (self: LucentWindow) -> (),
	Toggle: (self: LucentWindow) -> (),
	SetToggleKey: (self: LucentWindow, key: LucentToggleKey?) -> (),
	GetToggleKey: (self: LucentWindow) -> Enum.KeyCode?,
	SetBlur: (self: LucentWindow, enabled: boolean, size: number?) -> (),
	SetBlurSize: (self: LucentWindow, size: number?) -> (),

	-- Tabs
	CreateTab: (self: LucentWindow, config: LucentTabOptions) -> LucentTab,
	AddTab: (self: LucentWindow, config: LucentTabOptions) -> LucentTab,
	RemoveTab: (self: LucentWindow, tab: LucentTab) -> (),
	PlaceTab: (self: LucentWindow, tab: LucentTab) -> (),
	Destroy: (self: LucentWindow) -> (),
}

-- The library ------------------------------------------------------------------------------------

-- The built-in images (Lucent.Assets). The installer downloads them with the modules.
export type LucentAssets = {
	Path: (name: string) -> string,
	Get: (name: string) -> (string?, (() -> string?)?),
}

export type Lucent = {
	Version: string,
	Theme: LucentTheme,
	Icons: LucentIcons,
	Animation: LucentAnimation,
	Glass: LucentGlass,
	Assets: LucentAssets,
	Label: LucentLabelClass,
	Navigation: LucentWindow?, -- the current core window; nil before CreateNavigation / after it was destroyed
	CreateNavigation: (self: Lucent, options: LucentNavigationOptions?) -> LucentWindow,
	GetNavigation: (self: Lucent) -> LucentWindow?,
	Destroy: (self: Lucent) -> (),
}
