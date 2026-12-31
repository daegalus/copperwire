**Get AuctionMaster prices in your WoW Forever addons without installing Auctionator.**

Your crafting guide needs a price for Linen Cloth. Your fishing journal wants to know what today's catch is worth. If they ask Auctionator for those prices, CopperWire answers with data from AuctionMaster.

## How it works

CopperWire shares the lowest buyout per item for your auction house. Prices update as you scan or search in AuctionMaster. If you also use **AuctionMaster: Data**, you can see prices before your first scan.

**The freshest price wins, even when it's higher.** If the Data addon saw an item at 20 copper this morning and you just scanned it at 25 copper, your other addons get 25 copper. Downloading an older snapshot later won't replace your newer scan.

## Getting started

1. Install and enable [AuctionMaster](https://www.curseforge.com/wow/addons/auctionmaster) and **CopperWire**.
2. Optionally install [AuctionMaster: Data](https://www.curseforge.com/wow/addons/auctionmasterdata) and keep it updated through your addon manager.
3. Leave Auctionator disabled. Choose **AuctionMaster** in addons that support it directly, such as **ForeverRecipes**. In other addons, choose **Auctionator** as the price source.

That's it. CopperWire runs in the background. You keep using AuctionMaster to scan, buy and sell.

## Check a price in chat

Type `/copperwire 2589` to check Linen Cloth, or type `/copperwire` followed by a space and Shift-click an item. CopperWire shows the unit price and when it was seen, if available.

If you see “no known buyout,” search for the item in AuctionMaster or run a scan. A newer full scan with no listings clears the old price.

## Optional price history

Update **AuctionMaster: Data**, type `/copperwire history on`, then `/reload`. This expands item search and shares up to 30 days of regional history with compatible addons. Earlier points show the median of each day's hourly lowest buyouts. The latest point shows the actual buyout. CopperWire hides history when the current price or its timestamp is missing.

Use `/copperwire history` to check the setting or `/copperwire history off` and `/reload` to turn it off.

In **Crafter's Journal**, choose **Auctionator** under **Options → General → Scan mode** to use these charts in Investments. Run a full scan from AuctionMaster. Crafter's Journal can follow it even though its own Scan button is unavailable in that mode. To use its Scan button and its own 21-day history, select **Crafter's Journal** instead. Neither mode needs the compatibility setting.

## Compatibility

Price lookups have been tested offline with **ForeverFishing**, **ForeverProfessions**, **OneForAll** and **Polestar**. All four worked with the default settings.

If CopperWire shows a price but another addon insists Auctionator isn't loaded, try `/copperwire compat on` followed by `/reload`. This optional setting changes a shared WoW function. Leave it off unless needed. To undo it, use `/copperwire compat off` and `/reload`.

CopperWire shares prices only. “Send to Auctionator” buttons in other addons can't save a shopping list in AuctionMaster, even if they report success. In **Cheap Upgrades**, use `/cu source self` to select its built-in scanner.

Addons that require Auctionator itself still need it installed. If you enable Auctionator, CopperWire steps aside.
