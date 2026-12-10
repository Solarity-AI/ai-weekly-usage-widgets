# AI usage widgets design

## Brief

- **Who:** a developer on a Claude, Codex or Antigravity plan with weekly and 5-hour limits.
- **When:** at a glance on the taskbar many times a day; the card (a click on the pill) when deciding whether to start a big task.
- **Decision it helps make:** can I keep working at this pace, or will a limit run out before it resets?
- **Evidence they need:** the share of the week used, the pace of the week and of the 5-hour session, every limit
  (per-model ones too) with its reset time and its change over the last day, and the week so far as a chart.

## Direction: "Solarity widget family"

The pill and card share the Solarity taskbar widgets' look (CI, system stats, machines): a dark or light capsule on the
taskbar, a card that opens on a click (never on hover) and closes on the next click. Each widget keeps the family palette and adds only its own accent.

## Layout (Windows details card)

- **Size:** the whole screen above the taskbar: the card body is the work area of the monitor the pill is on (rcWork,
  physical pixels), so the taskbar and the pill stay visible for the click that closes it. Everything inside it is
  drawn 1.1× larger (a `LayoutTransform`; `Get-CardLayout` gives the width and height in zoomed DIP), so the text, rows
  and spacing read easily. The size is fixed: it does not shrink for short content or grow past it (1536 × 872 DIP on
  a 1536 × 960 monitor, 2560 × 1352 on 2560 × 1440). The column breakpoints below are in zoomed DIP. Sized again on every
  show and when the card moves to a monitor with another scale (`Get-CardLayout`). Its body is kept on the work area;
  its shadow margin may lie outside it.
- **Columns:** from 760 DIP wide, 2 columns 28 DIP apart: left the share used, status, the 2 pace boxes (side by side
  when the column is at least 760 DIP wide, so each box fits its label and status uncut; else one above the other) and
  the pace breakdown; right the limit rows and the burn-up chart. Narrower: 1 column, the pace breakdown only with
  *Show details*.
- **Pace breakdown:** a blank line (20 DIP, one line of its 15 DIP text) between every line, so each reads on its own.
- **Limit rows:** every limit is a row, never cut; 2 rows to a line when a column is at least 640 DIP wide.
- **No ellipsis:** at 1536 × 960 and 2560 × 1440 no text on the card is cut with "…" (`--render` lists any in
  `card-sizes.txt`).
- **Fit:** spare height goes to the chart, which grows until its column matches the other one and then fills the
  card; what is still left sits at the bottom. When the content is too tall, the pace breakdown goes first (in 2
  columns only when its own column is the taller one), then the chart shrinks (never below 90 DIP), then the chart
  goes; the verdict (share used, pace) always stays.
