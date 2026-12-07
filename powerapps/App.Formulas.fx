// =====================================================================
//  App.Formulas  –  paste into the App object's "Formulas" property
//  Design tokens shared by every screen (see board 07 in the designs)
// =====================================================================

// ---- Brand & neutrals -------------------------------------------------
clrPrimary      = ColorValue("#2952CC");
clrPrimaryDark  = ColorValue("#1E3A8A");
clrPrimaryTint  = ColorValue("#F5F8FF");
clrInk          = ColorValue("#101828");   // headings, primary text
clrBody         = ColorValue("#344054");   // body text, secondary buttons
clrMuted        = ColorValue("#475467");   // captions (passes 4.5:1 on white)
clrBorder       = ColorValue("#E4E7EC");
clrBorderStrong = ColorValue("#D0D5DD");
clrCanvas       = ColorValue("#F4F6F9");   // screen background
clrSoft         = ColorValue("#F9FAFB");   // weekends / outside month
clrTrack        = ColorValue("#EEF1F5");   // progress-bar track, taken seat
clrAlert        = ColorValue("#B42318");   // "not set" warnings

// ---- Status palette (always shown with a text label too) --------------
tblStatus = Table(
    {Status: "Office",  Bg: ColorValue("#E0EAFF"), Fg: ColorValue("#1E3A8A"), Ring: ColorValue("#2952CC")},
    {Status: "Remote",  Bg: ColorValue("#DDF4EF"), Fg: ColorValue("#0B5E52"), Ring: ColorValue("#14917E")},
    {Status: "Leave",   Bg: ColorValue("#FDEBD3"), Fg: ColorValue("#8A3B07"), Ring: ColorValue("#F2A93B")},
    {Status: "Holiday", Bg: ColorValue("#F2F4F7"), Fg: ColorValue("#475467"), Ring: ColorValue("#98A2B3")},
    {Status: "Not set", Bg: ColorValue("#FFFFFF"), Fg: ColorValue("#B42318"), Ring: ColorValue("#B0B7C3")}
);

// ---- Type scale (Power Apps sizes are points: 1pt ≈ 1.33px) ------------
szTitle   = 16;    // 22px page title
szKpi     = 18;    // 24px KPI numbers
szH2      = 11.5;  // 15px card titles
szBody    = 10.5;  // 14px body
szSmall   = 9.5;   // 13px
szCaption = 9;     // 12px captions / section labels
