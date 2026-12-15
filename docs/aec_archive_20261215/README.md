# AEC 实验记录与证据归档 · 2026-12-15

本分支以 Test3 冻结提交 `d35d50c5cd9999f099bf3e98422709e92c0bf458` 为基线，保留当时的源码、实验记录及已入库的证据。归档不改变验收结论。Test3 限定体验通过，正式 Gate 和历史异常仍按原记录保留。

## 查阅入口

- [Test3 实验记录](../stage7_5/test3_apple_vp_clean/README.md)
- [测试中断与未完成项](../stage7_5/test3_apple_vp_clean/T3_6_T3_5_partial_run_handoff_2026-12-13.md)
- [B1 传输停止复核](../stage7_5/test3_apple_vp_clean/T3_6_T3_5_B1_transport_stop_review_2026-12-13.md)
- [版本化文件索引](tracked.tsv) 列出 190 份 Markdown 及 73 个相关工具源码文件的 Git 对象标识。
- [实验分组](groups.csv) 汇总 438 组本地历史实验，包括 Test3、ACE3 与配套研究包。文件类型根据扩展名划分，仅供定位。
- [证据索引](evidence.csv) 列出 18,826 个音频、分析及记录文件的类型、字节数和 SHA-256。索引排除了虚拟环境和依赖包中的同类文件。

## 原始资料与恢复

外接 SSD 的 `Aftelle-Archive/historical-experiments/aec-20261215-131bd51` 目录保存 experiments.tar 与 local.json。此次 Git 增量只包含文档、脱敏索引和指纹，没有新增原始人声、个人诊断或密钥。恢复本地原始资料需要 SSD。

在归档目录用本分支的 SHA256SUMS 执行 `shasum -a 256 -c /path/to/SHA256SUMS`。通过后将 tar 解到新的空目录，保留 .build 层级。旧实验包含符号链接和环境路径，提取后先检查目标，再决定是否使用。未验证旧工具在新路径下可直接运行。

local.json 的顶层键按字典序从 1 编为 G 号，各组所有路径按字典序从 1 编为 F 号，包含目录和链接。各文件的末项为内容摘要或链接目标。组摘要使用 Python 的 json.dumps(group, sort_keys=True) 经 UTF-8 编码后计算。封存时对 111,513 个条目逐个核对类型、权限位、文件内容或链接目标，未发现缺失或不符。

主工作目录当时停在 131bd51。未包含其他工作树未提交的更改，亦未迁移当前链路、真人专项保留组和带嵌套版本库的实验组。
