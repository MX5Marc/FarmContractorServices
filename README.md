# Farm Contractor Services 3.0.2.1

[Illustrated player guide](docs/Farm-Contractor-Services-Player-Guide.pdf) · [Derwen Modding downloads](https://github.com/MX5Marc/Derwen-Modding-Downloads/releases)

**Farming Simulator 25 · PC · Single-player**

Book a crew today or plan fieldwork up to seven days ahead. Two crews can work at the same time. Choose the machinery and the timing for cultivation, ploughing, sowing, spreading, harvesting or grass work.

### Book from the map

Select an eligible field on the map and choose **Hire contractor**. In the Contractor Office, choose **Book a field**, review the equipment and appointment, then check the quote before confirming. Reopen the map action to manage a booking or a working crew.

### Prepare the arrival point

Leave clear access and room for turning. To set a custom arrival point, stand in an open spot and press **Right Shift + Right Ctrl + H**. Use the map to book the job.

### Link grass jobs

You can link mowing, windrowing and square baling. **Baling is experimental.** Leave space at the headlands and collect the finished bales yourself.

### Check the bill

Pay directly or use **Realistic Farm Administration** for service invoices. Seed, fertiliser and lime are charged as they are used. Allow for fuel and DEF where the quote lists them separately.

### Changes in 3.0.2.1

Updated the mod icon and clarified booking, billing and the limits of experimental baling. Existing prices and appointment rules are unchanged.

### Install

Download **`FS25_DM_FarmContractorServices.zip`** from **Assets**. Keep it zipped in `Documents/My Games/FarmingSimulator2025/mods`. Select **Farm Contractor Services** when you load your save.

The illustrated **`Farm-Contractor-Services-Player-Guide.pdf`** is a separate download. Only the mod ZIP goes in the mods folder.

*Derwen Modding*

## Packaging

From the repository root, run `git archive --format=zip -o ../FS25_DM_FarmContractorServices.zip HEAD`. The archive contains the game files with `modDesc.xml` at the root. Upload the PDF separately.

The 3.0.2.1 package passed 13 of 14 GIANTS Test Runner 0.9.24 groups with zero package warnings. PublicLuaCheck flagged 77 protected calls. These remain in place to handle failures, including errors from optional integrations. The checks included GIANTS Editor 10.0.14. Gameplay testing remains separate.
