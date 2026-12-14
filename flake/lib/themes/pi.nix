{
  theme,
  ...
}: let
  p = theme.palette;
  s = theme.semantic;
in {
  "$schema" = "https://raw.githubusercontent.com/earendil-works/pi/main/packages/coding-agent/src/modes/interactive/theme/theme-schema.json";
  name = "oxocarbon";
  vars = {
    # oxocarbon palette → pi vars
    cyan = p.sky; # #FACC15 (bright yellow)
    blue = p.blue; # #EAB308 (gold)
    green = p.green; # #14B8A6 (teal)
    red = p.red; # #EF4444 (crimson)
    yellow = p.amber; # #D97706
    text = p.text; # #F4EFE6
    gray = p.overlay0; # #8C8270
    dimGray = p.surface1; # #3B362D
    darkGray = p.surface0; # #26231D
    accent = p.teal; # #14B8A6
    selectedBg = p.surface0; # #2a2a2a
    userMsgBg = p.mantle; # #262626
    toolPendingBg = p.surface0;
    toolSuccessBg = p.surface0;
    toolErrorBg = p.surface0;
    customMsgBg = p.surface0;
  };
  colors = {
    accent = "accent";
    border = "blue";
    borderAccent = "cyan";
    borderMuted = "darkGray";
    success = "green";
    error = "red";
    warning = "yellow";
    muted = "gray";
    dim = "dimGray";
    text = "text";
    thinkingText = "gray";

    selectedBg = "selectedBg";
    userMessageBg = "userMsgBg";
    userMessageText = "text";
    customMessageBg = "customMsgBg";
    customMessageText = "text";
    customMessageLabel = p.mauve; # #D97706

    toolPendingBg = "toolPendingBg";
    toolSuccessBg = "toolSuccessBg";
    toolErrorBg = "toolErrorBg";
    toolTitle = "text";
    toolOutput = "gray";

    mdHeading = p.gold;
    mdLink = p.teal;
    mdLinkUrl = "dimGray";
    mdCode = "accent";
    mdCodeBlock = "green";
    mdCodeBlockBorder = "gray";
    mdQuote = "gray";
    mdQuoteBorder = "gray";
    mdHr = "gray";
    mdListBullet = "accent";

    toolDiffAdded = "green";
    toolDiffRemoved = "red";
    toolDiffContext = "gray";

    syntaxComment = p.surface2; # #5c5c5c
    syntaxKeyword = p.amber;
    syntaxFunction = p.gold;
    syntaxVariable = p.text;
    syntaxString = p.yellow;
    syntaxNumber = p.peach; # #EA580C
    syntaxType = p.blue;
    syntaxOperator = p.teal;
    syntaxPunctuation = p.overlay1;

    thinkingOff = "darkGray";
    thinkingMinimal = p.surface2;
    thinkingLow = p.sapphire; # #D97706
    thinkingMedium = p.blue;
    thinkingHigh = p.mauve;
    thinkingXhigh = p.pink;

    bashMode = "green";
  };
  export = {
    pageBg = p.base; # #161616
    cardBg = p.mantle;
    infoBg = p.surface0;
  };
}
