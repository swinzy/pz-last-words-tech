# 遗言科技™ | LastWordsTech™

<p align="center">
  <a href="README.md">English</a> ·
  <a href="README.uk.md">Українська</a>
</p>

<p align="center">
  <img src="preview.png" alt="LastWordsTech™" width="240">
</p>

<p align="center">
  <a href="https://steamcommunity.com/sharedfiles/filedetails/?id=3863370431"><img src="https://img.shields.io/badge/Steam_%E5%88%9B%E6%84%8F%E5%B7%A5%E5%9D%8A-%E8%AE%A2%E9%98%85-2a475e?style=for-the-badge" alt="Steam 创意工坊: 订阅"></a>
</p>

<h3 align="center">各位幸存者，隆重推出：LastWordsTech™</h3>

## 继承已故队友最多 85% 的经验，并查明他们的死因。

您会死的，我们查过了。不过，总不能因为您没跑过一个只剩一条腿的人，就让您一辈子的木工手艺白白浪费吧？LastWordsTech™ 是一项终身订阅服务：等您终了此身，就会留下两份精美文件。您只需要告诉我们您的全名、家庭住址、出生日期和社安号，附上护照和驾照的原件（我们保证 14 个工作日内归还），再把您的信用卡寄给我们，即可终身订阅本服务，剩下的交给我们。无需担心续期，因为您永远无法取消订阅！

## 您将获得

- **死亡证明。** 写明死因、其他情况、您撑了多久、带走了多少丧尸，每项技能的等级，以及能传授多少个配方，专治各种不信。适合装裱，也适合用来结束争论。
- **自传。** 您没写过？我们写了。谁读了它，就能一页一页学会您会的东西，还有您最多 85% 的配方。具体是哪些？看缘分。
- **慷慨的知识传承。** 每项技能，读者最多能达到您经验的 85%。力量和体能也算。没错，现在看书也能健身了。
- **没有白读的书。** 已经比已故作者懂得还多？您仍然能学到一点点。真的只有一点点。
- **书签功能。** 随时可以停，学到的都归您。剩下的，别人可以接着读。

<p align="center">
  <img src="docs/images/death-certificate.png" alt="死亡证明" width="560">
</p>

## 您不会获得

- **第二条命。** 请不要再问了。
- **天赋异禀。** 默认只算后天学来的经验和配方，职业和特质自带的本事随您一起入土。
- **重读的机会。** 每一页只管用一次，读完最后一页，书就没了。纸比较便宜。
- **长寿之人的短篇。** 作者经验越多，书就越厚：要读 1 到 8 个游戏小时。
- **防火纸张。** 如果您是烧死的，文件可能也一样。
- **识字能力。** 目不识丁的客户，可以欣赏一下封面。
- **瞎猜。** 如果我们不知道您是怎么死的，证明上会如实写明。我们是一家严肃的公司。

## 小字条款

- 适用于 Build 42（42.23.0 或更新）。单人、多人都可以。
- 多人游戏：服务器和每个玩家都要装。
- 可以中途加进已有的存档。既往死亡，概不受理。
- 沙盒选项：经验百分比（默认 85，没有上限，我们不评价）、阅读时间倍率、是否只算后天的经验和配方（默认是）、是否包含体能（默认包含）、自传随机传授百分之几的配方（默认 85，0 为不教，100 为全部）。
- 多人游戏中，一次最多连续读现实 25 分钟。
- 已经 10 级的技能不会再涨。游戏对体能的体重限制照样有效。
- 支持英文和简体中文。
- 如果客户又站了起来，文件还在客户口袋里。领取风险自负。
- 以上订阅流程纯属玩笑。请不要真的把证件、信用卡或个人信息寄给任何人，尤其是我们。

安息吧，剩下的交给我们。\
*LastWordsTech™，您负责死，我们负责写。*

虽然是商业机密，不过经过我们的慎重考虑，我们决定开源本产品，你可以在这里拿到属于你的 LastWordsTech™ 源码：[github.com/swinzy/pz-last-words-tech](https://github.com/swinzy/pz-last-words-tech)。许可证：[MIT](LICENSE)，图片除外，见 [LICENSE-ARTWORK.md](LICENSE-ARTWORK.md)。我们绝对没有被僵尸胁迫。

死亡证明使用了几款开源字体：英文标题是 j. 'mach' wust 和 Peter Wiegel 设计的 [UnifrakturMaguntia](http://unifraktur.sourceforge.net/maguntia.html)，手写字是 Robert E. Leuschke 设计的 [Great Vibes](https://github.com/googlefonts/great-vibes)，一行中文评语用的是 TakWolf 的 [Fusion Pixel](https://github.com/TakWolf/fusion-pixel-font)。许可证都是 [SIL Open Font License 1.1](https://openfontlicense.org)。感谢各位作者！

---

## 开发

- `lua tests/run.lua <游戏 media 文件夹>`：在模拟的引擎上测试规则。
- 每有一名玩家死亡，服务器会在 `LastWordsTech` 日志里写一行：
  `death user="..." name="..." cause=BLOOD_LOSS weapon=- findings=BITES:1,BLEEDING:2 hours=50 kills=7`
- 自传的记录存在服务器的世界数据里，物品上只有编号，所以客户端改不了书的价值。

- [Steam 创意工坊](https://steamcommunity.com/sharedfiles/filedetails/?id=3863370431)
- 创意工坊 ID：`3863370431`
- 模组 ID：`LastWordsTech`
