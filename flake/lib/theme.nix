rec {
  # ─── Warm Obsidian (Oxocarbon-inspired) palette ──────────────────
  # Deep obsidian neutrals with amber/gold accents.
  # This file is the single source of truth: every tool theme is generated
  # from the palette + semantic tokens below.

  palette = rec {
    # UI surfaces (dark)
    base      = "#181612";  # main canvas / editor background
    mantle    = "#26231D";  # elevated cards, sidebars, floating windows
    crust     = "#181612";
    surface0  = "#26231D";  # elevated surface
    surface1  = "#3B362D";  # borders, dividers, selection
    surface2  = "#6E6656";  # dim UI chrome
    overlay0  = "#8C8270";  # comments, line numbers, muted text
    overlay1  = "#C7BFA8";  # secondary labels, inactive tabs
    overlay2  = "#F4EFE6";  # near-foreground

    # Text
    text      = "#F4EFE6";  # primary body text
    subtext0  = "#C7BFA8";  # secondary text
    subtext1  = "#FAF7F2";  # high-emphasis text

    # Accents (warm)
    gold      = "#EAB308";  # primary CTA, active borders, functions, properties
    yellow    = "#FACC15";  # string literals, focus rings, hover highlights
    amber     = "#D97706";  # keywords, warnings
    rust      = "#EA580C";  # numbers, booleans, parameters
    teal      = "#14B8A6";  # operators, success, git additions, cool anchor
    crimson   = "#EF4444";  # errors, destructive actions, git deletions

    # Diff backgrounds (subtle warm tints, still legible on transparency)
    diffAddBg    = "#1B2A26";
    diffDeleteBg = "#2A1B1B";
    diffChangeBg = "#2A2416";
    diffTextBg   = "#3B362D";

    # ── Back-compat aliases ────────────────────────────────────────
    # Renderers in lib/themes/* still use the old oxocarbon token names.
    # They are now remapped onto the warm palette so a single change here
    # re-themes every generated app theme.
    blue      = gold;
    sky       = yellow;
    sapphire  = amber;
    red       = crimson;
    pink      = yellow;
    green     = teal;
    mauve     = amber;
    peach     = rust;
    maroon    = crimson;
    flamingo  = rust;
    rosewater = rust;
    lavender  = amber;

    # Light variant (warm paper)
    base-light      = "#FAF7F2";
    mantle-light    = "#F4EFE6";
    crust-light     = "#EDE7DA";
    surface0-light  = "#E8E0D0";
    surface1-light  = "#D8CEBB";
    surface2-light  = "#B8AE9A";
    overlay0-light  = "#8C8270";
    overlay1-light  = "#6E6656";
    overlay2-light  = "#4A4438";

    text-light      = "#181612";
    subtext0-light  = "#3B362D";
    subtext1-light  = "#26231D";

    gold-light      = "#A16207";
    yellow-light    = "#CA8A04";
    amber-light     = "#B45309";
    rust-light      = "#C2410C";
    teal-light      = "#0F766E";
    crimson-light   = "#DC2626";

    diffAddBg-light    = "#DCF5EE";
    diffDeleteBg-light = "#FBE3E3";
    diffChangeBg-light = "#F7EFD8";
    diffTextBg-light   = "#E8E0D0";

    # Light aliases
    blue-light      = gold-light;
    sky-light       = yellow-light;
    sapphire-light  = amber-light;
    red-light       = crimson-light;
    pink-light      = yellow-light;
    green-light     = teal-light;
    mauve-light     = amber-light;
    peach-light     = rust-light;
    maroon-light    = crimson-light;
    flamingo-light  = rust-light;
    rosewater-light = rust-light;
    lavender-light  = amber-light;
  };

  # ─── Semantic token mappings ─────────────────────────────────────
  # Matches the palette's stated roles: gold is the dominant accent,
  # amber for keywords/warnings, yellow for strings, rust for numbers,
  # teal as the cool anchor for operators/success.

  semantic = rec {
    # UI
    primary   = palette.gold;
    secondary = palette.yellow;
    accent    = palette.teal;

    error     = palette.crimson;
    warning   = palette.amber;
    success   = palette.teal;
    info      = palette.gold;

    text         = palette.text;
    textMuted    = palette.overlay0;
    textSubtle   = palette.overlay1;

    background         = "none";
    backgroundPanel    = "none";
    backgroundElement  = "none";
    backgroundHover    = palette.surface0;

    border       = palette.surface1;
    borderActive = palette.gold;
    borderSubtle = palette.surface0;

    # Diff
    diffAdded             = palette.teal;
    diffRemoved           = palette.crimson;
    diffContext           = palette.overlay0;
    diffHunkHeader        = palette.amber;
    diffHighlightAdded    = palette.teal;
    diffHighlightRemoved  = palette.crimson;
    diffAddedBg           = palette.diffAddBg;
    diffRemovedBg         = palette.diffDeleteBg;
    diffContextBg         = palette.mantle;
    diffLineNumber        = palette.overlay0;
    diffAddedLineNumberBg = palette.diffAddBg;
    diffRemovedLineNumberBg = palette.diffDeleteBg;

    # Markdown
    markdownText           = palette.text;
    markdownHeading        = palette.gold;
    markdownLink           = palette.teal;
    markdownLinkText       = palette.amber;
    markdownCode           = palette.yellow;
    markdownBlockQuote     = palette.overlay0;
    markdownEmph           = palette.amber;
    markdownStrong         = palette.subtext1;
    markdownHorizontalRule = palette.surface1;
    markdownListItem       = palette.gold;
    markdownListEnumeration = palette.gold;
    markdownImage          = palette.teal;
    markdownImageText      = palette.amber;
    markdownCodeBlock      = palette.yellow;

    # Syntax
    syntaxComment      = palette.overlay0;
    syntaxKeyword      = palette.amber;
    syntaxFunction     = palette.gold;
    syntaxVariable     = palette.text;
    syntaxString       = palette.yellow;
    syntaxNumber       = palette.rust;
    syntaxType         = palette.gold;
    syntaxOperator     = palette.teal;
    syntaxPunctuation  = palette.overlay1;

    # Neovim extras
    neovimMarkviewHeading1 = { bg = palette.surface0; fg = palette.gold; };
    neovimMarkviewHeading2 = { bg = palette.surface0; fg = palette.yellow; };
    neovimMarkviewHeading3 = { bg = palette.surface0; fg = palette.rust; };
    neovimMarkviewHeading4 = { bg = palette.surface0; fg = palette.amber; };
    neovimMarkviewHeading5 = { bg = palette.surface0; fg = palette.teal; };
    neovimMarkviewHeading6 = { bg = palette.surface0; fg = palette.overlay1; };

    neovimLspInlayHint  = palette.overlay0;
    neovimModesCopy     = palette.yellow;
    neovimModesDelete   = palette.crimson;
    neovimModesInsert   = palette.teal;
    neovimModesVisual   = palette.amber;

    herdrPanelBg  = "reset";
    herdrSurface0 = "reset";
  };

  # ─── Light variant ───────────────────────────────────────────────
  semanticLight = {
    primary   = palette.gold-light;
    secondary = palette.yellow-light;
    accent    = palette.teal-light;

    error     = palette.crimson-light;
    warning   = palette.amber-light;
    success   = palette.teal-light;
    info      = palette.gold-light;

    text         = palette.text-light;
    textMuted    = palette.overlay0-light;
    textSubtle   = palette.overlay1-light;

    background         = palette.base-light;
    backgroundPanel    = palette.mantle-light;
    backgroundElement  = palette.crust-light;
    backgroundHover    = palette.surface0-light;

    border       = palette.surface0-light;
    borderActive = palette.gold-light;
    borderSubtle = palette.surface1-light;

    diffAdded             = palette.teal-light;
    diffRemoved           = palette.crimson-light;
    diffContext           = palette.overlay0-light;
    diffHunkHeader        = palette.amber-light;
    diffHighlightAdded    = palette.teal-light;
    diffHighlightRemoved  = palette.crimson-light;
    diffAddedBg           = palette.diffAddBg-light;
    diffRemovedBg         = palette.diffDeleteBg-light;
    diffContextBg         = palette.mantle-light;
    diffLineNumber        = palette.overlay0-light;
    diffAddedLineNumberBg = palette.diffAddBg-light;
    diffRemovedLineNumberBg = palette.diffDeleteBg-light;

    markdownText           = palette.text-light;
    markdownHeading        = palette.gold-light;
    markdownLink           = palette.teal-light;
    markdownLinkText       = palette.amber-light;
    markdownCode           = palette.yellow-light;
    markdownBlockQuote     = palette.overlay0-light;
    markdownEmph           = palette.amber-light;
    markdownStrong         = palette.subtext1-light;
    markdownHorizontalRule = palette.surface1-light;
    markdownListItem       = palette.gold-light;
    markdownListEnumeration = palette.gold-light;
    markdownImage          = palette.teal-light;
    markdownImageText      = palette.amber-light;
    markdownCodeBlock      = palette.yellow-light;

    syntaxComment      = palette.overlay0-light;
    syntaxKeyword      = palette.amber-light;
    syntaxFunction     = palette.gold-light;
    syntaxVariable     = palette.text-light;
    syntaxString       = palette.yellow-light;
    syntaxNumber       = palette.rust-light;
    syntaxType         = palette.gold-light;
    syntaxOperator     = palette.teal-light;
    syntaxPunctuation  = palette.overlay1-light;
  };
}
