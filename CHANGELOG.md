# Forever Guild Workshop

## v1.1.8 (2026-12-31)

- **The cooldown reminder only names crafts that make a profit**, with the profit next to each. For transmutes it names your most profitable one. It uses your TSM or Auctionator prices; without either, it reminds you about Mooncloth and the transmutes that share a cooldown.
- **Fixed:** Iron to Gold and Mithril to Truesilver have their own cooldowns, so they no longer hold back the reminder for your other transmutes.

## v1.1.7 (2026-12-31)

- **Turn a recipe into an Auctionator shopping list.** With Auctionator installed, a recipe has a Shopping list button next to Where to learn. It saves the materials for one craft, with amounts, as a list named after the recipe. At the auction house it opens the Shopping tab for you. Materials a vendor sells for less are left out.
- **Shopping lists for work orders too.** An order you bring the materials for has the same button. It takes off what's already in your bags.
- **Know when your cooldowns are ready.** A chat line tells you when you can craft Mooncloth or a transmute again, on this character or your alts in the guild. Turn it off in Guild > Profile > Crafting extras, or with /gw extras.

## v1.1.6 (2026-12-31)

- **Spot alts in the roster.** Alts have a small icon after their name. Hover it to see who their main is.

## v1.1.5 (2026-12-30)

- **Know when someone wants a guild invite.** If your rank can invite and someone whispers you something like "guild invite", a small window shows their name with a button to copy the /ginvite line. The game lets no addon send guild invites, so you paste it in chat and press Enter.
- **It works for friends too.** If someone whispers "guild invite Bob Smith", even a guildmate, the window fills in Bob Smith. You can fix the name before you copy it.
- **Guild invite when you right-click a name** in chat.
- Turn the popup or the menu option off, or change the words it listens for, in Guild > Profile > Invites or with /gw invites.
- **A tidier lockbox tooltip.** Each guild rogue gets their own line with their lockpicking skill, online ones first.

## v1.1.4 (2026-12-29)

- **Stack numbers are easier to read** in the guild bank's grid view: bigger, white and outlined.
- **The roster remembers how you sort it.** Click a column, like level, and it stays sorted that way the next time you log in.

## v1.1.3 (2026-12-29)

- **Choose where bank tax prices come from.** Officers and the guild master can pick TSM first, Auctionator first, TSM only or Auctionator only in Bank > Settings, for the whole guild. It starts on TSM first.
- **Choose your own auction prices.** Craft profit and the bank list can use TSM first, Auctionator first, or only one of them. This is just for you: pick it in Guild > Profile > Crafting extras, or with /gw extras.
- **Bank tax only uses recent prices.** TSM's data has to be less than a day old, and Auctionator needs a scan from today or yesterday (it was 3 days). Prices an officer sets by hand still win, and prices already recorded don't change.

## v1.1.2 (2026-12-28)

- **Chat tags.** Guild and officer chat can show extra details before a guildmate's message: their main's name on alts, role icon, level, a murloc for their first week, and a cake around their birthday. A hammer can mark linked items and recipes that one of your characters can make. Each one has its own switch, all off to start with. Open them from Guild > Profile or with /gw tags. Only you see them.
- **Only officers send bank requests by default.** This applies to guilds that have never changed their bank settings. Officers can switch it to Everyone in Bank > Settings. Guilds that have already saved their settings keep them.
- **Only real timezones.** The timezone buttons no longer stop on ones that don't exist, like UTC-5:30. Anyone who had one of those saved goes back to their computer's clock.
- **Where to learn a recipe.** Recipes have a "Where to learn" button that shows whether a trainer or a recipe item teaches them. With Questie installed it also lists the trainers, vendors, quests and drops, and can show them on your world map.
- **Where to find materials.** With Questie installed, right-click a reagent (or click its map icon) to see who sells it, where to gather it and what drops it. Map shows every spot on your world map as colored dots: hover one to pick out the rest of its kind, click to set a waypoint, shift-click to remove. Nearby spots show on the minimap too.
- **Craft profit.** With TSM or Auctionator, recipes show what the materials cost, what the result sells for and the profit after the auction house cut. You can sort recipes by profit.
- **Lockpicking on lockboxes.** A locked box's tooltip shows which guild rogues can open it. Rogues share their skill once they are on this version.
- **Ctrl-click to try gear on** in the dressing room, from recipes, orders and the guild bank.
- Each of these can be turned off in Guild > Profile > Crafting extras, or with /gw extras.

## v1.1.1 (2026-12-26)

- **Cooldowns view in Crafting.** A new button shows only the recipes with a cooldown that the guild can make, with the ones somebody has ready at the top.
- **Fixed recipes wrongly tagged as cooldowns.** Some enchanting recipes showed a cooldown they don't have.
- **Transmutes link the transmute.** Shift-clicking one in Crafting or Members, or using Ask guild, no longer links the item it makes.
- **Hover to see specs in the roster.** Point at the role icons, or anywhere on the row, to see someone's main spec, off spec and talent points.
- **The mail and trade panels stay out of the way.** The "To mail" panel only shows at a mailbox, and no longer covers the trade window's buttons. You can drag either panel anywhere, and right-click it to put it back. Both have a cleaner look, and the mail panel shows what is missing from your bags. With TSM's mail window open, it can send the mail itself. The trade panel also shows when you trade an alt of the person on the order. It lists the materials owed and counts them as they go in, and one trade can cover the materials for several orders.

