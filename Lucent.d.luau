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
	| "Danger"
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
	| "BlurStrength"
	| "BlurColor"
	| "BlurTransparency"
	| "BackdropColor"
	| "BackdropTransparency"
	| "DialogBackdropTransparency"
	| "ShadowColor"
	| "ShadowTransparency"
	| "ShadowSize"
	| "ShadowOffset"
	| "InsetShadowTransparency"
	| "ParticleTransparency"
	| "GlowTransparency"
	| "NotifyUrgent"
	| "NotifyWarning"
	| "NotifyLow"

export type LucentBlurStrength = "Light" | "Medium" | "Heavy"

-- "Auto": UIBlur and the full-screen blur until Roblox draws UIBlur in live games. "Native": only UIBlur. "Screen": only the full-screen blur.
export type LucentBlurMode = "Auto" | "Native" | "Screen"

-- Every key is optional: used by Theme.Apply and by the Theme option of CreateNavigation.
export type LucentThemeOverrides = {
	Accent: Color3?,
	Surface: Color3?,
	SurfaceTransparency: number?,
	Text: Color3?,
	TextMuted: Color3?,
	Highlight: Color3?,
	Danger: Color3?,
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
	Font: (Font | Enum.Font)?,
	FontBold: (Font | Enum.Font)?,
	BlurSize: number?,
	BlurStrength: LucentBlurStrength?,
	BlurColor: Color3?,
	BlurTransparency: number?,
	BackdropColor: Color3?,
	BackdropTransparency: number?,
	DialogBackdropTransparency: number?,
	ShadowColor: Color3?,
	ShadowTransparency: number?,
	ShadowSize: number?,
	ShadowOffset: number?,
	InsetShadowTransparency: number?,
	ParticleTransparency: number?,
	GlowTransparency: number?,
	NotifyUrgent: Color3?,
	NotifyWarning: Color3?,
	NotifyLow: Color3?,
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
		((key: "Danger") -> Color3) &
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
		((key: "Font") -> Font) &
		((key: "FontBold") -> Font) &
		((key: "BlurSize") -> number) &
		((key: "BlurStrength") -> LucentBlurStrength) &
		((key: "BlurColor") -> Color3) &
		((key: "BlurTransparency") -> number) &
		((key: "BackdropColor") -> Color3) &
		((key: "BackdropTransparency") -> number) &
		((key: "DialogBackdropTransparency") -> number) &
		((key: "ShadowColor") -> Color3) &
		((key: "ShadowTransparency") -> number) &
		((key: "ShadowSize") -> number) &
		((key: "ShadowOffset") -> number) &
		((key: "InsetShadowTransparency") -> number) &
		((key: "ParticleTransparency") -> number) &
		((key: "GlowTransparency") -> number) &
		((key: "NotifyUrgent") -> Color3) &
		((key: "NotifyWarning") -> Color3) &
		((key: "NotifyLow") -> Color3)
	),
	Set: (
		((key: "Accent", value: Color3) -> ()) &
		((key: "Surface", value: Color3) -> ()) &
		((key: "SurfaceTransparency", value: number) -> ()) &
		((key: "Text", value: Color3) -> ()) &
		((key: "TextMuted", value: Color3) -> ()) &
		((key: "Highlight", value: Color3) -> ()) &
		((key: "Danger", value: Color3) -> ()) &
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
		((key: "Font", value: Font | Enum.Font) -> ()) &
		((key: "FontBold", value: Font | Enum.Font) -> ()) &
		((key: "BlurSize", value: number) -> ()) &
		((key: "BlurStrength", value: LucentBlurStrength) -> ()) &
		((key: "BlurColor", value: Color3) -> ()) &
		((key: "BlurTransparency", value: number) -> ()) &
		((key: "BackdropColor", value: Color3) -> ()) &
		((key: "BackdropTransparency", value: number) -> ()) &
		((key: "DialogBackdropTransparency", value: number) -> ()) &
		((key: "ShadowColor", value: Color3) -> ()) &
		((key: "ShadowTransparency", value: number) -> ()) &
		((key: "ShadowSize", value: number) -> ()) &
		((key: "ShadowOffset", value: number) -> ()) &
		((key: "InsetShadowTransparency", value: number) -> ()) &
		((key: "ParticleTransparency", value: number) -> ()) &
		((key: "GlowTransparency", value: number) -> ()) &
		((key: "NotifyUrgent", value: Color3) -> ()) &
		((key: "NotifyWarning", value: Color3) -> ()) &
		((key: "NotifyLow", value: Color3) -> ())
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

-- Anything an Icon / Logo option accepts: an asset id, getcustomasset result, HTTPS url, Icons.Register name, the name of a Lucide icon ("home"), or a LucentIconSpec
export type LucentIconSource = string | number | LucentIconSpec

export type LucentResolvedIcon = {
	Image: string?,
	Pending: (() -> (string?, LucentIconSpec?))?,
	Quiet: boolean?,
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
	Fallback: ("letter" | "dot" | "none")?,
}

export type LucentIcon = {
	Root: Frame,
	Set: (self: LucentIcon, icon: LucentIconSource?, name: string?, tint: boolean?) -> (),
	SetColor: (self: LucentIcon, color: Color3, preset: (LucentAnimationPreset | TweenInfo)?) -> (),
	SetTransparency: (self: LucentIcon, value: number, preset: (LucentAnimationPreset | TweenInfo)?) -> (),
	SetName: (self: LucentIcon, name: string?) -> (),
	SetTint: (self: LucentIcon, tint: boolean) -> (),
	SetSize: (self: LucentIcon, size: number, animate: boolean?) -> (),
	IsFallback: (self: LucentIcon) -> boolean,
	Destroy: (self: LucentIcon) -> (),
}

-- The Lucide icons (through Molto, see Assets/Lucide). Names are case-insensitive: "home", "Chevron_Right", "lucide:moon".
export type LucentLucide = {
	Normalize: (text: any) -> string?,
	Load: () -> (any?, string?),
	IsLoaded: () -> boolean,
	HasFailed: () -> boolean,
	Get: (name: string) -> LucentIconSpec?,
	IsMissing: (name: string) -> boolean,
	Fetch: (name: string) -> LucentIconSpec?,
	Prefetch: (names: { string }) -> (),
	List: () -> { string }?,
}

export type LucentIcons = {
	Logo: string,
	Lucide: LucentLucide,
	Builtin: { [string]: string },
	Prefetch: (names: { string }?) -> (),
	Register: (name: string, source: LucentIconSource) -> boolean,
	Unregister: (name: string) -> (),
	Has: (name: string) -> boolean,
	Resolve: (icon: LucentIconSource?, depth: number?) -> LucentResolvedIcon?,
	new: (parent: Instance, properties: LucentIconProperties) -> LucentIcon,
}

-- Building blocks -------------------------------------------------------------------------------

export type LucentChevron = {
	Root: Frame,
	SetRotation: (self: LucentChevron, degrees: number, animate: boolean?) -> (),
	SetColor: (self: LucentChevron, color: Color3) -> (),
	Destroy: (self: LucentChevron) -> (),
}

-- The background blur + dark tint behind the menu (window.Blur).
export type LucentBlur = {
	Enabled: boolean,
	Mode: LucentBlurMode,
	Size: number?,
	Visible: boolean,
	Backdrop: Frame,
	Effect: BlurEffect?,
	SetVisible: (self: LucentBlur, visible: boolean) -> (),
	SetEnabled: (self: LucentBlur, enabled: boolean | LucentBlurMode) -> (),
	SetSize: (self: LucentBlur, size: number?) -> (),
	Destroy: (self: LucentBlur) -> (),
}

-- Effects ---------------------------------------------------------------------------------------
-- The native effects Lucent is drawn with.

export type LucentNativeBlur = {
	Object: GuiObject,
	Priority: number,
	Instance: Instance?, -- the UIBlur
	SetLevel: (self: LucentNativeBlur, level: number) -> (),
	Destroy: (self: LucentNativeBlur) -> (),
}

export type LucentParticles = {
	Instance: Instance?, -- the ParticleEmitter2D
	SetColor: (self: LucentParticles, color: Color3) -> (),
	SetEnabled: (self: LucentParticles, enabled: boolean) -> (),
	Destroy: (self: LucentParticles) -> (),
}

export type LucentParticleOptions = {
	Color: Color3?,
	Rate: number?,
	Size: number?,
	Speed: number?,
	Lifetime: number?,
	ZIndex: number?,
}

export type LucentDepthKind = "Well" | "Knob" | "Button" | "Surface"

export type LucentEffects = {
	Blur: {
		Supported: boolean,
		Released: boolean,
		Limit: number,
		AreaLimit: number,
		Attach: (object: GuiObject, options: { Priority: number?, Level: number? }?) -> LucentNativeBlur,
	},
	Particles: {
		Supported: boolean,
		Limit: number,
		Ambient: (object: GuiObject, options: LucentParticleOptions?) -> LucentParticles,
	},
	Depth: {
		Supported: boolean,
		Apply: (object: GuiObject, kind: LucentDepthKind, amount: number?) -> Instance?,
		Inside: (root: GuiObject, kind: LucentDepthKind, amount: number?) -> Instance?,
	},
	Supported: () -> { Blur: boolean, Particles: boolean, Depth: boolean },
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

export type LucentLabelConfig = {
	GlobalSearch: boolean?,
	Keywords: ({ string } | string)?,
	DependsOn: LucentDependsOn?,
	Text: string?,
	Wrap: boolean?,
	Size: number?,
	Visible: boolean?,
}

export type LucentDividerConfig = {
	GlobalSearch: boolean?,
	Keywords: ({ string } | string)?,
	DependsOn: LucentDependsOn?,
	Text: string?,
	Margin: number?,
	MarginTop: number?,
	MarginBottom: number?,
}

-- A piece of text with RichText on by default (Elements/Label). Changes animate unless animate is disabled.
export type LucentLabel = {
	Root: TextLabel,
	Text: string,
	Wrapped: boolean,
	Size: number,
	Visible: boolean,
	SetText: (self: LucentLabel, text: string?, animate: boolean?) -> (),
	SetSize: (self: LucentLabel, size: number, animate: boolean?) -> (),
	SetVisible: (self: LucentLabel, visible: boolean, animate: boolean?) -> (),
	AddKeyPicker: (self: LucentLabel, config: LucentKeyPickerConfig?) -> LucentKeyPicker,
	AddColorpicker: (self: LucentLabel, config: LucentColorpickerConfig?) -> LucentColorpicker,
	AddSettings: (self: LucentLabel, config: LucentSettingsConfig?) -> LucentSettings,
	Destroy: (self: LucentLabel) -> (),
}

-- Text: default nil (empty) | Wrap: default true | Size: default 14 | Visible: default true
export type LucentLabelClass = {
	new: (parent: Instance, config: LucentLabelConfig?) -> LucentLabel,
}

-- A list of selectable values (Elements/Dropdown)..
export type LucentDropdownDivider = { Title: string? }

export type LucentDropdownConfig = {
	GlobalSearch: boolean?,
	Keywords: ({ string } | string)?,
	DependsOn: LucentDependsOn?,
	Name: string?,
	Text: string?,
	Values: { [any]: any }?,
	Default: any?,
	Multi: boolean?,
	DragSelect: boolean?,
	AllowNone: boolean?,
	Searchable: boolean?,
	MaxVisible: number?,
	SpecialType: ("Player" | "Team")?,
	ExcludeLocalPlayer: boolean?,
	PlayerImages: boolean?,
	DisabledValues: { any }?,
	KeepDisabledPosition: boolean?,
	AutoWidth: boolean?,
	ValueImages: { [any]: string | number }?,
	Callback: ((value: any) -> ())?,
	Tooltip: string?,
	DisabledTooltip: string?,
	Disabled: boolean?,
	Visible: boolean?,
}

export type LucentDropdownSetValueOptions = {
	Callback: boolean?,
}

export type LucentDropdown = {
	Name: string?,
	Value: any,
	Values: { [any]: any },
	Multi: boolean,
	DragSelect: boolean,
	AllowNone: boolean,
	Searchable: boolean,
	MaxVisible: number,
	SpecialType: string?,
	AutoWidth: boolean,
	Disabled: boolean,
	Visible: boolean,
	Changed: LucentSignal<any>,
	Root: Frame,
	Instance: TextButton,
	SetValue: (self: LucentDropdown, value: any, options: LucentDropdownSetValueOptions?) -> (),
	SetValues: (self: LucentDropdown, values: { [any]: any }) -> (),
	AddValues: (self: LucentDropdown, values: { [any]: any }) -> (),
	SetDisabledValues: (self: LucentDropdown, values: { any }) -> (),
	AddDisabledValues: (self: LucentDropdown, values: { any }) -> (),
	SetValueImages: (self: LucentDropdown, images: { [any]: string | number }) -> (),
	AddValueImages: (self: LucentDropdown, images: { [any]: string | number }) -> (),
	SetName: (self: LucentDropdown, name: string?) -> (),
	SetDisabled: (self: LucentDropdown, disabled: boolean) -> (),
	SetVisible: (self: LucentDropdown, visible: boolean, animate: boolean?) -> (),
	SetDragSelect: (self: LucentDropdown, enabled: boolean) -> (),
	GetActiveValues: (self: LucentDropdown) -> { any },
	OnChanged: (self: LucentDropdown, callback: (value: any) -> ()) -> { Disconnect: (self: any) -> () },
	AddSettings: (self: LucentDropdown, config: LucentSettingsConfig?) -> LucentSettings,
	Destroy: (self: LucentDropdown) -> (),
}

export type LucentDropdownClass = {
	new: (parent: Instance, config: LucentDropdownConfig?) -> LucentDropdown,
	Divider: (title: string?) -> LucentDropdownDivider,
}

-- A draggable value with a name, optional prefix/suffix and typed input (Elements/Slider).
export type LucentSliderConfig = {
	GlobalSearch: boolean?,
	Keywords: ({ string } | string)?,
	DependsOn: LucentDependsOn?,
	Name: string?,
	Text: string?,
	Default: number?,
	Min: number?,
	Max: number?,
	Rounding: number?,
	Step: number?,
	Prefix: string?,
	Suffix: string?,
	Compact: boolean?,
	HideMax: boolean?,
	Callback: ((value: number) -> ())?,
	Tooltip: string?,
	DisabledTooltip: string?,
	AllowInput: boolean?,
	AllowOutOfRange: boolean?,
	Disabled: boolean?,
	Visible: boolean?,
}

export type LucentSliderSetValueOptions = {
	Callback: boolean?,
}

export type LucentSlider = {
	Name: string,
	Value: number,
	Min: number,
	Max: number,
	Rounding: number,
	Step: number?,
	Prefix: string,
	Suffix: string,
	Compact: boolean,
	HideMax: boolean,
	AllowInput: boolean,
	AllowOutOfRange: boolean,
	Disabled: boolean,
	Visible: boolean,
	Changed: LucentSignal<number>,
	Root: Frame,
	Instance: TextButton,
	SetValue: (self: LucentSlider, value: number, options: LucentSliderSetValueOptions?) -> (),
	SetName: (self: LucentSlider, name: string) -> (),
	SetMin: (self: LucentSlider, min: number) -> (),
	SetMax: (self: LucentSlider, max: number) -> (),
	SetDisabled: (self: LucentSlider, disabled: boolean) -> (),
	SetVisible: (self: LucentSlider, visible: boolean, animate: boolean?) -> (),
	SetPrefix: (self: LucentSlider, text: string?) -> (),
	SetSuffix: (self: LucentSlider, text: string?) -> (),
	OnChanged: (self: LucentSlider, callback: (value: number) -> ()) -> { Disconnect: (self: any) -> () },
	Destroy: (self: LucentSlider) -> (),
}

export type LucentSliderClass = {
	new: (parent: Instance, config: LucentSliderConfig?) -> LucentSlider,
}

-- A text box with a name above it, optionally a numeric stepper (Elements/Input). Created with Tab:AddInput / SubTab:AddInput.
export type LucentInputMode = "Alphabetic" | "Alphanumeric" | "Numeric"

export type LucentInputConfig = {
	GlobalSearch: boolean?,
	Keywords: ({ string } | string)?,
	DependsOn: LucentDependsOn?,
	Name: string?,
	Text: string?,
	Default: (string | number)?,
	InputMode: LucentInputMode?,
	ClearOnFocus: boolean?,
	Placeholder: string?,
	AllowEmpty: (boolean | string)?,
	MaxLength: number?,
	Tooltip: string?,
	DisabledTooltip: string?,
	Callback: ((value: any) -> ())?,
	CallbackOnEnter: boolean?,
	Disabled: boolean?,
	Visible: boolean?,
	-- InputMode = "Numeric" only:
	Minimum: number?,
	Maximum: number?,
	Stepper: { Step: number?, Rounding: number? }?,
}

export type LucentInputSetTextOptions = {
	Callback: boolean?,
}

export type LucentInput = {
	Name: string,
	Mode: LucentInputMode,
	Value: any,
	Minimum: number?,
	Maximum: number?,
	Step: number?,
	Rounding: number?,
	Disabled: boolean,
	Visible: boolean,
	Changed: LucentSignal<any>,
	Cell: Frame,
	SetName: (self: LucentInput, name: string) -> (),
	SetText: (self: LucentInput, text: any, options: LucentInputSetTextOptions?) -> (),
	SetDisabled: (self: LucentInput, disabled: boolean) -> (),
	SetVisible: (self: LucentInput, visible: boolean, animate: boolean?) -> (),
	OnChanged: (self: LucentInput, callback: (value: any) -> ()) -> { Disconnect: (self: any) -> () },
	AddButton: (self: LucentInput, config: LucentButtonConfig) -> LucentButton,
	AddSettings: (self: LucentInput, config: LucentSettingsConfig?) -> LucentSettings,
	Destroy: (self: LucentInput) -> (),
}

export type LucentInputClass = {
	new: (parent: Instance, config: LucentInputConfig?) -> LucentInput,
}

-- A switch or checkbox row (Elements/Toggle). Created with Tab:AddToggle / SubTab:AddToggle.
export type LucentToggleConfig = {
	GlobalSearch: boolean?,
	Keywords: ({ string } | string)?,
	DependsOn: LucentDependsOn?,
	Name: string?,
	Text: string?,
	Default: boolean?,
	Tooltip: string?,
	DisabledTooltip: string?,
	Checkbox: boolean?,
	Callback: ((state: boolean) -> ())?,
	Dangerous: boolean?,
	Disabled: boolean?,
	Visible: boolean?,
}

export type LucentToggleSetStateOptions = {
	Callback: boolean?,
}

export type LucentToggle = {
	Name: string,
	Value: boolean,
	Checkbox: boolean,
	Dangerous: boolean,
	Disabled: boolean,
	Visible: boolean,
	Tooltip: string?,
	DisabledTooltip: string?,
	Changed: LucentSignal<boolean>,
	Root: Frame,
	Instance: TextButton,
	SetState: (self: LucentToggle, state: boolean, options: LucentToggleSetStateOptions?) -> (),
	SetName: (self: LucentToggle, name: string) -> (),
	SetDisabled: (self: LucentToggle, disabled: boolean) -> (),
	SetVisible: (self: LucentToggle, visible: boolean, animate: boolean?) -> (),
	OnChanged: (self: LucentToggle, callback: (state: boolean) -> ()) -> { Disconnect: (self: any) -> () },
	AddKeyPicker: (self: LucentToggle, config: LucentKeyPickerConfig?) -> LucentKeyPicker,
	AddColorpicker: (self: LucentToggle, config: LucentColorpickerConfig?) -> LucentColorpicker,
	AddSettings: (self: LucentToggle, config: LucentSettingsConfig?) -> LucentSettings,
	Destroy: (self: LucentToggle) -> (),
}

export type LucentToggleClass = {
	new: (parent: Instance, config: LucentToggleConfig?) -> LucentToggle,
}

-- A key badge chained onto a Toggle, Button or Label (Elements/KeyPicker).
-- button:AddKeyPicker(config), label:AddKeyPicker(config), or on a row of its own with Tab:AddKeyPicker.
export type LucentKeyPickerMode = "Toggle" | "Hold" | "Always" | "Press"

export type LucentKeyPickerConfig = {
	GlobalSearch: boolean?,
	Keywords: ({ string } | string)?,
	DependsOn: LucentDependsOn?,
	Name: string?,
	Default: (string | EnumItem)?,
	Mode: LucentKeyPickerMode?,
	SyncState: boolean?,
	WaitForCallback: boolean?,
	Modes: { LucentKeyPickerMode }?,
	Disabled: boolean?,
	NoUI: boolean?,
	Blacklist: { string | EnumItem }?,
	Callback: ((state: boolean) -> ())?,
	ChangedCallback: ((key: string, mode: LucentKeyPickerMode) -> ())?,
	Clicked: (() -> ())?,
	Text: string?,
}

export type LucentKeyPicker = {
	Name: string,
	Value: string,
	Mode: LucentKeyPickerMode,
	Modes: { LucentKeyPickerMode },
	SyncState: boolean,
	WaitForCallback: boolean,
	Disabled: boolean,
	NoUI: boolean,
	Changed: LucentSignal<string, LucentKeyPickerMode, boolean>,
	Instance: TextButton,
	Label: LucentLabel?,
	SetValue: ((self: LucentKeyPicker, key: (string | EnumItem)?, mode: LucentKeyPickerMode?) -> ())
		& ((self: LucentKeyPicker, value: { string | LucentKeyPickerMode }) -> ())
		& ((self: LucentKeyPicker, value: { Key: (string | EnumItem)?, Mode: LucentKeyPickerMode? }) -> ()),
	GetState: (self: LucentKeyPicker) -> boolean,
	GetKeyText: (self: LucentKeyPicker) -> string,
	SetName: (self: LucentKeyPicker, name: string) -> (),
	SetNoUI: (self: LucentKeyPicker, noUI: boolean) -> (),
	SetDisabled: (self: LucentKeyPicker, disabled: boolean) -> (),
	OnClick: (self: LucentKeyPicker, callback: (() -> ())?) -> (),
	OnChanged: (self: LucentKeyPicker, callback: ((key: string, mode: LucentKeyPickerMode) -> ())?) -> (),
	SetCallback: (self: LucentKeyPicker, callback: ((state: boolean) -> ())?) -> (),
	Destroy: (self: LucentKeyPicker) -> (),
}

export type LucentKeyPickerClass = {
	new: (host: LucentToggle | LucentButton | LucentLabel, config: LucentKeyPickerConfig?) -> LucentKeyPicker,
}

-- A color swatch chained onto a Toggle or Label (Elements/Colorpicker). Click to open the picking dialog, double click for rainbow.
export type LucentColorpickerConfig = {
	GlobalSearch: boolean?,
	Keywords: ({ string } | string)?,
	DependsOn: LucentDependsOn?,
	Name: string?,
	Text: string?,
	Default: Color3?,
	Title: string?,
	Transparency: (number | boolean)?,
	Resizable: boolean?,
	Callback: ((color: Color3, transparency: number?) -> ())?,
}

-- HSV components, each from 0 to 1: { h, s, v }, { H = h, S = s, V = v } or a Vector3.
export type LucentColorpickerHSV = { number } | { H: number, S: number, V: number } | Vector3
export type LucentColorpickerSetOptions = { Callback: boolean? }

export type LucentColorpicker = {
	Name: string,
	Title: string?,
	Value: Color3,
	Transparency: number?,
	Resizable: boolean,
	Rainbow: boolean,
	Changed: LucentSignal<Color3, number?>,
	Instance: CanvasGroup,
	Label: LucentLabel?,
	SetValue: (
		self: LucentColorpicker,
		value: Color3 | LucentColorpickerHSV,
		transparency: (number | LucentColorpickerSetOptions)?,
		options: LucentColorpickerSetOptions?
	) -> (),
	SetValueRGB: (
		self: LucentColorpicker,
		color: Color3,
		transparency: (number | LucentColorpickerSetOptions)?,
		options: LucentColorpickerSetOptions?
	) -> (),
	SetValueHSV: (
		self: LucentColorpicker,
		hsv: LucentColorpickerHSV,
		transparency: (number | LucentColorpickerSetOptions)?,
		options: LucentColorpickerSetOptions?
	) -> (),
	SetRainbow: (self: LucentColorpicker, enabled: boolean) -> (),
	OnChanged: (self: LucentColorpicker, callback: (color: Color3, transparency: number?) -> ()) -> LucentConnection,
	Destroy: (self: LucentColorpicker) -> (),
}

export type LucentColorpickerClass = {
	new: (host: LucentToggle | LucentLabel, config: LucentColorpickerConfig?) -> LucentColorpicker,
	ResetOnRainbowOff: boolean,
}

-- The floating list of every KeyPicker (Systems/KeybindMenu). Lucent.KeybindMenu; its Instance is Lucent.KeybindFrame.
export type LucentKeybindMenu = {
	Frame: CanvasGroup,
	Root: CanvasGroup,
	VisibleChanged: LucentSignal<boolean>,
	CollapsedChanged: LucentSignal<boolean>,
	IsVisible: (self: LucentKeybindMenu) -> boolean,
	SetVisible: (self: LucentKeybindMenu, visible: boolean) -> (),
	ToggleVisible: (self: LucentKeybindMenu) -> (),
	IsCollapsed: (self: LucentKeybindMenu) -> boolean,
	SetCollapsed: (self: LucentKeybindMenu, collapsed: boolean, animate: boolean?) -> (),
	ToggleCollapsed: (self: LucentKeybindMenu, animate: boolean?) -> (),
	SetPosition: (self: LucentKeybindMenu, position: Vector2) -> (),
	GetPosition: (self: LucentKeybindMenu) -> Vector2,
	Refresh: (self: LucentKeybindMenu) -> (),
	Destroy: (self: LucentKeybindMenu) -> (),
}

-- A glass button (Elements/Button). Created with Tab:AddButton / SubTab:AddButton, or chained with Button:AddButton.
export type LucentButtonConfig = {
	GlobalSearch: boolean?,
	Keywords: ({ string } | string)?,
	DependsOn: LucentDependsOn?,
	Text: string?,
	Func: (() -> ())?,
	Icon: LucentIconSource?,
	Safety: boolean?,
	Tooltip: string?,
	DisabledTooltip: string?,
	Dangerous: boolean?,
	Disabled: boolean?,
	Visible: boolean?,
}

export type LucentButton = {
	Type: "Button" | "SubButton",
	Text: string,
	Func: (() -> ())?,
	Icon: LucentIconSource?,
	Safety: boolean,
	Tooltip: string?,
	DisabledTooltip: string?,
	Dangerous: boolean,
	Disabled: boolean,
	Visible: boolean,
	Instance: TextButton,
	Cell: Frame,
	SetIcon: (self: LucentButton, icon: LucentIconSource?, tint: boolean?) -> (),
	SetDisabled: (self: LucentButton, disabled: boolean) -> (),
	AddKeyPicker: (self: LucentButton, config: LucentKeyPickerConfig?) -> LucentKeyPicker,
	AddSettings: (self: LucentButton, config: LucentSettingsConfig?) -> LucentSettings,
	SetVisible: (self: LucentButton, visible: boolean, animate: boolean?) -> (),
	AddButton: (self: LucentButton, config: LucentButtonConfig) -> LucentButton,
	AddInput: (self: LucentButton, config: LucentInputConfig) -> LucentInput,
	Destroy: (self: LucentButton) -> (),
}

export type LucentButtonClass = {
	new: (parent: Instance, config: LucentButtonConfig?) -> LucentButton,
}

-- A visual separator, optionally with text in the middle (Elements/Divider). It has no options and no callbacks.
export type LucentDivider = {
	Root: Frame,
	Text: string?,
	MarginTop: number,
	MarginBottom: number,
	Destroy: (self: LucentDivider) -> (),
}

export type LucentDividerClass = {
	new: (parent: Instance, config: LucentDividerConfig?) -> LucentDivider,
}

-- A static picture (Elements/Image). Hidden images give their space back.
export type LucentImageConfig = {
	Image: (string | number)?,
	Transparency: number?,
	BackgroundTransparency: number?,
	TintColor: Color3?,
	Color: Color3?,
	Height: number?,
	RectOffset: Vector2?,
	RectSize: Vector2?,
	ScaleType: (Enum.ScaleType | string)?,
	Callback: ((image: string) -> ())?,
	Visible: boolean?,
	DependsOn: any?,
}

export type LucentImage = {
	Root: Frame,
	Instance: ImageLabel,
	Image: string,
	Transparency: number,
	BackgroundTransparency: number,
	TintColor: Color3,
	Height: number,
	RectOffset: Vector2,
	RectSize: Vector2,
	ScaleType: Enum.ScaleType,
	Visible: boolean,
	Callback: (image: string) -> (),
	SetImage: (self: LucentImage, image: string | number) -> (),
	SetTransparency: (self: LucentImage, transparency: number, animate: boolean?) -> (),
	SetBackgroundTransparency: (self: LucentImage, transparency: number, animate: boolean?) -> (),
	SetTintColor: (self: LucentImage, color: Color3, animate: boolean?) -> (),
	SetColor: (self: LucentImage, color: Color3, animate: boolean?) -> (),
	SetHeight: (self: LucentImage, height: number, animate: boolean?) -> (),
	SetRectOffset: (self: LucentImage, offset: Vector2) -> (),
	SetRectSize: (self: LucentImage, size: Vector2) -> (),
	SetScaleType: (self: LucentImage, scaleType: Enum.ScaleType | string) -> (),
	SetVisible: (self: LucentImage, visible: boolean, animate: boolean?) -> (),
	Destroy: (self: LucentImage) -> (),
}

export type LucentImageClass = {
	new: (parent: Instance, config: LucentImageConfig?) -> LucentImage,
}

-- Notifications (Elements/Notification, Systems/Notifier) ---------------------------------------

-- "High" enables everything. "Low" turns off the real-time blur, the glass layers, the shadows and the extra search effects.
export type LucentQuality = "High" | "Low"

export type LucentNotifySide = "TopLeft" | "TopRight" | "BottomLeft" | "BottomRight"

-- A name from CreateNavigation({ Notifications = { Priority } }) or a number
export type LucentNotifyPriorityValue = string | number

export type LucentNotifyPriorities = { [string]: number }

-- "Button": a Closable notification has a close button. "Click": no button, a click on the notification closes it.
export type LucentNotifyCloseMethod = "Button" | "Click"

-- CreateNavigation({ Notifications = ... })
export type LucentNotificationsOptions = {
	Side: LucentNotifySide?,
	Cap: (number | false)?,
	Priority: LucentNotifyPriorities?,
	CloseMethod: LucentNotifyCloseMethod?,
	OnError: boolean?,
}

export type LucentNotificationCloseReason = "Expired" | "Closed" | "Dismissed" | "Cleared"

export type LucentNotificationConfig = {
	Title: string?,
	TitleColor: Color3?,
	Subtitle: string?,
	SubtitleColor: Color3?,
	Duration: number?,
	Persist: boolean?,
	Priority: LucentNotifyPriorityValue?,
	SoundId: (string | number)?,
	Volume: number?,
	Icon: LucentIconSource?,
	IconColor: Color3?,
	Source: (string | false)?,
	Closable: boolean?,
	Callback: ((reason: LucentNotificationCloseReason) -> ())?,
}

export type LucentNotification = {
	Title: string,
	Subtitle: string,
	Duration: number,
	Persist: boolean,
	Closable: boolean,
	Priority: number,
	PriorityName: string?,
	Source: string?,
	State: "Queued" | "Shown" | "Closed",
	Closed: boolean,
	SetTitle: (self: LucentNotification, text: string) -> (),
	SetSubtitle: (self: LucentNotification, text: string) -> (),
	Close: (self: LucentNotification, animate: boolean?) -> (),
	Dismiss: (self: LucentNotification, instant: boolean?) -> (),
	Destroy: (self: LucentNotification, instant: boolean?) -> (),
}

export type LucentNotificationClass = {
	new: (manager: any, config: LucentNotificationConfig?) -> LucentNotification,
}

-- The queue, the cap, the side and the priorities (Lucent.Notifier).
export type LucentNotifier = {
	Notify: (config: LucentNotificationConfig | string?) -> LucentNotification,
	SetSide: (side: LucentNotifySide) -> (),
	GetSide: () -> LucentNotifySide,
	SetCap: (cap: number | false) -> (),
	GetCap: () -> number,
	SetPriorities: (priorities: LucentNotifyPriorities) -> (),
	GetPriorities: () -> LucentNotifyPriorities,
	SetCloseMethod: (method: LucentNotifyCloseMethod) -> (),
	GetCloseMethod: () -> LucentNotifyCloseMethod,
	SetErrorReporting: (enabled: boolean) -> (),
	Clear: (instant: boolean?) -> (),
	GetActive: () -> { LucentNotification },
	GetQueued: () -> { LucentNotification },
}

-- Dependency boxes -----------------------------------------------------------------------------

export type LucentDependencyCondition = any

-- { element, condition } or { Element = element, Condition = condition }, plus the optional Match and Invert.
export type LucentDependency = {
	[number]: any,
	Element: any?,
	Condition: LucentDependencyCondition?,
	Match: ("Any" | "All" | "Exact" | "IgnoreCase" | "Contains" | "Pattern")?,
	Invert: boolean?,
}

-- One dependency, or a list of them (with an optional Require = "All" | "Any").
export type LucentDependsOn = LucentDependency | { LucentDependency } | { [number]: LucentDependency, Require: ("All" | "Any")? }

export type LucentDependencyBoxConfig = {
	Dependencies: LucentDependsOn?,
	Require: ("All" | "Any")?,
}

export type LucentDependencyBox = {
	Root: Frame,
	Content: Frame,
	Require: "All" | "Any",
	Revealed: boolean,
	Visible: boolean,
	RevealedChanged: LucentSignal<boolean>,
	GetContainer: (self: LucentDependencyBox) -> Frame,
	SetupDependencies: (self: LucentDependencyBox, dependencies: LucentDependsOn?, require: ("All" | "Any")?) -> (),
	AddDependency: (self: LucentDependencyBox, element: any, condition: LucentDependencyCondition?, options: { Match: string?, Invert: boolean? }?) -> (),
	ClearDependencies: (self: LucentDependencyBox) -> (),
	SetRequire: (self: LucentDependencyBox, require: "All" | "Any") -> (),
	Refresh: (self: LucentDependencyBox) -> (),
	IsRevealed: (self: LucentDependencyBox) -> boolean,
	OnRevealed: (self: LucentDependencyBox, callback: (revealed: boolean) -> ()) -> LucentConnection,
	AddLabel: ((self: LucentDependencyBox, config: LucentLabelConfig?) -> LucentLabel)
		& ((self: LucentDependencyBox, text: string?, wrap: boolean?, size: number?, visible: boolean?) -> LucentLabel),
	AddDivider: ((self: LucentDependencyBox, config: LucentDividerConfig?) -> LucentDivider)
		& ((self: LucentDependencyBox, text: string?, margin: number?, marginTop: number?, marginBottom: number?) -> LucentDivider),
	AddButton: (self: LucentDependencyBox, config: LucentButtonConfig) -> LucentButton,
	AddToggle: (self: LucentDependencyBox, config: LucentToggleConfig) -> LucentToggle,
	AddInput: (self: LucentDependencyBox, config: LucentInputConfig) -> LucentInput,
	AddSlider: (self: LucentDependencyBox, config: LucentSliderConfig) -> LucentSlider,
	AddDropdown: (self: LucentDependencyBox, config: LucentDropdownConfig) -> LucentDropdown,
	AddKeyPicker: (self: LucentDependencyBox, config: LucentKeyPickerConfig?) -> LucentKeyPicker,
	AddColorpicker: (self: LucentDependencyBox, config: LucentColorpickerConfig?) -> LucentColorpicker,
	AddImage: (self: LucentDependencyBox, config: LucentImageConfig?) -> LucentImage,
	AddDependencyBox: (self: LucentDependencyBox, config: LucentDependencyBoxConfig?) -> LucentDependencyBox,
	Destroy: (self: LucentDependencyBox) -> (),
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
	AddLabel: ((self: LucentSubTab, config: LucentLabelConfig?) -> LucentLabel)
		& ((self: LucentSubTab, text: string?, wrap: boolean?, size: number?, visible: boolean?) -> LucentLabel),
	AddDivider: ((self: LucentSubTab, config: LucentDividerConfig?) -> LucentDivider)
		& ((self: LucentSubTab, text: string?, margin: number?, marginTop: number?, marginBottom: number?) -> LucentDivider),
	AddButton: (self: LucentSubTab, config: LucentButtonConfig) -> LucentButton,
	AddToggle: (self: LucentSubTab, config: LucentToggleConfig) -> LucentToggle,
	AddInput: (self: LucentSubTab, config: LucentInputConfig) -> LucentInput,
	AddSlider: (self: LucentSubTab, config: LucentSliderConfig) -> LucentSlider,
	AddDropdown: (self: LucentSubTab, config: LucentDropdownConfig) -> LucentDropdown,
	AddKeyPicker: (self: LucentSubTab, config: LucentKeyPickerConfig?) -> LucentKeyPicker,
	AddColorpicker: (self: LucentSubTab, config: LucentColorpickerConfig?) -> LucentColorpicker,
	AddImage: (self: LucentSubTab, config: LucentImageConfig?) -> LucentImage,
	AddDependencyBox: (self: LucentSubTab, config: LucentDependencyBoxConfig?) -> LucentDependencyBox,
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
	AddLabel: ((self: LucentTab, config: LucentLabelConfig?) -> LucentLabel)
		& ((self: LucentTab, text: string?, wrap: boolean?, size: number?, visible: boolean?) -> LucentLabel),
	AddDivider: ((self: LucentTab, config: LucentDividerConfig?) -> LucentDivider)
		& ((self: LucentTab, text: string?, margin: number?, marginTop: number?, marginBottom: number?) -> LucentDivider),
	AddButton: (self: LucentTab, config: LucentButtonConfig) -> LucentButton,
	AddToggle: (self: LucentTab, config: LucentToggleConfig) -> LucentToggle,
	AddInput: (self: LucentTab, config: LucentInputConfig) -> LucentInput,
	AddSlider: (self: LucentTab, config: LucentSliderConfig) -> LucentSlider,
	AddDropdown: (self: LucentTab, config: LucentDropdownConfig) -> LucentDropdown,
	AddKeyPicker: (self: LucentTab, config: LucentKeyPickerConfig?) -> LucentKeyPicker,
	AddColorpicker: (self: LucentTab, config: LucentColorpickerConfig?) -> LucentColorpicker,
	AddImage: (self: LucentTab, config: LucentImageConfig?) -> LucentImage,
	AddDependencyBox: (self: LucentTab, config: LucentDependencyBoxConfig?) -> LucentDependencyBox,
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

-- Search ------------------------------------------------------------------------------------------

export type LucentSearchPosition = "Window" | "Top" | Vector2 | UDim2

-- The Search option of CreateNavigation (Systems/Search): true / nil = on, false = no search bar.
export type LucentSearchConfig = {
	Enabled: boolean?,
	Position: LucentSearchPosition?,
	AnchorPoint: Vector2?,
	Offset: Vector2?,
	Width: number?,
	Placeholder: string?,
	MaxResults: number?,
	Draggable: boolean?,
	HighlightDuration: number?,
	FocusKey: (Enum.KeyCode | string | false)?,
}

export type LucentSearchResult = {
	Name: string,
	Kind: string,
	Element: any?,
	Tab: LucentTab?,
	SubTab: LucentSubTab?,
	Score: number?,
}

-- The custom built rows: window:AddToSearch(row, config) / search:Add(row, config).
export type LucentSearchEntryConfig = {
	Name: string?,
	Keywords: ({ string } | string)?,
	Kind: string?,
	GlobalSearch: boolean?,
}

export type LucentSearchEntry = {
	Instance: GuiObject,
	Remove: () -> (),
}

export type LucentSearch = {
	Add: (self: LucentSearch, instance: GuiObject, config: (LucentSearchEntryConfig | string)?) -> LucentSearchEntry?,
	Jumped: LucentSignal<LucentSearchResult>,
	Changed: LucentSignal<string, number>,
	Focus: (self: LucentSearch) -> (),
	Blur: (self: LucentSearch) -> (),
	GetQuery: (self: LucentSearch) -> string,
	SetQuery: (self: LucentSearch, text: string) -> (),
	Clear: (self: LucentSearch) -> (),
	Find: (self: LucentSearch, query: string, limit: number?) -> { LucentSearchResult },
	Jump: (self: LucentSearch, target: any) -> boolean,
	SetPosition: (self: LucentSearch, position: LucentSearchPosition, animate: boolean?) -> (),
	GetPosition: (self: LucentSearch) -> any,
	SetEnabled: (self: LucentSearch, enabled: boolean) -> (),
	IsEnabled: (self: LucentSearch) -> boolean,
	SetPlaceholder: (self: LucentSearch, text: string) -> (),
	SetWidth: (self: LucentSearch, width: number) -> (),
	SetMaxResults: (self: LucentSearch, count: number) -> (),
	SetDraggable: (self: LucentSearch, enabled: boolean) -> (),
	Destroy: (self: LucentSearch) -> (),
}

-- Window ------------------------------------------------------------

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
	Blur: (boolean | LucentBlurMode)?,
	BlurSize: number?,
	Theme: LucentThemeOverrides?,
	KeybindMenu: boolean?,
	RainbowRestoreColor: boolean?,
	Notifications: LucentNotificationsOptions?,
	Search: (LucentSearchConfig | boolean)?,
	Quality: LucentQuality?,
}

-- Dialogs ----------------------------------------------------------------------------------------

export type LucentDialogButtonVariant = "Primary" | "Secondary" | "Destructive" | "Ghost"

export type LucentDialogButtonConfig = {
	Title: string?,
	Variant: LucentDialogButtonVariant?,
	Order: number?,
	WaitTime: number?,
	Disabled: boolean?,
	Callback: ((dialog: LucentDialog, name: string) -> ())?,
}

export type LucentDialogConfig = {
	Title: string?,
	TitleColor: Color3?,
	Description: (string | false)?,
	DescriptionColor: Color3?,
	AutoDismiss: boolean?,
	BackgroundDismiss: boolean?,
	FooterButtons: { [string]: LucentDialogButtonConfig | (dialog: LucentDialog, name: string) -> () }?,
	Icon: LucentIconSource?,
	Width: number?,
}

-- A gear button on a Toggle, Checkbox, Label, Button, SubButton, Input or Dropdown that opens a floating box (Elements/Settings).
export type LucentSettingsConfig = {
	Width: number?,
}

export type LucentSettings = {
	Host: any,
	Instance: CanvasGroup,
	Content: Frame,
	Width: number?,
	Opened: LucentSignal<>,
	Closed: LucentSignal<>,
	IsOpen: (self: LucentSettings) -> boolean,
	Open: (self: LucentSettings) -> (),
	Close: (self: LucentSettings) -> (),
	Toggle: (self: LucentSettings) -> (),
	SetWidth: (self: LucentSettings, width: number?) -> (),
	Destroy: (self: LucentSettings) -> (),
	AddLabel: ((self: LucentSettings, config: LucentLabelConfig?) -> LucentLabel)
		& ((self: LucentSettings, text: string?, wrap: boolean?, size: number?, visible: boolean?) -> LucentLabel),
	AddDivider: ((self: LucentSettings, config: LucentDividerConfig?) -> LucentDivider)
		& ((self: LucentSettings, text: string?, margin: number?, marginTop: number?, marginBottom: number?) -> LucentDivider),
	AddButton: (self: LucentSettings, config: LucentButtonConfig) -> LucentButton,
	AddToggle: (self: LucentSettings, config: LucentToggleConfig) -> LucentToggle,
	AddInput: (self: LucentSettings, config: LucentInputConfig) -> LucentInput,
	AddSlider: (self: LucentSettings, config: LucentSliderConfig) -> LucentSlider,
	AddDropdown: (self: LucentSettings, config: LucentDropdownConfig) -> LucentDropdown,
	AddKeyPicker: (self: LucentSettings, config: LucentKeyPickerConfig?) -> LucentKeyPicker,
	AddColorpicker: (self: LucentSettings, config: LucentColorpickerConfig?) -> LucentColorpicker,
	AddImage: (self: LucentSettings, config: LucentImageConfig?) -> LucentImage,
	AddDependencyBox: (self: LucentSettings, config: LucentDependencyBoxConfig?) -> LucentDependencyBox,
}

-- reason: "Button" (name is the footer button), "Background", "Dismiss" or "Destroyed"
export type LucentDialogCloseReason = "Button" | "Background" | "Dismiss" | "Destroyed"

export type LucentDialog = {
	Root: CanvasGroup,
	Layer: Frame,
	Content: Frame,
	Title: string,
	Description: (string | false),
	AutoDismiss: boolean,
	BackgroundDismiss: boolean,
	Closed: LucentSignal<LucentDialogCloseReason, string?>,
	GetContainer: (self: LucentDialog) -> Frame,
	IsOpen: (self: LucentDialog) -> boolean,
	SetTitle: (self: LucentDialog, text: string?, color: (Color3 | false)?) -> (),
	SetDescription: (self: LucentDialog, text: (string | false)?, color: (Color3 | false)?) -> (),
	AddFooterButton: (self: LucentDialog, name: string, config: (LucentDialogButtonConfig | (dialog: LucentDialog, name: string) -> ())?) -> TextButton?,
	RemoveFooterButton: (self: LucentDialog, name: string, instant: boolean?) -> (),
	SetButtonDisabled: (self: LucentDialog, name: string, disabled: boolean) -> (),
	IsButtonDisabled: (self: LucentDialog, name: string) -> boolean,
	SetButtonOrder: (self: LucentDialog, name: string, order: number) -> (),
	Dismiss: (self: LucentDialog, instant: boolean?) -> (),
	Destroy: (self: LucentDialog) -> (),
	AddLabel: ((self: LucentDialog, config: LucentLabelConfig?) -> LucentLabel)
		& ((self: LucentDialog, text: string?, wrap: boolean?, size: number?, visible: boolean?) -> LucentLabel),
	AddDivider: ((self: LucentDialog, config: LucentDividerConfig?) -> LucentDivider)
		& ((self: LucentDialog, text: string?, margin: number?, marginTop: number?, marginBottom: number?) -> LucentDivider),
	AddButton: (self: LucentDialog, config: LucentButtonConfig) -> LucentButton,
	AddToggle: (self: LucentDialog, config: LucentToggleConfig) -> LucentToggle,
	AddInput: (self: LucentDialog, config: LucentInputConfig) -> LucentInput,
	AddSlider: (self: LucentDialog, config: LucentSliderConfig) -> LucentSlider,
	AddDropdown: (self: LucentDialog, config: LucentDropdownConfig) -> LucentDropdown,
	AddKeyPicker: (self: LucentDialog, config: LucentKeyPickerConfig?) -> LucentKeyPicker,
	AddColorpicker: (self: LucentDialog, config: LucentColorpickerConfig?) -> LucentColorpicker,
	AddImage: (self: LucentDialog, config: LucentImageConfig?) -> LucentImage,
	AddDependencyBox: (self: LucentDialog, config: LucentDependencyBoxConfig?) -> LucentDependencyBox,
}

export type LucentWindow = {
	Gui: ScreenGui,
	Root: CanvasGroup,
	Tabs: { LucentTab },
	Dialogs: { LucentDialog },
	Blur: LucentBlur,
	Search: LucentSearch?,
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
	SetBlur: (self: LucentWindow, enabled: boolean | LucentBlurMode, size: number?) -> (),
	SetBlurSize: (self: LucentWindow, size: number?) -> (),
	AddToSearch: (self: LucentWindow, instance: GuiObject, config: (LucentSearchEntryConfig | string)?) -> LucentSearchEntry?,

	-- Tabs
	CreateTab: (self: LucentWindow, config: LucentTabOptions) -> LucentTab,
	AddTab: (self: LucentWindow, config: LucentTabOptions) -> LucentTab,
	RemoveTab: (self: LucentWindow, tab: LucentTab) -> (),
	PlaceTab: (self: LucentWindow, tab: LucentTab) -> (),

	-- Dialogs
	AddDialog: (self: LucentWindow, config: LucentDialogConfig?) -> LucentDialog,
	CreateDialog: (self: LucentWindow, config: LucentDialogConfig?) -> LucentDialog,
	GetDialogs: (self: LucentWindow) -> { LucentDialog },
	DismissDialogs: (self: LucentWindow, animate: boolean?) -> (),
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
	Effects: LucentEffects,
	Assets: LucentAssets,
	Label: LucentLabelClass,
	Dropdown: LucentDropdownClass,
	DropdownDivider: (self: any, title: string?) -> LucentDropdownDivider,
	KeyPicker: LucentKeyPickerClass,
	Colorpicker: LucentColorpickerClass,
	Image: LucentImageClass,
	DependencyBox: { new: (parent: Instance, config: LucentDependencyBoxConfig?) -> LucentDependencyBox },
	KeybindMenu: LucentKeybindMenu?,
	KeybindFrame: CanvasGroup?,
	ToggleKeybindMenu: (self: any, visible: boolean?) -> boolean,
	Slider: LucentSliderClass,
	Input: LucentInputClass,
	Toggle: LucentToggleClass,
	Button: LucentButtonClass,
	Divider: LucentDividerClass,
	Notification: LucentNotificationClass,
	Notifier: LucentNotifier,
	Navigation: LucentWindow?,
	Notify: (self: Lucent, config: LucentNotificationConfig | string?) -> LucentNotification,
	SetQuality: (self: Lucent, quality: LucentQuality) -> (),
	GetQuality: (self: Lucent) -> LucentQuality,
	SetNotifySide: (self: Lucent, side: LucentNotifySide) -> (),
	GetNotifySide: (self: Lucent) -> LucentNotifySide,
	SetNotifyCap: (self: Lucent, cap: number | false) -> (),
	GetNotifyCap: (self: Lucent) -> number,
	SetNotifyPriority: (self: Lucent, priorities: LucentNotifyPriorities) -> (),
	GetNotifyPriority: (self: Lucent) -> LucentNotifyPriorities,
	SetNotifyCloseMethod: (self: Lucent, method: LucentNotifyCloseMethod) -> (),
	GetNotifyCloseMethod: (self: Lucent) -> LucentNotifyCloseMethod,
	ClearNotifications: (self: Lucent, instant: boolean?) -> (),
	CreateNavigation: (self: Lucent, options: LucentNavigationOptions?) -> LucentWindow,
	GetNavigation: (self: Lucent) -> LucentWindow?,
	Destroy: (self: Lucent) -> (),
}
