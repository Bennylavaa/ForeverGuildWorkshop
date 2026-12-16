# Forever Guild Workshop

Formerly "Guild Workshop": renamed in 1.0.2 so it can sit next to another addon of that name.
Your data moves over by itself the first time both are installed (see the popup), then delete
the old GuildWorkshop folder.

Who in your guild crafts what, and what every guildmate is: class, level, rank and professions,
with skill, specialization and every recipe they know.

The window has four tabs: **Guild** (roster, chat, profiles, recruitment, welcomes), **Crafting**
(Crafts and Members, switched at the top of the professions list), **Orders** and **Bank**.

* **Crafts**: every recipe the guild can make, with crafters listed online first. Click one to see
  what it makes, its reagents, and who can craft it (with a Whisper button for each).
  **Nobody makes** lists the recipes no one in the guild knows.
* **Members**: the whole roster, each with profession chips and skill bars. Click a member for
  their card: skill, specialization, where the data came from, and every recipe they know.
* **Cooldowns**: for recipes like Mooncloth and transmutes, each crafter shows **Ready** or the
  time left (for example **2d 4h**), shared between Workshop users. **?** means that crafter hasn't
  shared their timers. Ready crafters are listed first.
* **Tooltips**: "Guild crafters: …" on any item a guildmate can make.
* `/gw` (or `/fgw`): open or close the window. `/gw crafts`, `/gw members`, `/gw sync`, `/gw peers`, `/gw scan`,
  `/gw tooltip`, `/gw minimap`, `/gw reset`, `/gw help`.

## Where the data comes from

| Source        | What it gives                                   | Priority |
|---------------|-------------------------------------------------|----------|
| Your own scan | your ranks, specialization, recipes             | 100      |
| Workshop sync | guildmates running Guild Workshop               | 45       |
| Plugins       | whatever another addon submits                  | 30 (default) |
| Guild roster  | professions only, for members with no addon     | 10       |

Your recipes are read from your profession window, and also checked against the recipe catalog
without opening anything.