## v1.1.0 (2026-12-26)

- **Fixed people being listed as leaving twice.** Someone who left more than a day before you logged in showed up again in Comings and goings with your login time. Existing duplicates are cleaned up the next time you log in.
- **Craft orders move on by themselves when mail arrives.** Take the materials or the finished item out of the mailbox and the order advances once everything is in your bags, also when it was sent from an alt.
- **Enchanting in a trade finishes the order,** even when the materials are handed over in that same trade. An item in the enchant slot with no enchant put on it no longer counts.
- **No more "No player named ... is currently playing" from syncing.** The addon stops syncing directly with someone once they log off.

## v1.0.9 (2026-12-22)

- **Shift-click links everywhere.** Shift-click an item, recipe, reagent, order, bank request or wanted material on any tab to link it in chat. Links go into the chat box you're typing in, including WIM whisper windows.
- **Fixed raid warning errors.** Guild alerts and the update reminder now use the addon's own on-screen text, so they no longer cause errors in the game's raid warnings.

## v1.0.8 (2026-12-20)

- **Update reminder.** If guildmates are running a version of Forever Guild Workshop two or more releases newer than yours, you get a message in chat and on screen asking you to update, once per session.

## v1.0.7 (2026-12-20)

- **Anyone can catch you up on requests.** A craft order, bank request or wanted post made while you were offline now reaches you as long as anyone who has it is online: the poster on any of their characters, or any guildmate running the addon. The poster's own characters answer first; others fill in only what's still missing, so it stays quiet.
- **Wanted posts get the 30-minute sync check** that craft orders and bank requests already have.

## v1.0.6 (2026-12-18)

- **Ask members to get the addon.** Officers can right-click an online member who doesn't run Forever Guild Workshop, or use the button on their details card, to open chat with a friendly whisper asking them to get it. Press Enter to send it.
- **Search by item name.** Searching the craft list now also finds recipes by the item they make.
- **Online only says what it hides.** When crafters are offline, the craft list tells you how many recipes it hid instead of showing nothing.
- **Search clears when you change tabs.**
- **Fixed a Lua error** that could appear while away or in combat.
- **Fixed menu errors.** Right-click menus and dropdowns are now drawn by the addon itself, so they no longer cause errors in the game's own menus afterwards.
- **Finished requests reach everyone.** When a bank request, craft order or wanted post is marked done, people who were offline at the time now catch up on it too.
- **Regular sync check.** About every 30 minutes, craft orders and bank requests are checked across the guild. If anyone's copy is out of step, everyone catches up.
- **/gw sync catches up everything:** recipes, orders, wanted, bank, notices, polls, profiles and alts.
- **Workshop versions fill in for new installs.** The roster no longer shows "old" for someone who just installed the addon. Each copy now re-sends its version every 15 minutes, and a version that hasn't arrived yet shows as "?".

## v1.0.5 (2026-12-17)

- **Stats page fits smaller windows.** On a short window the Stats cards no longer spill into each other. Each card keeps enough room for its rows, and the page scrolls with the mouse wheel when they don't all fit.

## v1.0.4 (2026-12-17)

- **WoW Forever only.** Forever Guild Workshop is now listed for WoW Forever alone, the game it's built for. Nothing changes in game.

## v1.0.3 (2026-12-16)

- **New icon.** Forever Guild Workshop has its own logo (an anvil, hammer and banner) in place of the blacksmithing icon: on the window, the minimap button, the setup window and the AddOns list. If you just updated, restart the game rather than /reload to see it.

## v1.0.2 (2026-12-16)

- **New name: Forever Guild Workshop.** There's another addon called Guild Workshop, so this one is renamed to keep the two apart. If you had the old Guild Workshop, keep it installed for your first login with this version: your data is copied over, the old one is turned off, and you're asked to reload. Then delete the old `GuildWorkshop` folder from AddOns. Key bindings need setting again. `/gw` still works, and `/fgw` is new.

- **Guild newsletter.** The News tab has a newsletter in place of Comings and goings (that moved to Stats). Officers and the guild master write it, and it reaches everyone running Guild Workshop. When it changes you get a popup, at login or straight away if you're online. Use the arrows to read older issues.
- **Officer chat history.** The Officers tab in Chat now loads the whole history the game keeps, so it's no longer blank until someone posts.
- **Orders.** The filters are now For me, Mine, All orders and a new Materials tab for requests for materials. Each one shows how many it holds.
- **Bank card.** The bank's officer tools, tax and requests sit on one small card that works with any bag addon (Bagnon and others). Drag it anywhere and it stays there. The × hides it until you next open the bank. Organize all is gone: Organize tab and Cleanup remain.
- **Bank prices.** The bank's List view shows each item's vendor and auction price, and you can sort by either by clicking the column headers. Auction prices come from your own TradeSkillMaster or Auctionator. The item card shows them too, along with the total for everything the bank holds.
- **UBRS key.** Attunements now track the Upper Blackrock Spire key (Seal of Ascension) next to Onyxia. Both icons show on member cards, Profile and the Attuned column: in color if a member has it, grey if not. Roster search finds "ubrs".
- **Window size.** Guild > Profile has a Window size setting (80% to 125%). It resizes every Guild Workshop window and popup at once.
