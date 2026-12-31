# CopperWire releases

## v1.1.0

- Added optional price history and item search. Update **AuctionMaster: Data**, type `/copperwire history on`, then `/reload`. Earlier days show the median of hourly lowest buyouts. Current prices still use the newest listing data.
- In **Crafter's Journal**, choose **Auctionator** scan mode for Investments charts and run full scans from **AuctionMaster**. Choose **Crafter's Journal** mode to use its own Scan button and history.
- Improved item matching for equipment and battle pets, price history dates, and price refreshes at login.
- Compatibility mode now handles mixed-case addon names. It only redirects the modern `C_AddOns.IsAddOnLoaded` check. Addons that rely on the legacy global may stop detecting CopperWire.
- Addon authors can check `Auctionator.IsCopperWire` to identify the price bridge.