**Recipe catalog.** On WoW: Forever, Workshop ships a catalog of every recipe of every profession:
what it makes, what it needs, its skill colours and specialization (`Data/RecipeCatalog.lua`,
copied from GuildOS's generated data, MIT, by Chehul; Workshop does not need GuildOS). It powers
the bank's profession filter, reagent lists, "used by" and Nobody makes from the first login.

## Syncing

Guild Workshop needs no other addon, and talks only to other copies of itself. Every guildmate who runs it shares their professions and
recipes with every other one over its own addon channel: a short summary goes to the guild at
login and every 15 minutes, and a recipe list is sent (by whisper) only to someone whose copy is
out of date. `/gw peers` lists who is syncing.

Each player's recipes come from their profession windows and the catalog.

What each recipe makes and needs is in the catalog, and shared too (for anything newer than it). A profession window lists every recipe of that
profession, learned or not, so once anybody running the Workshop opens a profession, everyone's
bank filter, reagent lists and "used by" cover it. Workshops compare how many
recipes they hold per profession at login, and one that holds more sends the rest to the guild.

## Materials wanted

Post the materials you're after, like Arcanite Bar x20 and Arcane Crystal x10, so guildmates can send them. Posts sit in the **Orders** list beside craft orders; press **Ask for materials** there to make one. Add items by shift-clicking them, dragging them onto the window, or typing a name or ID. Or open a recipe in **Crafts** and press **Request materials**: the post is filled with what the recipe takes, and you set how many crafts.

**For me** lists the posts you could help with: items one of your gathering professions brings in (Mining, Herbalism, Skinning, Fishing), items you can make, and items in your bags. New ones count on the Orders tab and show in the login summary. Press **Pledge** on an item to say how many you'll send, then trade or mail them. The trade and mail bars put your pledged items in and count what was sent. The poster closes the post with **Got everything** or cancels it, and officers can take a post down. `/gw wanted` opens the list.

## Craft orders

Enchants can be ordered too. Trade the enchanter, put your item in **Will not be traded**, and once the trade goes through the order is done.

Ask the guild to craft something: open a recipe in **Crafts** and press **Request craft**. Then
choose the following:

* **How many** you want.
* **Who brings the materials**: you, or the crafter.
* **An optional tip**, in gold and silver.
* **Which crafter**: anyone who can make it, or one by name. If that crafter declines, the order
  opens to everyone.
* **A short note.**

The order reaches every guildmate running Guild Workshop. Crafters who can
make it get a chat line and a sound.

The **Orders** tab has four lists, each showing how many it holds:

* **For me**: orders sent to you, orders you accepted, and open orders you can craft, plus
  materials posts you could help with. The Orders tab shows this count.
* **Mine**: the orders and posts you placed.
* **All orders**: every craft order in the guild that is still going.
* **Materials**: every open materials post.

The card for an order shows the following:

* Its steps: Requested, Accepted, Materials, Done.
* Who is who.
* The materials it needs, set against what you carry.
* The buttons your part allows: Accept, Decline, Give back, Materials sent or received,
  Mark done or Received it, and Cancel.

Handing things over:

* **Trade.** Open a trade with the other person and a bar appears under the trade window. **Put in
  trade** fills in what you owe: the materials and tip if you placed the order, or the crafted
  item if you are the crafter. When the trade completes, the order moves on by itself, and a tip
  that went with it is marked paid.
* **Mail.** The mailbox shows a bar of mails to write. **Fill mail** writes it for you. The order
  moves on once the game confirms the mail was sent.

The rules:

* Each member can have up to 5 open orders.
* An open order nobody takes expires after 7 days.
* Closed orders are kept for 14 days.
* If two crafters accept at once, every client keeps the same one: the earlier acceptance.
* A guildmate who logs in late hears about running orders from the people in them.

`/gw orders` opens the tab.

## Guild bank

The **Bank** tab shows the guild bank from anywhere. Anyone who opens the bank at a guild banker
with the Workshop reads every tab they can see, plus the gold and the logs, and shares it with the
guild. A newer read of a tab replaces an older one, whoever made it. Guildmates who log in later
get the newest copy from someone online.

It has three lists:

* **Items**: everything the bank holds, by tab. It shows as a **grid** of icons with counts, or as
  a **list** with names. Toggle between them at the top right.
  * With one tab picked, the grid is that tab's 98 slots, 14 across and 7 down, as the bank lays
    them out. Items the search or profession filter leaves out stay in place, dimmed.
  * Under *All tabs*, the grid shows every tab's slots in a rounded box of its own, the tab's
    name and fill on top. A search or profession hides the tabs where it finds nothing. The list
    view there is one line per item with its total.
  * Shift-click a grid icon to link it in chat.
  * The profession picked on the left narrows the list to what that profession's recipes make or
    use. The search box filters by name.
  * An item's card shows which tabs hold it, which recipes use it, and who took some lately.
  * **Request from bank** asks for some of it.
* **Requests**: members asking the bank for items.
  * Anyone can press **I'll send it**.
  * At the guild bank, Guild Workshop's bank bar (drag it anywhere; it stays put) takes the item out for you, one stack at a
    time.
  * The mailbox bar then mails it. A finished mail or trade closes the request by itself.
  * The asker can cancel. Officers can decline.
* **Ledger**: deposits and withdrawals, kept beyond the game's 25 lines per tab.
  * A line read twice is counted once, and two equal deposits in the same hour stay two.
  * The card shows the gold, its change over the week, the tax, and who gave the most this month.

Crafting tie-in:

* Recipe cards show how many of each reagent the bank holds. Click a reagent to see it in the bank.
* Order materials and the order dialog show the bank's count.
* Item tooltips show the bank's count.

**Bank tax.** The guild master sets a rate from 0 to 50%, with `/gw tax 5` or on the Ledger card.
Every item withdrawn after that owes that share of the item's value, taken from the guild's
shared price book so every member sees the same sums:
* **Custom prices:** an officer sets one on an item's card (**Set tax price**). It wins over the
  auction price from then on, and for withdrawals still pending.
* **Auction prices:** the guild master's and officers' Workshop shares their Auctionator price for
  withdrawn items, but only when Auctionator saw the item at the auction house in the last 3 days.
  When Auctionator has no fresh price, their TSM market value is shared instead (TSM can't say
  how old one item's price is, so it relies on the TSM desktop app keeping it current). The newest
  one counts. Members' own auction addons are not used.
* A withdrawal uses the price in force when it was made. One made before any price is known is
  **price pending** and counts nothing until an officer's price arrives.


Gold deposited to the bank pays the tax. The Ledger card lists who owes what, and you get one chat
line when your own balance grows. At the bank, **Pay tax** deposits what you owe.

**Officer tools at the bank.** Officers and up get a row of buttons on the bank bar,
which works with any bag addon:

* **Organize tab.** This stacks partial stacks together, then sorts the tab you have open by
  kind, quality and name, filling one bracket of two columns at a time, like the bank draws it.
  * Each bracket keeps one theme: a theme starts a fresh bracket and the rest of its last one
    stays empty. It uses the finest themes that fit the tab: sub-kind (Herbs, Leather…) first,
    then kind (Trade Goods, Consumables…), then kinds packed so none splits across two brackets.
    A tab too full for any of those spends its few empty slots where they stop a kind from
    splitting, and runs on with no gaps once they're used up.
  * Moves go one at a time, each as soon as the server has answered the last: sent together, the
    bank took one and kept the rest locked for seconds.
  * They work in passes, like EllesmereUI's bag sort: every move that touches no slot twice goes
    out in the same frame, then the real tab is read again once the server has answered. A
    guildmate moving things meanwhile doesn't break it.
  * If whole passes stop landing, it falls back to one careful move at a time.
  * There's no cap on moves. A run stops when the bank closes, you enter combat, you press
    **Stop**, or the bank refuses several careful moves in a row.
* **Cleanup.** On an item's card in the Bank tab, officers press **Mark for cleanup**. The marks
  are shared with the other officers. At the bank, **Cleanup (N)** takes every marked stack out
  into your bags.
  * At a vendor, a **Sell guild bank cleanup** button sells only what came out that way.
  * Next time you open the bank, **Deposit cleanup gold** puts the money back.

**Guild settings** (Bank > Settings, or `/gw settings`). These rules are the same for the whole
guild. Officers pass them on to anyone who logs in later.

| Setting | Who changes it | Default |
| --- | --- | --- |
| Officers: guild ranks 0 up to N | the guild master | ranks 0-1 |
| Who sends bank requests: everyone, or officers only | officers | everyone |
| Open requests per member | officers | 10 |
| Bank tax | the guild master | off |

Officers decline requests and pass the settings and the tax on. Only the guild master can change who counts as an officer, so an officer
can't make more officers.

`/gw bank`, `/gw ledger` and `/gw requests` open each list.

## The Guild tab

The Guild tab is full width (the professions rail hides while it shows).

* **Roster:** the whole guild in a table.
  * **Columns** picks what shows, and the arrows set the order. The choice is saved for every
    character on the account. Member always comes first.
  * Columns on offer: level, class, rank, last seen, professions, zone, public note, officer note
    (if your rank can read them), birthday, Discord, join date, missing enchants, and the Guild
    Workshop version they run (orange when older than yours; "old" for early test copies, which
    don't send it).
  * **Enchants**: how many of a member's enchantable items have no enchant (red), or "all".
    Each Workshop user's own gear is read and shared (nobody is inspected), so members without
    Guild Workshop show nothing. Slots: head, shoulder, chest, legs, feet, wrist, hands, back, main
    hand, and the off hand when it is a weapon. Hover or click a member to see which are missing.
  * Drag a header left or right to move its column (Member stays first).
  * Click a header to sort by it, and again to flip the order. Drag the edge of a header to make
    that column wider or narrower; double-click the edge to reset it. Widths are saved for the
    account (Columns > Reset puts everything back). Member fills the leftover space until you
    give it a width of its own.
  * Hover a member for everything at once. The header search box filters by name, class, level,
    note, zone, rank, Discord or profession. Every word must match: `60 shaman`, `55-60 druid`,
    `leath`. A number up to the level cap is a level; a range like `55-60` is levels too.
  * **Professions** show as icons, secondary ones too; hover one for its name and skill.
  * **Click** a member for their panel: level, class, zone, rank, last online, professions (an icon
    each, secondary ones too: hover for the name and skill, click for their recipes), birthday,
    Discord, join date, Workshop version, enchants, and their notes. Buttons: Whisper, Group
    Invite, Copy name, and for ranks allowed to, Promote, Demote and Remove (Remove asks again).
  * **Right-click** a member for Whisper, Invite to group, Copy character name, Copy Discord name (when they set one),
    Show details, Show their recipes, Edit notes (game's window, for ranks that may), their other characters
    (a click opens each), and for who may: Set their main, Not an alt, Make this the main, Set join date.
    Promote, demote and remove stay on the member panel: they need its secure button.
  * **Invite Member** (ranks that may invite; not on WoW: Forever) asks for a name.
  * Columns that don't fit the window are left off, and the bar says how many.
  * **Game's guild window** opens Blizzard's own window.
* **Invite to guild** is added to the game's right-click menu on a player's name in chat, on a
  target or a party member, for ranks that may invite and players not already in the guild (not
  on WoW: Forever).

**What the game lets an addon do here.** WoW: Forever blocks addons from a few guild actions,
even from a click:
* **Guild invites**: blocked every way an addon can try, so on Forever the Workshop has no
  invite buttons. Tested in game: the game's own Add Guild Member box opened by the addon
  (`ADDON_ACTION_FORBIDDEN`) and `/ginvite` from a secure button you click
  (`MACRO_ACTION_FORBIDDEN`). A line left in the chat box is blocked too, and the
  chat box then blamed on the addon until a reload. Use the game's own guild window, or type
  `/ginvite Name`. On retail and TBC Anniversary the Workshop's invite buttons work.
* **Promote, Demote, Remove**: the game's functions are blocked, but its own `/gpromote`,
  `/gdemote` and `/gremove` run from a secure button you click. The panel's buttons work that
  way, one step per click, never in combat.
* **Notes**: addons can't write them. The panel shows them, and "Edit notes in the game's window"
  opens Blizzard's roster.
* **Copy name**: addons have no clipboard, so the name comes selected in a box for Ctrl+C.
* **Stats:** the guild in numbers and graphs, for members active in the last 1, 3 or 6 months, or
  all of them. It shows a summary, classes, a level graph (each level's bar split by class),
  professions (how many know each one and the best skill), when members were last online, who
  joined and left in the last 30 days, and a class × level grid. Hover a bar or cell to see who is
  behind it; click it to show just those members in the Roster (the gold chip there clears it).
  `/gw stats` opens it.
* **Chat:** guild chat, plus officer chat for officers, with a box to talk in.
  * On WoW: Forever the server's own history shows, including what was said while you were away.
    Elsewhere the Workshop keeps the last 1000 lines of /g. Officer chat is kept the same way (1000 lines, on disk) on characters whose rank can read it; it is never sent anywhere.
    The server sends officer history only once it is asked for, so opening the Officers tab asks
    (and asks again for a few seconds until the lines arrive).
  * Item and player links are clickable.
  * **Mentions**: a line that says your first name, one of your watch words, or
    (officers) "officer" in /g is marked in gold, plays a sound and prints a line. The Mentions
    panel beside the chat lists the last ones, with switches for the sound and the officer call.
    Click one to see it in the chat: the right tab (guild or officers) opens, scrolled to that line,
    which is marked >> <<.
    Personal: nothing is shared.
* **Profile:** your birthday (month and day only), Discord name and timezone, shared with the guild.
  * **Timezone** comes from your computer's clock (it follows daylight saving) unless you set it with
    - and + (half an hour a step); **From my clock** goes back to the clock. It is shared at once.
  * **Your card, as the guild sees it**: a preview of what you share.
  * **My characters**: this account's characters in the guild (each shows up once you log in on it).
    Click one to make it your main; the others become its alts.
  * Your settings: opening over the guild window, recruitment reminders, welcome help, tooltips,
    the minimap button, linking your characters by themselves, the mention sound and officer ping,
    and the setup again.
* **Spec** comes from each member's own talents: the tree with the most points ("Holy (31/20/0)"),
  read by their own Guild Workshop and shared, so nobody is inspected. It updates when talents
  change. Its role shows as an icon (tank, healer, damage); in Profile (and in the first-run setup) each
  character can pick its **main spec** by hand instead ("From talents" goes back) and an **off spec**,
  each with its role (Feral as Bear or Cat), shared the same way.
  The roster has **Spec** (main spec, then the off spec's role icon) and **Timezone** ("EST")
  columns in Columns, and the member card shows spec, off spec and timezone.
* **Recruit**: the guild's ads (up to 10, officers keep them, shared with everyone) and your own
  (up to 30, this account only), switched at the top like the welcome lines. **When I post, use**
  picks the guild's, yours or both; each post takes the next ad in turn (marked "next ›"). Officers
  set the channels it goes to (Trade, LookingForGroup, General or any custom channel by name) and how
  often officers get a reminder. Anyone can click **Post the ad now**.
  Guild Workshop 1.6 and older cannot read a setup with several ads: update everyone.
* **Posting** a welcome or the recruitment ad goes through the same kind of secure button as Promote:
  the click runs `/g ...` (or `/2 ...` per channel) as your own line. On WoW: Forever the game blocked
  the addon's own click from posting in guild chat.
* **News:** what is happening in the guild.
  * Each section sits in its own box, and long lists scroll inside it.
  * **Message of the day** and the guild information. Members whose rank may change the message of
    the day get **Edit**; **Set** posts it as their own `/gmotd` (the game takes it only from a click).
  * **Birthdays:** today's, with **Wish happy birthday** (a line in guild chat), then the next 30 days.
  * **Guild newsletter:** like the message of the day, but longer: up to 2,400 characters with line
    breaks, under a title. Officers and the guild master **Write new** issues or **Edit** the current one,
    and can delete one. It reaches everyone with Guild Workshop, also members who log in later.
    A popup tells members about a new or updated issue as it arrives, or at login when it changed
    since they last read it. The arrows go back through older issues (the last 20 are kept).
    Who joined and left is now on the **Stats** page.
  * **Polls:** officers and the guild master ask a question with 2 to 8 answers. They can allow several
    answers, hide who answered what from members (officers still see it), and have it close after a day, 3 days, a week, 2 weeks or
    never; they can close or delete it any time. Everyone answers once: alts share their main's
    answer, and an answer cannot be changed. Results show once you answered, once the poll closed,
    and always to officers. A new poll is announced in chat, and the News tab shows how many wait
    for your answer. Polls and answers are passed on to guildmates who log in later.
* **Recruit** and **Welcome** show only to officers: the ranks the guild master sets as Officers in
  Bank > Settings (by default the guild master and rank 1).
* **Welcome:** two lists of welcome lines (`{name}` and `{guild}` are filled in).
  * **Guild's lines** (up to 15) are written by officers and shared with everyone.
  * **My lines** (up to 30) are yours alone, saved for every character on the account.
  * **When I welcome, use** the guild's, mine, or both. One line is picked at random. With
    "Mine" and no lines of your own, the guild's are used.
  * Click a line to change it, × to remove it.
  * When someone joins, **every officer online** gets the welcome popup, each with a line picked
    at random from the lines they use. An officer can turn theirs off. Members never get it.
  * Officers also set the guild's welcome switch and who hears when someone leaves (nobody,
    officers, everyone). The last 100 joins, leaves and kicks are listed, including those from while you
    were offline: at login the Workshop reads the guild's event log (who left or was removed, by whom,
    and when) and compares the roster with the one it saw last time. Whoever hears leaves gets one
    summary a little after login, naming each one's other characters still in the guild.

**Alts.** Which characters belong together, shared with everyone running Guild Workshop.
* The member panel lists a character's other characters, one row each: class icon, name in class
  colour, level and class, an online dot, and **MAIN** on the main. Click one to open it. The roster's
  hover tooltip names them too. The panel scrolls with the mouse wheel when the window is short.
* **Officers** link anyone: **Set their main** (type the main's name, a first name is enough when only
  one member has it), **Not an alt**, and **Make this the main** (the old main and the other alts
  move under it).
* **Your own characters link themselves.** Workshop's saved data covers your whole account, so each
  character records itself when you log in on it. About a minute after login, your characters that
  nobody has linked or unlinked yet join the main your others already have; if none of them is grouped,
  they all go under your highest level one. A chat line says what it did. Change it on a member card:
  **Make this the main**, or **Not an alt** (an unlink stays: it is never redone automatically).
  To turn it off: `/run ForeverGuildWorkshopDB.settings.autoAlts=false`.
* Members can't link other players' characters, and never undo an officer's link. Other players'
  characters are only linked when an officer does it, or when that player runs Workshop.
* When someone **leaves or is removed**, the alert names their other characters still in the guild,
  and which is the main.

**Join dates.** The Workshop records joins from the game's "has joined the guild" line and its
guild event log, which only reaches back a few weeks. A member who turns up on the roster while
you were offline gets "by" a date instead. Members who were already in the guild before anyone ran
the Workshop have no date: the game keeps no record of when they joined.
**Officers can set one**: \

**Why posting needs a click.** WoW: Forever drops chat lines that an addon sends from a timer.
So the ad and the welcome each come as a small popup with a button, and the click sends the line.
Recruitment reminders go only to officers who turn on "Remind me to post". When someone joins,
every officer online gets the welcome popup, each with its own random line.

**Opening over the guild window.** With that setting on, J and the guild micro-button open the
Guild tab instead. Ctrl+J still opens the game's window (unless you bound Ctrl+J to something else).

**First-run setup.** A short setup opens once per character. It adapts to your rank:
* everyone: how to open the Workshop, mention sound and the login summary; then the profile
  (birthday, Discord, timezone, specs); then your professions, each marked "recipes shared" or
  "open its window once" (it updates as you open them);
* officers: reminders, welcomes and the officer-call ping;
* the guild master: the guild's rules.

On a new character of an account that already did it, only the short version: that character's
specs and professions (settings, profile and timezone carry over, and alts link to the main by
themselves). The login summary waits until the setup is closed.

Run it again (the whole of it) with `/gw setup` or from Profile.

**Show me around.** A walkthrough of the whole window in order: Guild (the roster's bar, columns,
headers and members, then your own member card as the guild sees it; News, Chat and Profile part by
part), then Crafting, Orders and Bank and their sections, then the search and the sync line. Each
step opens its part, frames it in gold and explains it in a note drawn above everything (Back /
Next / Close; Escape ends it). Officers get Recruit, Welcome and Bank settings too. From the
setup's last step, Profile or `/gw tour`.

`/gw roster`, `/gw chat`, `/gw profile`, `/gw recruit` and `/gw welcome` open each part.

### Attunements and keys

Guild Workshop tracks two:

* **Onyxia's Lair.** Drakefire Amulet (quest 6502, Alliance) or Blood of the Black Dragon Champion
  (6602, Horde). Shown as Onyxia's dragon-head icon.
* **Upper Blackrock Spire key.** Seal of Ascension (quest 4743). Shown as a ring icon.

Each character's Workshop checks its own quests at login and whenever a quest is handed in. Once a
character has one it keeps it, and a member's record never loses it. It travels with the spec and
timezone (the T message's 9th field), so guildmates pass it on for members who are offline. The
icons show (name on hover) on the member card, on Profile and in an optional roster column
(Attuned). Roster search finds "ony", "onyxia" or "attuned" for Onyxia, and "ubrs" or "key" for
the Upper Blackrock Spire key.

**Member card parts.** The Card button above the roster picks what member cards show (zone, rank,
specs, last online, attunements, professions, birthday, Discord, timezone, join date, Workshop
version, enchants, other characters, notes). Saved for the account; "Show all" puts everything back.

### Since you were last on

A small window of its own, about 20 seconds after login (never in combat, never the first time):
who joined or left while you were away, the message of the day if it changed, birthdays today,
polls waiting for your vote, craft orders that need you and bank requests you can fill. Click a
line to open that part of the window. It opens only when there is something to say. Turn it off
with "Don't show at login" in the window or in Profile > Your settings; `/gw digest` shows it
anyway.
## For addon authors: the API

Add `## OptionalDeps: ForeverGuildWorkshop` to your `.toc`, then use `ForeverGuildWorkshopAPI` (the same table
as `ForeverGuildWorkshop.API`).

```lua
local GW = ForeverGuildWorkshopAPI
if not GW then return end

-- Read
local m = GW:GetMember("Ana")               -- { key, name, class, level, rank, online, professions = { [line] = {...} } }
for key, member in GW:IterateMembers() do end
local who = GW:GetCrafters(recipeSpellID)   -- { { key, name, class, online, rank, max } }, online first
local who2 = GW:GetCraftersForItem(itemID)
local info = GW:GetRecipeInfo(recipeSpellID) -- { id, name, icon, line, out, outCount, reagents = { {itemID, count} } }

-- Be a source of data
GW:RegisterSource("MyAddon", { label = "My Addon", priority = 30,
    status = function() return "linked" end,
    collect = function(api) --[[ the user pressed Sync ]] end })
GW:SubmitMember("MyAddon", "Ana", {
    [164] = { rank = 300, max = 300, spec = 9788, recipes = { 2660, 2663 } },
}, { full = true })

-- Provide recipe data
GW:RegisterCatalog("MyCatalog", {
    byLine = { [164] = { 2660, 2663 } },
    info = function(id) return { line = 164, out = 2862, reagents = { { itemID = 2835, count = 1 } } } end,
})

-- Add buttons to the cards
GW:RegisterRecipeAction("myaddon-order", {
    label = "Request craft", order = 50,
    enabled = function(recipe) return #recipe.keys > 0 end,
    onClick = function(recipe, firstCrafterKey) end,
})
GW:RegisterMemberAction("myaddon-note", { label = "Add note", onClick = function(member) end })

-- Craft orders
local order, why = GW:PlaceOrder(itemID, { n = 2, mode = "mats", tip = 50000, note = "for raid", to = "Ana" })
local list = GW:GetOrders("forme")          -- nil (all), "forme" or "mine"
GW:OrderAction(list[1], "accept")           -- accept | decline | release | mats | done | cancel
GW:OpenOrderDialog(itemID)
GW:RegisterOrderSystem("MyAddon", {         -- list your own addon's orders in the Orders tab
    label = "My Addon",
    list = function() return { { id = "1", who = "Ana", item = 2862, n = 1, st = "open", ts = time() } } end,
    act = function(order, what) end,
})

-- Guild bank
local n = GW:GetBankCount(itemID)
local byId, readAt, readBy = GW:GetBankItems()
local copper, at, by = GW:GetBankMoney()
local lines = GW:GetBankLedger({ days = 7, item = itemID })
GW:RequestFromBank(itemID, 20, "for raid")
local rate, since, owing = GW:GetBankTax()

-- Listen
GW:RegisterCallback("MyAddon", "MEMBER_CHANGED", function(event, key) end)
-- events: MEMBER_CHANGED(key), DATA_CHANGED, ROSTER_UPDATED, SELF_SCANNED, ORDERS_CHANGED,
--         BANK_CHANGED, BANK_REQUESTS_CHANGED

-- Drive
GW:Open("crafts", recipeSpellID)   -- or GW:Open("members", "Ana")
GW:Sync()
```

Profession ids are skill lines: Alchemy 171, Blacksmithing 164, Enchanting 333, Engineering 202,
Leatherworking 165, Tailoring 197, Jewelcrafting 755, Inscription 773, Herbalism 182, Mining 186,
Skinning 393, Cooking 185, First Aid 129, Fishing 356.

## Sync protocol

Addon prefix `GWorkshop`, plain text. The summary goes to the guild; recipe lists are sent only
on request, by whisper, and only when they have changed.

Craft orders are `O^...` messages to the guild: `new`, `act` (acc, dec, rel, mats, done, can),
`ask` at login, and `have` in answer. The field layout is at the top of `Orders.lua`. Whoever
sends a change is always its author, and every client applies the same rule to it. Older
versions of the Workshop ignore these messages.

The guild bank uses `B^...` messages to the guild:

* tab contents in parts (`t`), the gold (`m`), and the ask at login (`ask`)
* ledger lines (`l`, `lh`)
* requests (`rn`, `rs`, `rh`)
* the tax rate (`tax`)
* the guild settings (`cfg`)
* cleanup marks (`cln`)

`Bank.lua` and its sibling files list the fields.

Profiles use `P^...` messages: `p` (my own birthday and Discord, taken only from that member), `j`
(a join just seen), `d` (what I hold, in answer to a login's `ask`), `v` (the version I run, at login)
and `vd` (the versions I know, sent with `d`). Alts travel as `K^l` (alt, main, time, who set it) and `K^ask`; `Alts.lua` has the rules. Recipe details (what each recipe makes and needs) travel as `X^n` (how many I hold per
profession), `X^ask` and `X^d`; `Reagents.lua` lists the fields. Enchants use `E^g` (my enchantable slots: slot, item,
enchant) and `E^ask`; `Gear.lua` lists the fields. Spec and timezone use `T^m` (mine: timezone in quarter
hours from UTC, points per talent tree, off spec, main spec) and `T^ask`; `Character.lua` lists the fields.
Polls use `V^...`: `p` (a poll, in parts), `x` (closed), `d` (deleted), `v` (my answer), `t` (answers passed
on) and `ask`; `Polls.lua` lists the fields. A poll, a close and a delete each carry the officer who
made it, so any member can pass them on; after logging in, a member sends back whatever they know that
the guildmates' answer lacked. Members who are offline are caught up too: a login sends when it was last online (`Y^ask`, `E^ask`, `T^ask` carry it), and one member passes on offline members' professions and recipe lists (`Y^s`, lists by whisper with `Y^r`/`Y^l`, checked against the summary's hash), gear (`E^d`) and spec and timezone (`T^d`) that changed since. The recruitment setup (`N^cb`), guild settings and bank tax are passed on by members too when no officer is online, naming the officer who set them. Recruitment and welcomes use
`N^...`: `c` (the guild's setup in parts, taken only from officers, newest wins), `ask`, and `wc` (an
officer claiming a new member's welcome). `Profiles.lua` and `Notices.lua` list the fields.
