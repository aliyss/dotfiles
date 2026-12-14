{
  # ─── Neovim theme highlighter generator ──────────────────────────
  # Produces a Lua snippet that re-applies the central warm palette on top of
  # the oxocarbon colorscheme. It runs after `colorscheme oxocarbon`, so the
  # plugin's blue defaults are replaced everywhere the editor looks.
  #
  # Usage:
  #   neovimHighlights theme
  #   → string of Lua that you inline into initLua or a plugin config

  theme,
  lib,
  ...
}: let
  s = theme.semantic;
  p = theme.palette;

  entry = name: spec: ''    ["${name}"] = { ${spec} },'';
  fg = c: ''fg = "${c}"'';
  bg = c: ''bg = "${c}"'';
  fgBg = f: b: ''fg = "${f}", bg = "${b}"'';
  fgBold = c: ''fg = "${c}", bold = true'';
  fgItalic = c: ''fg = "${c}", italic = true'';
  fgUnderline = c: ''fg = "${c}", underline = true'';
  fgBgBold = f: b: ''fg = "${f}", bg = "${b}", bold = true'';
  fgBgItalic = f: b: ''fg = "${f}", bg = "${b}", italic = true'';
  fgBgUnderline = f: b: ''fg = "${f}", bg = "${b}", underline = true'';

  groups = [
    # ── Core UI ───────────────────────────────────────────────────
    { name = "ColorColumn"; spec = bg p.mantle; }
    { name = "Conceal"; spec = fg p.overlay1; }
    { name = "Cursor"; spec = fgBg p.base p.gold; }
    { name = "CursorColumn"; spec = bg p.mantle; }
    { name = "CursorLine"; spec = bg p.mantle; }
    { name = "CursorLineNr"; spec = fgBold p.gold; }
    { name = "Directory"; spec = fg p.teal; }
    { name = "EndOfBuffer"; spec = fg p.base; }
    { name = "Error"; spec = fgBg p.crimson p.mantle; }
    { name = "ErrorMsg"; spec = fgBold p.crimson; }
    { name = "FloatBorder"; spec = fgBg p.surface1 p.mantle; }
    { name = "FloatTitle"; spec = fgBold p.gold; }
    { name = "FoldColumn"; spec = fg p.overlay0; }
    { name = "Folded"; spec = fgBg p.overlay0 p.mantle; }
    { name = "IncSearch"; spec = fgBg p.base p.gold; }
    { name = "MatchParen"; spec = ''fg = "${p.yellow}", bg = "${p.surface1}", bold = true''; }
    { name = "ModeMsg"; spec = fg p.text; }
    { name = "MoreMsg"; spec = fg p.teal; }
    { name = "NonText"; spec = fg p.surface1; }
    { name = "Pmenu"; spec = fgBg p.subtext0 p.mantle; }
    { name = "PmenuSbar"; spec = fgBg p.subtext0 p.mantle; }
    { name = "PmenuSel"; spec = fgBgBold p.yellow p.surface1; }
    { name = "PmenuThumb"; spec = fgBg p.gold p.surface1; }
    { name = "Question"; spec = fg p.text; }
    { name = "QuickFixLine"; spec = bg p.mantle; }
    { name = "Search"; spec = fgBg p.base p.yellow; }
    { name = "CurSearch"; spec = fgBg p.base p.rust; }
    { name = "StatusLine"; spec = fgBg p.text p.mantle; }
    { name = "StatusLineNC"; spec = fgBg p.overlay0 p.base; }
    { name = "Substitute"; spec = fgBg p.base p.yellow; }
    { name = "TabLine"; spec = fgBg p.overlay0 p.base; }
    { name = "TabLineFill"; spec = bg p.base; }
    { name = "TabLineSel"; spec = fgBgBold p.gold p.mantle; }
    { name = "Title"; spec = fgBold p.gold; }
    { name = "Todo"; spec = fgBold p.yellow; }
    { name = "VertSplit"; spec = fg p.surface1; }
    { name = "Visual"; spec = bg p.surface1; }
    { name = "VisualNOS"; spec = bg p.surface1; }
    { name = "WarningMsg"; spec = fgBold p.amber; }
    { name = "Whitespace"; spec = fg p.surface1; }
    { name = "WildMenu"; spec = fgBg p.yellow p.surface1; }
    { name = "WinSeparator"; spec = fg p.surface1; }

    # ── Legacy syntax groups ──────────────────────────────────────
    # Hue map so neighbouring token kinds never share a colour:
    #   amber  → keywords, control flow, preprocessor
    #   gold   → functions & definitions
    #   yellow → strings & characters
    #   rust   → literal values (numbers, booleans, constants)
    #   teal   → types, properties, tags, operators, links
    #   text   → identifiers/variables
    { name = "Boolean"; spec = fg p.rust; }
    { name = "Character"; spec = fg p.yellow; }
    { name = "Comment"; spec = fgItalic p.overlay0; }
    { name = "Conditional"; spec = fg p.amber; }
    { name = "Constant"; spec = fg p.rust; }
    { name = "Debug"; spec = fg p.crimson; }
    { name = "Define"; spec = fg p.amber; }
    { name = "Delimiter"; spec = fg p.overlay1; }
    { name = "Exception"; spec = fg p.amber; }
    { name = "Float"; spec = fg p.rust; }
    { name = "Function"; spec = fgBold p.gold; }
    { name = "Identifier"; spec = fg p.text; }
    { name = "Include"; spec = fg p.amber; }
    { name = "Keyword"; spec = fg p.amber; }
    { name = "Label"; spec = fg p.amber; }
    { name = "Macro"; spec = fg p.amber; }
    { name = "Number"; spec = fg p.rust; }
    { name = "Operator"; spec = fg p.teal; }
    { name = "PreProc"; spec = fg p.amber; }
    { name = "Repeat"; spec = fg p.amber; }
    { name = "Special"; spec = fg p.overlay1; }
    { name = "SpecialChar"; spec = fg p.rust; }
    { name = "SpecialComment"; spec = fgItalic p.overlay0; }
    { name = "Statement"; spec = fg p.amber; }
    { name = "StorageClass"; spec = fg p.amber; }
    { name = "String"; spec = fg p.yellow; }
    { name = "Structure"; spec = fg p.teal; }
    { name = "Tag"; spec = fg p.teal; }
    { name = "Type"; spec = fg p.teal; }
    { name = "Typedef"; spec = fg p.teal; }
    { name = "Underlined"; spec = fgUnderline p.teal; }

    # ── Treesitter ────────────────────────────────────────────────
    { name = "@comment"; spec = fgItalic p.overlay0; }
    { name = "@keyword"; spec = fg p.amber; }
    { name = "@keyword.function"; spec = fg p.gold; }
    { name = "@keyword.operator"; spec = fg p.teal; }
    { name = "@keyword.import"; spec = fg p.amber; }
    { name = "@operator"; spec = fg p.teal; }
    { name = "@function"; spec = fgBold p.gold; }
    { name = "@function.call"; spec = fg p.gold; }
    { name = "@function.builtin"; spec = fg p.gold; }
    { name = "@function.macro"; spec = fg p.amber; }
    { name = "@method"; spec = fg p.gold; }
    { name = "@method.call"; spec = fg p.gold; }
    { name = "@constructor"; spec = fg p.teal; }
    { name = "@parameter"; spec = fg p.rust; }
    { name = "@variable"; spec = fg p.text; }
    { name = "@variable.parameter"; spec = fg p.rust; }
    { name = "@variable.member"; spec = fg p.teal; }
    { name = "@variable.builtin"; spec = fg p.amber; }
    { name = "@field"; spec = fg p.teal; }
    { name = "@property"; spec = fg p.teal; }
    { name = "@type"; spec = fg p.teal; }
    { name = "@type.builtin"; spec = fg p.teal; }
    { name = "@type.definition"; spec = fg p.teal; }
    { name = "@attribute"; spec = fgItalic p.amber; }
    { name = "@constant"; spec = fg p.rust; }
    { name = "@constant.builtin"; spec = fg p.rust; }
    { name = "@number"; spec = fg p.rust; }
    { name = "@boolean"; spec = fg p.rust; }
    { name = "@float"; spec = fg p.rust; }
    { name = "@string"; spec = fg p.yellow; }
    { name = "@string.escape"; spec = fg p.rust; }
    { name = "@string.regex"; spec = fg p.teal; }
    { name = "@character"; spec = fg p.yellow; }
    { name = "@namespace"; spec = fg p.gold; }
    { name = "@symbol"; spec = fg p.rust; }
    { name = "@label"; spec = fg p.amber; }
    { name = "@tag"; spec = fg p.teal; }
    { name = "@tag.attribute"; spec = fg p.teal; }
    { name = "@tag.delimiter"; spec = fg p.overlay1; }
    { name = "@punctuation.delimiter"; spec = fg p.overlay1; }
    { name = "@punctuation.bracket"; spec = fg p.overlay1; }
    { name = "@punctuation.special"; spec = fg p.amber; }
    { name = "@text.title"; spec = fgBold p.gold; }
    { name = "@text.literal"; spec = fg p.yellow; }
    { name = "@text.uri"; spec = fgUnderline p.teal; }
    { name = "@text.emphasis"; spec = ''fg = "${p.amber}", italic = true''; }
    { name = "@text.strong"; spec = fgBold p.subtext1; }
    { name = "@text.strike"; spec = ''fg = "${p.overlay0}", strikethrough = true''; }
    { name = "@markup.heading"; spec = fgBold p.gold; }
    { name = "@markup.heading.1"; spec = fgBold p.gold; }
    { name = "@markup.heading.2"; spec = fgBold p.teal; }
    { name = "@markup.heading.3"; spec = fgBold p.rust; }
    { name = "@markup.heading.4"; spec = fgBold p.amber; }
    { name = "@markup.heading.5"; spec = fgBold p.yellow; }
    { name = "@markup.heading.6"; spec = fgBold p.overlay1; }
    { name = "@markup.link"; spec = fgUnderline p.teal; }
    { name = "@markup.raw"; spec = fg p.yellow; }
    { name = "@markup.list"; spec = fg p.gold; }
    { name = "@diff.plus"; spec = fg p.teal; }
    { name = "@diff.minus"; spec = fg p.crimson; }
    { name = "@diff.delta"; spec = fg p.amber; }
    { name = "@error"; spec = fg p.crimson; }

    # ── Markdown ──────────────────────────────────────────────────
    { name = "markdownH1"; spec = fgBold p.gold; }
    { name = "markdownH2"; spec = fgBold p.teal; }
    { name = "markdownH3"; spec = fgBold p.rust; }
    { name = "markdownH4"; spec = fgBold p.amber; }
    { name = "markdownH5"; spec = fgBold p.yellow; }
    { name = "markdownH6"; spec = fgBold p.overlay1; }
    { name = "markdownHeadingDelimiter"; spec = fg p.overlay1; }
    { name = "markdownUrl"; spec = fgUnderline p.teal; }
    { name = "markdownCode"; spec = fg p.yellow; }
    { name = "markdownCodeBlock"; spec = fg p.text; }
    { name = "markdownCodeDelimiter"; spec = fg p.overlay1; }
    { name = "markdownListMarker"; spec = fg p.gold; }
    { name = "markdownOrderedListMarker"; spec = fg p.gold; }
    { name = "markdownRule"; spec = fg p.overlay0; }
    { name = "markdownBlockquote"; spec = fg p.overlay0; }

    # ── Diff / diagnostics / LSP ──────────────────────────────────
    { name = "DiffAdd"; spec = bg p.diffAddBg; }
    { name = "DiffChange"; spec = bg p.diffChangeBg; }
    { name = "DiffDelete"; spec = bg p.diffDeleteBg; }
    { name = "DiffText"; spec = bg p.diffTextBg; }
    { name = "DiffAdded"; spec = fg p.teal; }
    { name = "DiffChanged"; spec = fg p.amber; }
    { name = "DiffRemoved"; spec = fg p.crimson; }
    { name = "DiagnosticError"; spec = fg p.crimson; }
    { name = "DiagnosticWarn"; spec = fg p.amber; }
    { name = "DiagnosticInfo"; spec = fg p.gold; }
    { name = "DiagnosticHint"; spec = fg p.overlay1; }
    { name = "DiagnosticUnderlineError"; spec = ''fg = "${p.crimson}", undercurl = true''; }
    { name = "DiagnosticUnderlineWarn"; spec = ''fg = "${p.amber}", undercurl = true''; }
    { name = "DiagnosticUnderlineInfo"; spec = ''fg = "${p.gold}", undercurl = true''; }
    { name = "DiagnosticUnderlineHint"; spec = ''fg = "${p.overlay1}", undercurl = true''; }
    { name = "HealthError"; spec = fg p.crimson; }
    { name = "HealthWarning"; spec = fg p.amber; }
    { name = "HealthSuccess"; spec = fg p.teal; }
    { name = "LspCodeLens"; spec = fg p.overlay0; }
    { name = "LspReferenceText"; spec = bg p.surface1; }
    { name = "LspReferenceRead"; spec = bg p.surface1; }
    { name = "LspReferenceWrite"; spec = bg p.surface1; }
    { name = "LspSignatureActiveParameter"; spec = fgBgBold p.yellow p.surface1; }

    # ── Telescope ─────────────────────────────────────────────────
    { name = "TelescopeBorder"; spec = fgBg p.surface1 p.mantle; }
    { name = "TelescopePromptBorder"; spec = fgBg p.surface1 p.mantle; }
    { name = "TelescopePromptNormal"; spec = fgBg p.text p.mantle; }
    { name = "TelescopePromptPrefix"; spec = fg p.gold; }
    { name = "TelescopePreviewLine"; spec = bg p.surface0; }
    { name = "TelescopeSelection"; spec = fgBg p.yellow p.surface1; }
    { name = "TelescopeSelectionCaret"; spec = fg p.gold; }
    { name = "TelescopeMatching"; spec = fgBold p.yellow; }
    { name = "TelescopePreviewTitle"; spec = fgBgBold p.base p.teal; }
    { name = "TelescopePromptTitle"; spec = fgBgBold p.base p.gold; }
    { name = "TelescopeResultsTitle"; spec = fgBg p.overlay0 p.mantle; }

    # ── Notify ────────────────────────────────────────────────────
    { name = "NotifyERRORBorder"; spec = fg p.crimson; }
    { name = "NotifyERRORIcon"; spec = fg p.crimson; }
    { name = "NotifyERRORTitle"; spec = fg p.crimson; }
    { name = "NotifyWARNBorder"; spec = fg p.amber; }
    { name = "NotifyWARNIcon"; spec = fg p.amber; }
    { name = "NotifyWARNTitle"; spec = fg p.amber; }
    { name = "NotifyINFOBorder"; spec = fg p.gold; }
    { name = "NotifyINFOIcon"; spec = fg p.gold; }
    { name = "NotifyINFOTitle"; spec = fg p.gold; }
    { name = "NotifyDEBUGBorder"; spec = fg p.teal; }
    { name = "NotifyDEBUGIcon"; spec = fg p.teal; }
    { name = "NotifyDEBUGTitle"; spec = fg p.teal; }
    { name = "NotifyTRACEBorder"; spec = fg p.overlay1; }
    { name = "NotifyTRACEIcon"; spec = fg p.overlay1; }
    { name = "NotifyTRACETitle"; spec = fg p.overlay1; }

    # ── Blink completion ──────────────────────────────────────────
    { name = "BlinkCmpMenu"; spec = fgBg p.subtext0 p.mantle; }
    { name = "BlinkCmpMenuBorder"; spec = fgBg p.surface1 p.mantle; }
    { name = "BlinkCmpMenuSelection"; spec = fgBgBold p.yellow p.surface1; }
    { name = "BlinkCmpScrollBarThumb"; spec = bg p.surface1; }
    { name = "BlinkCmpScrollBarGutter"; spec = bg p.surface0; }
    { name = "BlinkCmpLabel"; spec = fg p.subtext0; }
    { name = "BlinkCmpLabelDeprecated"; spec = fgItalic p.overlay0; }
    { name = "BlinkCmpLabelMatch"; spec = fgBold p.yellow; }
    { name = "BlinkCmpLabelDetail"; spec = fgItalic p.overlay1; }
    { name = "BlinkCmpLabelDescription"; spec = fg p.overlay1; }
    { name = "BlinkCmpSource"; spec = fgItalic p.overlay0; }
    { name = "BlinkCmpGhostText"; spec = fg p.surface1; }
    { name = "BlinkCmpDoc"; spec = fgBg p.text p.mantle; }
    { name = "BlinkCmpDocBorder"; spec = fgBg p.surface1 p.mantle; }
    { name = "BlinkCmpDocSeparator"; spec = fg p.surface1; }
    { name = "BlinkCmpDocCursorLine"; spec = bg p.surface0; }
    { name = "BlinkCmpSignatureHelp"; spec = fgBg p.text p.mantle; }
    { name = "BlinkCmpSignatureHelpBorder"; spec = fgBg p.surface1 p.mantle; }
    { name = "BlinkCmpSignatureHelpActiveParameter"; spec = fgBgBold p.yellow p.surface1; }
    { name = "BlinkCmpKind"; spec = fg p.overlay1; }
    { name = "BlinkCmpKindText"; spec = fgBg p.base p.amber; }
    { name = "BlinkCmpKindEnum"; spec = fgBg p.base p.amber; }
    { name = "BlinkCmpKindKeyword"; spec = fgBg p.base p.amber; }
    { name = "BlinkCmpKindVariable"; spec = fgBg p.base p.amber; }
    { name = "BlinkCmpKindFile"; spec = fgBg p.base p.amber; }
    { name = "BlinkCmpKindConstant"; spec = fgBg p.base p.rust; }
    { name = "BlinkCmpKindConstructor"; spec = fgBg p.base p.rust; }
    { name = "BlinkCmpKindReference"; spec = fgBg p.base p.rust; }
    { name = "BlinkCmpKindMethod"; spec = fgBg p.base p.rust; }
    { name = "BlinkCmpKindValue"; spec = fgBg p.base p.rust; }
    { name = "BlinkCmpKindEnumMember"; spec = fgBg p.base p.rust; }
    { name = "BlinkCmpKindFunction"; spec = fgBg p.base p.gold; }
    { name = "BlinkCmpKindStruct"; spec = fgBg p.base p.gold; }
    { name = "BlinkCmpKindClass"; spec = fgBg p.base p.gold; }
    { name = "BlinkCmpKindModule"; spec = fgBg p.base p.gold; }
    { name = "BlinkCmpKindOperator"; spec = fgBg p.base p.gold; }
    { name = "BlinkCmpKindInterface"; spec = fgBg p.base p.gold; }
    { name = "BlinkCmpKindColor"; spec = fgBg p.base p.gold; }
    { name = "BlinkCmpKindTypeParameter"; spec = fgBg p.base p.gold; }
    { name = "BlinkCmpKindField"; spec = fgBg p.base p.yellow; }
    { name = "BlinkCmpKindProperty"; spec = fgBg p.base p.yellow; }
    { name = "BlinkCmpKindEvent"; spec = fgBg p.base p.yellow; }
    { name = "BlinkCmpKindUnit"; spec = fgBg p.base p.teal; }
    { name = "BlinkCmpKindSnippet"; spec = fgBg p.base p.teal; }
    { name = "BlinkCmpKindFolder"; spec = fgBg p.base p.teal; }

    # ── Markview headings ─────────────────────────────────────────
    { name = "MarkviewHeading1"; spec = fgBg s.neovimMarkviewHeading1.fg s.neovimMarkviewHeading1.bg; }
    { name = "MarkviewHeading1Sign"; spec = fg s.neovimMarkviewHeading1.fg; }
    { name = "MarkviewHeading1Label"; spec = fg s.neovimMarkviewHeading1.fg; }
    { name = "MarkviewHeading2"; spec = fgBg s.neovimMarkviewHeading2.fg s.neovimMarkviewHeading2.bg; }
    { name = "MarkviewHeading2Sign"; spec = fg s.neovimMarkviewHeading2.fg; }
    { name = "MarkviewHeading2Label"; spec = fg s.neovimMarkviewHeading2.fg; }
    { name = "MarkviewHeading3"; spec = fgBg s.neovimMarkviewHeading3.fg s.neovimMarkviewHeading3.bg; }
    { name = "MarkviewHeading3Label"; spec = fg s.neovimMarkviewHeading3.fg; }
    { name = "MarkviewHeading4"; spec = fgBg s.neovimMarkviewHeading4.fg s.neovimMarkviewHeading4.bg; }
    { name = "MarkviewHeading4Label"; spec = fg s.neovimMarkviewHeading4.fg; }
    { name = "MarkviewHeading5"; spec = fgBg s.neovimMarkviewHeading5.fg s.neovimMarkviewHeading5.bg; }
    { name = "MarkviewHeading5Label"; spec = fg s.neovimMarkviewHeading5.fg; }
    { name = "MarkviewHeading6"; spec = fgBg s.neovimMarkviewHeading6.fg s.neovimMarkviewHeading6.bg; }
    { name = "MarkviewHeading6Label"; spec = fg s.neovimMarkviewHeading6.fg; }
    { name = "LspInlayHint"; spec = fg s.neovimLspInlayHint; }
  ];