- Each section leads with its verdict (share used, *On pace*, the limit's share used), details after.

Pantheon’s Windows overview and seat detail fill the monitor’s work area above the taskbar. The overview is a list of
seats, highest weekly usage first, with 4 columns: Account, Weekly, 5-hour and Score. The account column fits its
longest name or sub-line plus 48 screen pixels; Weekly, 5-hour and Score share the rest of the card's width in 3 equal
columns, and the arrow sits right after Score (`Get-PantheonColumns`). The columns abut (no gap between 2 adjacent
columns) and the list fills the card from edge to edge, so no outer margin passes 48 screen pixels (about 22 on both
sides: the card's padding and hairline) and no empty band sits beside the list on a wide monitor. Each number column's
values form 1 right-aligned block (tabular digits line up by place), centred in its column, with its header ending on
the same right edge, so the 3 blocks are spread evenly. The title row and footer share the list's edges. From a 760 DIP
card the overview grows with the screen until its rows (about 54 DIP each) fill the card's height, from 1× up to 2.4×
(`Get-PantheonScale`), lowered only when the columns' content would not fit the width: about 1.3× on a 1536 × 960
laptop and 2× on a 2560 × 1440 monitor. Each row is at least 52 DIP; the
rows share the list’s height (up to 92 DIP each). Every row, the last one too, ends in the same 1 DIP rule that runs
straight to both ends (square row corners, so the rule does not bend or thin at its ends), and the footer sits right
under the last rule with no second hairline and no empty band. A row holds a 10 DIP dot in the account’s hue, the
account name and a muted sub-line: the machine, the pace word, "resets Fri 09:51" and "read 3m ago" ("saved reading
from 2h 0m ago" when the reading is old). The weekly share is bold; the 5-hour share and the score are semibold, one
step quieter. There is no hero block and no progress bar; the title row holds the logo dot, the title and the
"8 seats · 9 limits" chip; the logo dot's centre sits on the rows' dot column, the title starts where the account names start, the chip ends where the rows' rules end, and the footer starts at the dot column. The seat detail keeps a centred
reading area of at most 1,600 DIP at 1×. Below 760 DIP the weekly share sits right of the name and the 5-hour share and
score go on a line under it.

- **Colour only for meaning:** the numbers are neutral text. A weekly share is neutral below 90%, amber at 90–99% and
  red only at 100%, when the limit is reached (`Get-PantheonLevel`, `Get-PantheonLevelBrush`); the 5-hour share is
  neutral at any value below 100%; the score is neutral at every value; no reading is a muted dash. The pace word is
  amber for "Too fast" and "Cutting close", red only for "Limit reached", and muted otherwise, all at the sub-line's regular weight
  (`Get-PantheonPaceBrush`, `Test-PantheonPaceRisk`), so below 90% it is the overview’s 1 amber cue. Pantheon has exactly 1 amber and 1 red
  (`$script:PantheonAmber`, `$script:PantheonRed`), shared by the overview, the pill and both themes.

The taskbar pill shows each account’s weekly percentage, in descending weekly usage order, with ties by account name and
unknowns last; over each number, an 8 DIP dot in the account’s hue (the same hue as its dot in the overview) and its
label in muted text. The numbers follow the weekly rule above, plus 1 pace cue: a seat whose pace word on the overview is
amber ("Too fast", "Cutting close") shows its share in the same amber below 90% too, so pace risk shows without opening
the card; on-pace seats and old readings (`*`) stay neutral, and red stays for 100% only. The overview and the pill read
the pace from 1 helper (`Get-PantheonPace`), so they never disagree. It uses the higher of the 2 Antigravity pools to
represent that account. Token setup uses a narrower card sized to its instructions.

### Pantheon (Windows): the system stats widget’s look

Pantheon takes the HW widget’s (system stats) frame and type, set at runtime in
`pantheon-widget/pantheon-view.ps1` (`Get-PantheonFrame`, `$script:PantheonHues`); the other widgets keep the frame above.

| Token | Dark | Light |
| --- | --- | --- |
| Pill capsule | #2A2A40 → #18182A, full capsule (radius 18) | #FFFFFF → #EEF1F8 |
| Card | #26263B → #15151F vertical, radius 16, padding 20, the family shadow | #FFFFFF → #F3F5FB |
| Border (pill and card) | 1 DIP neutral hairline, #FFFFFF at 20% | #111827 at 22% |
| Logo dot | 14 DIP, #22D3EE → #34D399 | same |
| Row rule / pill hairline | #FFFFFF at 10% / 30% | #111827 at 12% / 25% |
| Account hues (dots) | #3B82F6 · #14A8B4 · #A78BFA · #94A3B8 · #7DD3FC · #6366F1 · #22D3EE · #A5B4FC | #2563EB · #0B6E75 · #7C3AED · #64748B · #0284C7 · #3730A3 · #0891B2 · #4F46E5 |
| Numbers (neutral) | #F8FAFC | #111827 |
| Amber (weekly 90–99%, pace word, the pill's pace cue) | #FBBF24 (8.3:1 or more) | #A35A00 (4.6:1 or more) |
| Red (a reached limit only) | #F87171 (5:1 or more) | #B91C1C (5.7:1 or more) |
| Muted text (sub-line, column headers, chip, arrows, footer, pill labels, dashes) | #C3C8DA (8.3:1 or more) | #4A5368 (6.8:1 or more) |

- **Hues:** cool, non-semantic identity hues only (blue, teal, violet, slate, sky, indigo, cyan, periwinkle), each
  between 180° and 265° or a low-saturation slate: no orange, amber, red, green, mint, pink or magenta, so no dot reads
  as a warning or a status. Each account keeps 1 hue, given round the 8 hues in
  seat ID order (the order the pill labels are made in), so it does not change when usage reorders the list, up to 8 seats
  never share one, and both pools of a shared seat share it. The light theme draws each dot in a deeper shade.
- **Type (DIP, before the overview’s scale):** title 20 bold; column headers 12.5 semibold caps, muted; account 16 bold;
  sub-line 14.7 (14 narrow); weekly 19 bold; 5-hour and Score 16 semibold; arrow 24; footer 14 muted. Pill: label
  12 bold caps beside an 8 DIP dot, weekly share 17 bold.
- **Pill cells:** a hue dot and label over the number, no meter (a number and a meter do not both fit the 35 DIP pill);
  the 14 and 16 DIP lines are centred in the 33 DIP inside the border, so the room above the label, between the 2 rows
  and under the digits is even; 8 DIP padding on both sides so digits never touch a hairline, and a 1 DIP hairline 20
  DIP tall, inset from the border as on the HW pill, between cells. The pill shows the weekly share only.

## Tokens

Colours are roles in `$script:Themes` in `claude-usage-widget\claude-usage-widget.ps1`; the Codex and Antigravity
scripts are generated from it by `tools/sync.ps1`.

| Role | Dark | Light |
| --- | --- | --- |
| Card background | #2A2A40 → #18182A | #FFFFFF → #EEF1F8 |
| Text / sub text | #F8FAFC / #A5ABC3 | #111827 / #5B6478 |
| OK (plenty left, on pace) | #34D399 | #047857 (chip text) |
| Warning (cutting close) | #FBBF24 | #92400E |
| Low | #FB923C | #9A3412 |
| Failed, limit reached | #F87171 | #B91C1C |

| Widget | Accent | Used for |
| --- | --- | --- |
| Claude | #D97757 | card mark, pill dot, section headers, reset marker |
| Codex | #6E7BF2 | the same |
| Antigravity | #3FB68B | the same |
| Pantheon | #55B9C9 | the same |

- **Accent as text:** section titles use the accent mixed toward white (dark) or black (light) until it reaches 5:1
  against the card (`Get-AccentText`); a test checks all 3 accents reach 4.5:1 on both themes.
- **Section headers (Windows):** a plain sentence-case label in the accent text (4.5:1 or more) over a 1-DIP hairline,
  no band, so the numbers under it lead (`Set-SectionHeader`). The text's contrast is still
  computed against the old band colour (`Get-HeaderTint`), which keeps it at 4.5:1 or more on the card too.
- **Hero verdict (Windows):** beside the share used, the pace status of the limit it shows ("On pace", "Too fast") in a
  capsule with that pace box's colours, 17 DIP semibold; none for stale data.
- **Chart scale (Windows):** "100%" at the top left and 25/50/75% over their gridlines; a dotted line marks now.
- **Chart reset label:** above the plot, right-aligned over the reset line, never on the lines.
- **Bars:** 8 DIP, a gradient within the level colour; the share used sits in a chip tinted with the level colour.
- **Never pink or magenta** (no #F472B6, #F43F5E, rose or fuchsia), and no purple-to-blue gradients.
- **Type:** Segoe UI. Card title 20 DIP semibold (15 pt); share used 56 DIP; limit labels 16 DIP; body text at least
  14.7 DIP (11 pt); section titles 14.7 DIP semibold, sentence case (capitals on
  macOS and GNOME). Pill: the share 16 DIP, its sub-text 11 DIP.
- **Shape:** card radius 12, padding 22 × 16, a soft shadow; pace boxes and the chart frame radius 8, section headers 6, chips a full capsule.
- **Contrast:** text at least 4.5:1 in both themes.
- **Motion:** none.

The GNOME (`linux/`) and macOS (`macos/`) cards are separate code with their own layout; they use the same palette and
accents but not this layout.
