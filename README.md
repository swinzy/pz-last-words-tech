# LastWordsTech™

<p align="center">
  <a href="README.zh-CN.md">简体中文</a> ·
  <a href="README.uk.md">Українська</a>
</p>

<p align="center">
  <img src="preview.png" alt="LastWordsTech™" width="240">
</p>

<p align="center">
  <a href="https://steamcommunity.com/sharedfiles/filedetails/?id=3863370431"><img src="https://img.shields.io/badge/Steam_Workshop-Subscribe-2a475e?style=for-the-badge" alt="Steam Workshop: Subscribe"></a>
</p>

<h3 align="center">Survivors, we present: LastWordsTech™</h3>

## Retrieve up to 85% of your dead mate's knowledge and see why they died.

You are going to die. We checked. But why let a lifetime of carpentry go to waste just because you could not outrun a man with one leg? LastWordsTech™ is a lifetime subscription service: when your lifetime is over, you leave behind two fine documents. Just tell us your full name, home address, date of birth and social security number, enclose your original passport and driver's licence (guaranteed to be returned within 14 business days), and post us your credit card. That is it, you are subscribed for life, and we will handle the rest. No need to worry about renewals: you can never cancel!

## What you get

- **A death certificate.** States the cause of death, other findings, how long you lasted, how many zombies you took with you, your level in every skill, and how many of your recipes live on, in case anyone doubts it. Suitable for framing, or for settling arguments.
- **An autobiography.** You never wrote one? We did. Whoever reads it learns what you knew, page by page, including up to 85% of your recipes. Which ones? Surprise.
- **Generous knowledge transfer.** A reader can reach up to 85% of your experience in every skill. Strength and Fitness too. Yes, you can now get fit by reading.
- **No useless copies.** Already know more than the late author? You still learn a little something. A very little something.
- **Bookmarks.** Stop whenever you like and keep what you have learnt. Someone else can read the rest.

<p align="center">
  <img src="docs/images/death-certificate.png" alt="A death certificate" width="560">
</p>

## What you do not get

- **Your life back.** Please stop asking.
- **Your natural talent.** By default, only what you learnt after you were created counts. Starting skills and recipes from your occupation and traits are buried with you.
- **A second reading.** Every page works once. The book is gone after the last one. The paper was cheap.
- **A short read about a long life.** The more experienced the author, the thicker the book: 1 to 8 in-game hours.
- **Fireproof paper.** If you burn, so may your paperwork.
- **Literacy.** Illiterate customers may enjoy the cover.
- **A guess.** If we do not know what killed you, the certificate says so. We are a serious company.

## The small print

- For Build 42 (42.23.0 or newer). Single player and multiplayer.
- Multiplayer: the server and every player need the mod.
- Can be added to an existing save. Previous deaths are not covered.
- Sandbox options: the XP percentage (default 85, no upper limit, we do not judge), a reading time multiplier, whether only earned XP and recipes count (default yes), whether Strength and Fitness are included (default yes), and the percentage of your recipes that a book teaches, picked at random (default 85, 0 for none, 100 for all).
- In multiplayer, one sitting lasts 25 real minutes at most.
- Skills at level 10 cannot go higher. The game's weight rules for Fitness still apply.
- English and Simplified Chinese.
- If the customer gets up again, the documents remain in their pockets. Collection is at your own risk.
- The subscription process is a joke. Please do not send your documents, card or personal details to anyone, least of all us.

Rest in peace. We will handle the rest.\
*LastWordsTech™. You die. We write.*

It is a trade secret, but after careful consideration, we have decided to make this product open source. Get your very own LastWordsTech™ source code here: [github.com/swinzy/pz-last-words-tech](https://github.com/swinzy/pz-last-words-tech). Licence: [MIT](LICENSE), except for the pictures: [LICENSE-ARTWORK.md](LICENSE-ARTWORK.md). We have absolutely not been coerced by zombies.

The death certificate uses open source fonts, all under the [SIL Open Font License 1.1](https://openfontlicense.org): [UnifrakturMaguntia](http://unifraktur.sourceforge.net/maguntia.html) by j. 'mach' wust and Peter Wiegel for the heading, [Great Vibes](https://github.com/googlefonts/great-vibes) by Robert E. Leuschke for the handwriting, and [Fusion Pixel](https://github.com/TakWolf/fusion-pixel-font) by TakWolf for a remark in Chinese. Thank you!

---

## Development

- `lua tests/run.lua <game media folder>` runs the rules against a stubbed engine.
- The server writes one line per player death to its `LastWordsTech` log:
  `death user="..." name="..." cause=BLOOD_LOSS weapon=- findings=BITES:1,BLEEDING:2 hours=50 kills=7`
- The books' records are kept in the world's global mod data on the server. Items only hold an ID, so clients cannot change what a book is worth.

- [Steam Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=3863370431)
- Workshop ID: `3863370431`
- Mod ID: `LastWordsTech`