in ''
  -- ██  Generated from flake/lib/theme.nix  ██
  -- ██  Do not edit directly – change theme.nix and rebuild  ██

  do
    local a = vim.api

    -- Transparent canvas; the terminal/window background shows through.
    a.nvim_set_hl(0, "Normal",       { fg = "${p.text}", bg = "none" })
    a.nvim_set_hl(0, "NormalNC",     { fg = "${p.text}", bg = "none" })
    a.nvim_set_hl(0, "NormalFloat",  { fg = "${p.text}", bg = "none" })
    a.nvim_set_hl(0, "LineNr",       { fg = "${p.overlay0}", bg = "none" })
    a.nvim_set_hl(0, "SignColumn",   { fg = "${p.overlay0}", bg = "none" })
    a.nvim_set_hl(0, "TelescopeNormal", { bg = "none" })

    -- Warm palette highlights (applied after the colorscheme loads).
    local groups = {
  ${lib.concatStringsSep "\n" (map (g: entry g.name g.spec) groups)}
    }

    for group, spec in pairs(groups) do
      a.nvim_set_hl(0, group, spec)
    end

    -- Terminal ANSI palette used by :terminal inside Neovim.
    vim.g.terminal_color_0  = "${p.surface0}"
    vim.g.terminal_color_1  = "${p.crimson}"
    vim.g.terminal_color_2  = "${p.teal}"
    vim.g.terminal_color_3  = "${p.rust}"
    vim.g.terminal_color_4  = "${p.gold}"
    vim.g.terminal_color_5  = "${p.amber}"
    vim.g.terminal_color_6  = "${p.teal}"
    vim.g.terminal_color_7  = "${p.text}"
    vim.g.terminal_color_8  = "${p.surface1}"
    vim.g.terminal_color_9  = "${p.crimson}"
    vim.g.terminal_color_10 = "${p.teal}"
    vim.g.terminal_color_11 = "${p.rust}"
    vim.g.terminal_color_12 = "${p.gold}"
    vim.g.terminal_color_13 = "${p.amber}"
    vim.g.terminal_color_14 = "${p.teal}"
    vim.g.terminal_color_15 = "${p.subtext1}"

    -- lualine resolves `theme = "auto"` to `lualine.themes.oxocarbon`.
    -- Pre-seed that module so the statusline follows the same palette.
    package.loaded["lualine.themes.oxocarbon"] = {
      normal = {
        a = { fg = "${p.base}", bg = "${p.gold}", gui = "bold" },
        b = { fg = "${p.gold}", bg = "${p.mantle}" },
        c = { fg = "${p.subtext0}", bg = "${p.base}" },
      },
      insert = {
        a = { fg = "${p.base}", bg = "${p.teal}", gui = "bold" },
        b = { fg = "${p.teal}", bg = "${p.mantle}" },
        c = { fg = "${p.subtext0}", bg = "${p.base}" },
      },
      visual = {
        a = { fg = "${p.base}", bg = "${p.amber}", gui = "bold" },
        b = { fg = "${p.amber}", bg = "${p.mantle}" },
        c = { fg = "${p.subtext0}", bg = "${p.base}" },
      },
      replace = {
        a = { fg = "${p.base}", bg = "${p.crimson}", gui = "bold" },
        b = { fg = "${p.crimson}", bg = "${p.mantle}" },
        c = { fg = "${p.subtext0}", bg = "${p.base}" },
      },
      command = {
        a = { fg = "${p.base}", bg = "${p.yellow}", gui = "bold" },
        b = { fg = "${p.yellow}", bg = "${p.mantle}" },
        c = { fg = "${p.subtext0}", bg = "${p.base}" },
      },
      terminal = {
        a = { fg = "${p.base}", bg = "${p.rust}", gui = "bold" },
        b = { fg = "${p.rust}", bg = "${p.mantle}" },
        c = { fg = "${p.subtext0}", bg = "${p.base}" },
      },
      inactive = {
        a = { fg = "${p.overlay0}", bg = "${p.mantle}" },
        b = { fg = "${p.overlay0}", bg = "${p.mantle}" },
        c = { fg = "${p.overlay0}", bg = "${p.base}" },
      },
    }
  end
''
