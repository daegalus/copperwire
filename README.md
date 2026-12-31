# <img src="artwork/CopperWire.png" width="48" height="48" alt=""> CopperWire

**Use AuctionMaster prices in WoW Forever addons that expect Auctionator.**

Keep scanning, buying and selling with AuctionMaster. CopperWire shares its prices with your other addons, so you can check crafting costs or the value of your catch without installing Auctionator.

## Get started

1. Install [AuctionMaster](https://www.curseforge.com/wow/addons/auctionmaster). For prices before your first scan, install [AuctionMaster: Data](https://www.curseforge.com/wow/addons/auctionmasterdata) too.
2. Download **CopperWire.zip** from [GitHub Releases](https://github.com/daegalus/copperwire/releases). Choose the file under **Assets**. The source archives are for developers.
3. Extract the ZIP into `World of Warcraft/_forever_/Interface/AddOns/`. You should see `AddOns/CopperWire/CopperWire.toc`.
4. Enable **CopperWire** and **AuctionMaster** in the AddOns list. Leave Auctionator disabled. If you enable it, CopperWire steps aside.

If another addon supports AuctionMaster directly, choose **AuctionMaster**. Otherwise choose **Auctionator** as its price source. Keep using AuctionMaster for scans, shopping and sales.

## Check a price

Type `/copperwire 2589` in chat to check Linen Cloth. For any other item, type `/copperwire`, add a space, then Shift-click the item. You'll see the lowest buyout for **one item** and when the price was seen, if known.

**The newest observation wins.** If the Data addon saw Linen Cloth at 20 copper at 09:00 and your scan found it at 25 copper at 09:15, your addons get 25 copper. Installing an older snapshot later won't overwrite a newer scan.

## Optional price history and item search

Install or update **AuctionMaster: Data**, type `/copperwire history on`, then `/reload`. Addons can now find items from your scans and the regional price history. To check the setting, type `/copperwire history`. To switch it off, use `/copperwire history off` and `/reload`.

Charts can show up to 30 days of regional data. Each earlier point is the median of that day's hourly lowest buyouts. The latest point is the actual buyout. Missing days stay blank. If the item has no dated buyout, CopperWire hides the chart so an old price can't take its place.

### Crafter's Journal

Open `/cj` and go to **Options → General → Scan mode**.

- **Auctionator** uses CopperWire prices in Investments. Enable history above for charts and more items in the search box. Start a **full scan in AuctionMaster**. Crafter's Journal can follow it even though its own Scan button is unavailable in this mode. Its spike filter may flag a sudden price rise and show an earlier price.
- **Crafter's Journal** enables its own Scan button and uses its own 21-day scan history. It can also follow AuctionMaster full scans.

Neither mode needs `/copperwire compat on`. In **ForeverRecipes**, select **AuctionMaster** in the Auction House options for the most precise price ages.

## Missing prices?

- **CopperWire says “no known buyout.”** Search for the item in AuctionMaster or run a scan. If you rely on AuctionMaster: Data, update it in your addon manager. A newer full scan with no listings clears the older price.
- **CopperWire shows a price but another addon doesn't.** Try `/copperwire compat on`, then `/reload`. This helps addons that check whether Auctionator is loaded. It changes a shared WoW function, so leave it off unless needed. Check the setting with `/copperwire compat` or switch it off with `/copperwire compat off` and `/reload`.
- **WoW says Auctionator is a required dependency.** That addon needs Auctionator itself.

## Compatibility

Price lookups worked in offline checks with **ForeverFishing**, **ForeverProfessions**, **OneForAll** and **Polestar** using the default settings.

CopperWire shares prices only. “Send to Auctionator” buttons in other addons can't save a shopping list in AuctionMaster, even if they report success. In **Cheap Upgrades**, use `/cu source self` to select its built-in scanner.

[Report a problem](https://github.com/daegalus/copperwire/issues) · [Developer guide](DEVELOPMENT.md)

## License

The [Blue Oak Model License 1.0.0](LICENSE) covers the code. The artwork and documentation use CC BY-SA 4.0, and the repository configuration uses 0BSD. See [license details and credits](NOTICE.md).
