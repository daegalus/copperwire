# CopperWire for developers

CopperWire exposes a subset of Auctionator's price API backed by AuctionMaster. It never writes to either addon's database.

If your addon supports CopperWire and Auctionator, list both in `## OptionalDeps` and check for the function you need at login. For example, this gets the unit price of Linen Cloth in copper.

```lua
local api = Auctionator and Auctionator.API and Auctionator.API.v1
local price = api and api.GetAuctionPriceByItemID and api.GetAuctionPriceByItemID("MyAddon", 2589)
```

When CopperWire provides the price API, `Auctionator.IsCopperWire == true`. Check for each function you intend to call before showing controls. For example, a shopping list export needs both `api.ConvertToSearchString` and `api.CreateShoppingList`. CopperWire leaves shopping, search and scanner methods undefined.

## What readers get

- The lowest known buyout in copper per unit. An unknown price returns `nil`. The bridge never substitutes a historical median, vendor value or zero. AuctionMaster controls pricing, region selection and data expiry.
- Prices update after a scan or search. Readers subscribed before the regional snapshot arrived get a refresh at login. Later subscribers can read the current price immediately. The realm database becomes available at `PLAYER_LOGIN`.
- A gear ID is retried as an item string so the game can supply its level. Uncached gear may be unknown until its item data loads. AuctionMaster groups random suffixes, so a recognized suffix gets a base price and fails the exact-match check. Battle pets need a species link.

The bridge targets the price interfaces in [Auctionator 360](https://www.curseforge.com/wow/addons/auctionator/files/10356071) and uses the public API in AuctionMaster v12.1.9. The client interface is `16001`.

| Function on `Auctionator.API.v1` | Result |
| --- | --- |
| `GetAuctionPriceByItemID(caller, id)`, `GetAuctionPriceByItemLink(caller, link)` | Copper per unit or `nil` |
| `GetAuctionAgeByItemID(caller, id)`, `GetAuctionAgeByItemLink(caller, link)` | Whole Auctionator scan days since observation or `nil` |
| `IsAuctionDataExactByItemID(caller, id)`, `IsAuctionDataExactByItemLink(caller, link)` | Whether the price matches the requested item |
| `RegisterForDBUpdate(caller, callback)` | Calls `callback()` on price updates |

Use the calling addon's name for `caller`. Item IDs are numbers. Links and item strings are passed through to AuctionMaster.

For direct database readers, `Auctionator.Database` supports `GetPrice`, `GetFirstPrice`, `GetPriceAge` and `GetPriceHistory`. Both `Auctionator.Database.db["2589"]` and `AUCTIONATOR_PRICE_DATABASE[Auctionator.State.CurrentRealm]["2589"]` return a fresh snapshot with `.m` and the daily `.h`, `.l`, `.a` tables. Only the latest observation is available. If its timestamp is missing, the daily tables are empty. The bridge keeps no price database on disk and cannot enumerate items with `pairs()` or `rawget()`.

## Load checks

CopperWire loads after AuctionMaster. An enabled Auctionator takes precedence through `## OptionalDeps`. By default CopperWire leaves all load checks alone. With `/copperwire compat on` and a reload, `C_AddOns.IsAddOnLoaded` returns CopperWire's load state for `"Auctionator"` regardless of case. It passes all other queries through unchanged. CopperWire never creates or replaces the legacy global `IsAddOnLoaded`.

The client still knows the addon as `CopperWire`. It cannot satisfy [required TOC dependencies](https://warcraft.wiki.gg/wiki/TOC_format#Dependencies) on Auctionator, generate an `ADDON_LOADED` event for Auctionator or affect functions cached before the bridge loaded. Addon existence checks and metadata stay unchanged.

## Test and package

Run `make test` with Lua on the path. To exercise a trusted local installation of AuctionMaster and its EU data with simulated scans, run the following from the repository root.

```sh
lua tests/installed.lua "/path/to/World of Warcraft/_forever_/Interface/AddOns"
```

The integration test uses an in-memory account and skips the game's saved files. Run `make package` to test and build the installable ZIP.

The [CurseForge logo](artwork/CopperWire.png) is a 512 × 512 PNG. The addon includes a 128 × 128 TGA for the in-game AddOns list. Both are ready to use. To regenerate them from the [original artwork](artwork/CopperWire-master.png), run `make icons` with FFmpeg installed.

## Publishing to GitHub and CurseForge

[The release workflow](.github/workflows/release.yml) runs when a new tag is pushed to GitHub. Tag the commit containing the code you want to ship. For example, to publish `v1.0.1` from the current commit, use the following commands.

```sh
git tag -a v1.0.1 -m "v1.0.1"
git push origin v1.0.1
```

The GitHub release title and CurseForge display name both use the tag exactly as written, such as `v1.0.1`. The ZIP filenames keep the addon name.

The workflow stamps the tag into the runner's copy of the TOC, runs the Lua 5.1 tests, verifies the ZIP and publishes a GitHub Release for that same tag. The release includes generated notes and the installable `CopperWire.zip` with its license and artwork credit. A branch push, moved tag or deleted tag does not publish a release.

After GitHub publishes the release, [Publish to CurseForge](.github/workflows/curseforge.yml) downloads that asset, verifies its SHA-256 digest and TOC version, and sends the same ZIP to the [CurseForge Upload API](https://support.curseforge.com/support/solutions/articles/9000197321-curseforge-upload-api). It looks up the WoW Forever version from the TOC and marks AuctionMaster as required and AuctionMaster: Data as optional. Tags containing `alpha` use the alpha channel. Tags containing `beta` or `-rc` use beta. Other tags publish as releases.

The workflow uses the GitHub Actions variable `CURSEFORGE_PROJECT_ID` and secret `CURSEFORGE_API_TOKEN`. Removing the variable disables automatic CurseForge uploads. Leave the CurseForge packaging webhook disabled to avoid a second submission. Direct uploads use the existing ZIP, so no `.pkgmeta` is needed.

### Submitting an existing release

Check the CurseForge dashboard for the file, including pending submissions. If it's missing, open **Actions → Publish to CurseForge → Run workflow** on `main`, enter the existing GitHub tag, and optionally supply player-facing release notes. The workflow leaves the GitHub release and tag unchanged. Check the run summary for the returned file ID. CurseForge reviews submissions separately.

If a request times out, check the dashboard again before retrying. The server may have received the file.

The [CurseForge project description](CURSEFORGE.md) is maintained separately from file release notes.
