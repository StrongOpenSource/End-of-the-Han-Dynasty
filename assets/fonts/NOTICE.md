# 字体说明

`HanmoHand.ttf` 是 **CEF Fonts CJK**（快去写作业 CJK）的字符子集，仅保留游戏文案实际用到的字符，
并按照 SIL Open Font License 1.1 对修改版的要求更名为 “Hanmo Hand”。

- 原字体：CEF Fonts CJK Regular 2.28
- 作者：PartyB0ssishere
- 来源：<https://github.com/Partyb0ssishere/cef-fonts-cjk>
- 许可证：SIL Open Font License 1.1（全文见同目录 `CEF-Fonts-CJK-LICENSE.txt`）
- 修改内容：使用 `tools/gen_assets.py` 按游戏文案裁剪字符并重命名字体名称，未改动字形轮廓。

重新生成子集前，请将原字体 `CEFFontsCJK-Regular.ttf` 放到 `tools/font_sources/`（该目录已被 git 忽略），
或设置环境变量 `CEF_FONT_SRC` 指向原字体文件，然后运行 `python tools/gen_assets.py`。
