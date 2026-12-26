# CTranslate2-LF 可用大模型（ModelScope PassByYou888）

> 仓库：https://github.com/PassByYou888/CTranslate2-LF ｜ 更新：2026-12-26 ｜ 适用模型：12 个
>
> 本文件由 Z 系通用大模型库存档同一数据源（zmodels.json）生成。网站存档：https://zpascal.net/models.html ｜ ModelScope 总档案：https://www.modelscope.cn/datasets/PassByYou888/z-model-library-archive

## 怎么用这份清单

- 本项目需要的大模型全部由 PassByYou888 托管在 ModelScope；下面逐个写明「在本项目中的作用」「原始发源地（上游）」「许可」与「下载命令」。
- 每个模型仓根目录的 ARCHIVE.md 是同一份单模型存档；总档案数据集为 PassByYou888/z-model-library-archive。
- 模型是可选后端 / 候选能力，本项目代码不强制绑定某一个模型；默认与候选口径见各条作用说明。

## 模型快速索引

- `nllb-200-distilled-600m-ct2-int8` — 机器翻译（617.4 MiB）
- `m2m100-418m-ct2-int8` — 机器翻译（471.4 MiB）
- `m2m100-1.2b-ct2-int8` — 机器翻译（1.17 GiB）
- `opus-mt-ja-zh-ct2-int8` — 机器翻译（79.7 MiB）
- `opus-mt-zh-ja-ct2` — 机器翻译（404.0 MiB）
- `opus-mt-zh-de-ct2` — 机器翻译（152.4 MiB）
- `opus-mt-de-zh-ct2` — 机器翻译（149.1 MiB）
- `opus-mt-zh-vi-ct2-int8` — 机器翻译（80.0 MiB）
- `opus-mt-zh-it-ct2-int8` — 机器翻译（80.1 MiB）
- `opus-mt-zh-nl-ct2-int8` — 机器翻译（80.0 MiB）
- `opus-mt-zh-uk-ct2-int8` — 机器翻译（64.8 MiB）
- `opus-mt-tc-bible-big-zhx-multi5-ct2-int8` — 机器翻译（235.4 MiB）

## 模型清单与在本项目中的作用

### 1. NLLB-200-distilled-600M CT2 int8（Z 系多语种翻译模型）

- ModelScope 仓库：[PassByYou888/nllb-200-distilled-600m-ct2-int8](https://www.modelscope.cn/models/PassByYou888/nllb-200-distilled-600m-ct2-int8)
- 在本项目的作用：200 语种机器翻译（中文 ↔ 日/韩/法/德/西/俄/阿等），仅非商用
- 模型作用（通用）：200 语种机器翻译模型 NLLB-200 distilled 600M 的 CTranslate2 int8 版本，覆盖中文↔日/韩/法/德/西/俄/阿等语种；与 CTranslate2-LF 现有 OPUS-MT 英中/中英双向模型互补。
- 任务类型 / 批次：机器翻译（Machine Translation） · 第 1 批 · 7 个文件 · 617.4 MiB
- 原始发源地（上游）：nllb-200-distilled-600M (CTranslate2 int8) — https://huggingface.co/JustFrederik/nllb-200-distilled-600M-ct2-int8
- 许可：CC-BY-NC-4.0（仅限非商业使用）（仅限非商业/研究用途）
- 下载：`modelscope download --model PassByYou888/nllb-200-distilled-600m-ct2-int8 --local_dir ./models/nllb-200-distilled-600m-ct2-int8`
- 单模型存档：https://www.modelscope.cn/models/PassByYou888/nllb-200-distilled-600m-ct2-int8 ｜ 模型仓 ARCHIVE.md ｜ 总档案 models/nllb-200-distilled-600m-ct2-int8.md

### 2. M2M100-418M CT2 int8 多语翻译

- ModelScope 仓库：[PassByYou888/m2m100-418m-ct2-int8](https://www.modelscope.cn/models/PassByYou888/m2m100-418m-ct2-int8)
- 在本项目的作用：100 语种通用翻译模型（中↔日/韩/俄/法/西/阿等，速度档）
- 模型作用（通用）：Meta M2M100-418M 的 CTranslate2 int8 版本（约 471 MiB，速度优先档）：支持 100 种语言间直接翻译，补 CTranslate2-LF 现有 OPUS-MT 只有英↔中方向的空白（中↔日 / 韩 / 法 / 德 / 俄 / 西 / 阿等）。
- 任务类型 / 批次：机器翻译（Machine Translation） · 第 4 批 · 4 个文件 · 471.4 MiB
- 原始发源地（上游）：JustFrederik/m2m_100_418m_ct2_int8（基座 facebook/m2m100_418M） — https://huggingface.co/JustFrederik/m2m_100_418m_ct2_int8
- 许可：MIT（可商用）
- 下载：`modelscope download --model PassByYou888/m2m100-418m-ct2-int8 --local_dir ./models/m2m100-418m-ct2-int8`
- 单模型存档：https://www.modelscope.cn/models/PassByYou888/m2m100-418m-ct2-int8 ｜ 模型仓 ARCHIVE.md ｜ 总档案 models/m2m100-418m-ct2-int8.md

### 3. M2M100-1.2B CT2 int8 多语翻译

- ModelScope 仓库：[PassByYou888/m2m100-1.2b-ct2-int8](https://www.modelscope.cn/models/PassByYou888/m2m100-1.2b-ct2-int8)
- 在本项目的作用：100 语种通用翻译模型（中↔日/韩/俄/法/西/阿等，质量档）
- 模型作用（通用）：Meta M2M100-1.2B 的 CTranslate2 int8 版本（约 1.17 GiB，质量优先档）：100 语种互译，与 418M 档互补。上游取 ModelScope 社区镜像 xuzhiguo/m2m100-1.2B-ct2-int8（自述与 jncraton 转换仓文件一致、未改动）。
- 任务类型 / 批次：机器翻译（Machine Translation） · 第 4 批 · 5 个文件 · 1.17 GiB
- 原始发源地（上游）：xuzhiguo/m2m100-1.2B-ct2-int8（ModelScope 社区镜像，文件同 jncraton/m2m100_1.2B-ct2-int8@e50078d；基座 facebook/m2m100_1.2B） — https://www.modelscope.cn/models/xuzhiguo/m2m100-1.2B-ct2-int8
- 许可：MIT（ModelScope 镜像 xuzhiguo 仓声明 MIT License）（可商用）
- 许可注意：上游说明：原定上游 JustFrederik/m2m_100_1.2b_ct2_int8 的 model.bin 直传 ModelScope LFS 两次在约 43 分钟被服务端断开（单连接超时），故改用 ModelScope 已有同格式镜像 xuzhiguo/m2m100-1.2B-ct2-int8（声明 MIT License；其自述文件与 HF jncraton/m2m100_1.2B-ct2-int8@e50078d 逐字节一致）。与 418M 档的差异：词表文件为 shared_vocabulary.json（非 .txt）、分词模型命名为 sentencepiece.bpe.model（内容与 418M 的 spm.128k.model 相同）。
- 下载：`modelscope download --model PassByYou888/m2m100-1.2b-ct2-int8 --local_dir ./models/m2m100-1.2b-ct2-int8`
- 单模型存档：https://www.modelscope.cn/models/PassByYou888/m2m100-1.2b-ct2-int8 ｜ 模型仓 ARCHIVE.md ｜ 总档案 models/m2m100-1.2b-ct2-int8.md

### 4. OPUS-MT ja→zh CT2 int8 日译中

- ModelScope 仓库：[PassByYou888/opus-mt-ja-zh-ct2-int8](https://www.modelscope.cn/models/PassByYou888/opus-mt-ja-zh-ct2-int8)
- 在本项目的作用：ja→zh 轻量翻译方向（来源待复核，建议先非商用验证）
- 模型作用（通用）：OPUS-MT 日→中方向（约 80 MiB）的 CTranslate2 int8 转换，补 CTranslate2-LF 现有 en↔zh 之外的日译中方向。⚠ 转换仓声明 MIT 但上游源仓在镜像站 404，来源与许可待人工复核后再用于商用。
- 任务类型 / 批次：机器翻译（Machine Translation） · 第 4 批 · 5 个文件 · 79.7 MiB
- 原始发源地（上游）：guxiangzhuier/opus-mt-ja-zh-ct2-int8（社区转换；上游原仓 Helsinki-NLP/opus-mt-ja-zh 在镜像站已不可达） — https://huggingface.co/guxiangzhuier/opus-mt-ja-zh-ct2-int8
- 许可：MIT（转换仓声明；上游源仓不可达，许可待复核）（可商用）
- 许可注意：⚠ 来源与许可待复核：转换仓 guxiangzhuier/opus-mt-ja-zh-ct2-int8 声明 MIT，但其上游 Helsinki-NLP/opus-mt-ja-zh 在镜像站返回 404，无法独立核对基座许可。建议仅先用于非商用验证；商用请改用 M2M100（MIT）覆盖 ja→zh，或自行核对上游许可。
- 下载：`modelscope download --model PassByYou888/opus-mt-ja-zh-ct2-int8 --local_dir ./models/opus-mt-ja-zh-ct2-int8`
- 单模型存档：https://www.modelscope.cn/models/PassByYou888/opus-mt-ja-zh-ct2-int8 ｜ 模型仓 ARCHIVE.md ｜ 总档案 models/opus-mt-ja-zh-ct2-int8.md

### 5. OPUS-MT tc-big zh→ja CT2 fp16 中译日

- ModelScope 仓库：[PassByYou888/opus-mt-zh-ja-ct2](https://www.modelscope.cn/models/PassByYou888/opus-mt-zh-ja-ct2)
- 在本项目的作用：zh→ja 高质量中译日方向（CC-BY-4.0，需署名）
- 模型作用（通用）：Helsinki-NLP OPUS-MT tc-big 中→日翻译模型的 CTranslate2 float16 版本（约 404 MiB）：多语种扩展大版，中文段落译文明显优于 tacl 小模型；CC-BY-4.0 可商用需署名。
- 任务类型 / 批次：机器翻译（Machine Translation） · 第 4 批 · 7 个文件 · 404.0 MiB
- 原始发源地（上游）：ooeoeo/opus-mt-tc-big-zh-ja-ct2-float16（基座 Helsinki-NLP/opus-mt-tc-big-zh-ja） — https://huggingface.co/ooeoeo/opus-mt-tc-big-zh-ja-ct2-float16
- 许可：CC-BY-4.0（基座 Helsinki-NLP/opus-mt-tc-big-zh-ja 为 CC-BY-4.0；转换仓标 apache-2.0，本仓以基座许可为准）（可商用）
- 许可注意：本仓按基座 Helsinki-NLP/opus-mt-tc-big-zh-ja 的 CC-BY-4.0 授权标注（转换仓 ooeoeo 自标 apache-2.0，以基座为准）。可商用，但再分发 / 对外服务须署名 Helsinki-NLP / OPUS-MT 并附许可链接。
- 下载：`modelscope download --model PassByYou888/opus-mt-zh-ja-ct2 --local_dir ./models/opus-mt-zh-ja-ct2`
- 单模型存档：https://www.modelscope.cn/models/PassByYou888/opus-mt-zh-ja-ct2 ｜ 模型仓 ARCHIVE.md ｜ 总档案 models/opus-mt-zh-ja-ct2.md

### 6. OPUS-MT zh→de CT2 fp16 中译德

- ModelScope 仓库：[PassByYou888/opus-mt-zh-de-ct2](https://www.modelscope.cn/models/PassByYou888/opus-mt-zh-de-ct2)
- 在本项目的作用：zh→de 中译德方向
- 模型作用（通用）：Helsinki-NLP OPUS-MT 中→德翻译模型的 CTranslate2 float16 版本（约 152 MiB），补 CTranslate2-LF 中→德方向。
- 任务类型 / 批次：机器翻译（Machine Translation） · 第 4 批 · 7 个文件 · 152.4 MiB
- 原始发源地（上游）：ooeoeo/opus-mt-zh-de-ct2-float16（基座 Helsinki-NLP/opus-mt-zh-de） — https://huggingface.co/ooeoeo/opus-mt-zh-de-ct2-float16
- 许可：Apache-2.0（基座 Helsinki-NLP/opus-mt-zh-de 为 Apache-2.0）（可商用）
- 下载：`modelscope download --model PassByYou888/opus-mt-zh-de-ct2 --local_dir ./models/opus-mt-zh-de-ct2`
- 单模型存档：https://www.modelscope.cn/models/PassByYou888/opus-mt-zh-de-ct2 ｜ 模型仓 ARCHIVE.md ｜ 总档案 models/opus-mt-zh-de-ct2.md

### 7. OPUS-MT de→zh CT2 fp16 德译中

- ModelScope 仓库：[PassByYou888/opus-mt-de-zh-ct2](https://www.modelscope.cn/models/PassByYou888/opus-mt-de-zh-ct2)
- 在本项目的作用：de→zh 德译中方向
- 模型作用（通用）：Helsinki-NLP OPUS-MT 德→中翻译模型的 CTranslate2 float16 版本（约 149 MiB），补 CTranslate2-LF 德译中方向。
- 任务类型 / 批次：机器翻译（Machine Translation） · 第 4 批 · 7 个文件 · 149.1 MiB
- 原始发源地（上游）：ooeoeo/opus-mt-de-ZH-ct2-float16（基座 Helsinki-NLP/opus-mt-de-ZH） — https://huggingface.co/ooeoeo/opus-mt-de-ZH-ct2-float16
- 许可：Apache-2.0（基座 Helsinki-NLP/opus-mt-de-ZH 为 Apache-2.0）（可商用）
- 下载：`modelscope download --model PassByYou888/opus-mt-de-zh-ct2 --local_dir ./models/opus-mt-de-zh-ct2`
- 单模型存档：https://www.modelscope.cn/models/PassByYou888/opus-mt-de-zh-ct2 ｜ 模型仓 ARCHIVE.md ｜ 总档案 models/opus-mt-de-zh-ct2.md

### 8. OPUS-MT 中→越 CT2 int8（越南语）

- ModelScope 仓库：[PassByYou888/opus-mt-zh-vi-ct2-int8](https://www.modelscope.cn/models/PassByYou888/opus-mt-zh-vi-ct2-int8)
- 在本项目的作用：中→越翻译方向（离线 CTranslate2）
- 模型作用（通用）：Helsinki-NLP OPUS-MT 中→越翻译模型的 CTranslate2 int8 版本（基座 Helsinki-NLP/opus-mt-zh-vi），补 CTranslate2-LF 中文到越南语的离线翻译方向。
- 任务类型 / 批次：机器翻译（Machine Translation） · 第 5 批 · 7 个文件 · 80.0 MiB
- 原始发源地（上游）：Helsinki-NLP/opus-mt-zh-vi（Helsinki-NLP 原版；由本流程用 CTranslate2 4.9.5 本地转换为 int8） — https://huggingface.co/Helsinki-NLP/opus-mt-zh-vi
- 许可：Apache-2.0（本仓为上游原版权重的本地 CTranslate2 int8 转换版；上游模型卡标注 Apache-2.0。）（可商用）
- 许可注意：本仓为上游原版权重的本地 CTranslate2 int8 转换版；上游模型卡标注 Apache-2.0。
- 下载：`modelscope download --model PassByYou888/opus-mt-zh-vi-ct2-int8 --local_dir ./models/opus-mt-zh-vi-ct2-int8`
- 单模型存档：https://www.modelscope.cn/models/PassByYou888/opus-mt-zh-vi-ct2-int8 ｜ 模型仓 ARCHIVE.md ｜ 总档案 models/opus-mt-zh-vi-ct2-int8.md

### 9. OPUS-MT 中→意 CT2 int8（意大利语）

- ModelScope 仓库：[PassByYou888/opus-mt-zh-it-ct2-int8](https://www.modelscope.cn/models/PassByYou888/opus-mt-zh-it-ct2-int8)
- 在本项目的作用：中→意翻译方向（离线 CTranslate2）
- 模型作用（通用）：Helsinki-NLP OPUS-MT 中→意翻译模型的 CTranslate2 int8 版本（基座 Helsinki-NLP/opus-mt-zh-it），补 CTranslate2-LF 中文到意大利语的离线翻译方向。
- 任务类型 / 批次：机器翻译（Machine Translation） · 第 5 批 · 7 个文件 · 80.1 MiB
- 原始发源地（上游）：Helsinki-NLP/opus-mt-zh-it（Helsinki-NLP 原版；由本流程用 CTranslate2 4.9.5 本地转换为 int8） — https://huggingface.co/Helsinki-NLP/opus-mt-zh-it
- 许可：Apache-2.0（本仓为上游原版权重的本地 CTranslate2 int8 转换版；上游模型卡标注 Apache-2.0。）（可商用）
- 许可注意：本仓为上游原版权重的本地 CTranslate2 int8 转换版；上游模型卡标注 Apache-2.0。
- 下载：`modelscope download --model PassByYou888/opus-mt-zh-it-ct2-int8 --local_dir ./models/opus-mt-zh-it-ct2-int8`
- 单模型存档：https://www.modelscope.cn/models/PassByYou888/opus-mt-zh-it-ct2-int8 ｜ 模型仓 ARCHIVE.md ｜ 总档案 models/opus-mt-zh-it-ct2-int8.md

### 10. OPUS-MT 中→荷 CT2 int8（荷兰语）

- ModelScope 仓库：[PassByYou888/opus-mt-zh-nl-ct2-int8](https://www.modelscope.cn/models/PassByYou888/opus-mt-zh-nl-ct2-int8)
- 在本项目的作用：中→荷翻译方向（离线 CTranslate2）
- 模型作用（通用）：Helsinki-NLP OPUS-MT 中→荷翻译模型的 CTranslate2 int8 版本（基座 Helsinki-NLP/opus-mt-zh-nl），补 CTranslate2-LF 中文到荷兰语的离线翻译方向。
- 任务类型 / 批次：机器翻译（Machine Translation） · 第 5 批 · 7 个文件 · 80.0 MiB
- 原始发源地（上游）：Helsinki-NLP/opus-mt-zh-nl（Helsinki-NLP 原版；由本流程用 CTranslate2 4.9.5 本地转换为 int8） — https://huggingface.co/Helsinki-NLP/opus-mt-zh-nl
- 许可：Apache-2.0（本仓为上游原版权重的本地 CTranslate2 int8 转换版；上游模型卡标注 Apache-2.0。）（可商用）
- 许可注意：本仓为上游原版权重的本地 CTranslate2 int8 转换版；上游模型卡标注 Apache-2.0。
- 下载：`modelscope download --model PassByYou888/opus-mt-zh-nl-ct2-int8 --local_dir ./models/opus-mt-zh-nl-ct2-int8`
- 单模型存档：https://www.modelscope.cn/models/PassByYou888/opus-mt-zh-nl-ct2-int8 ｜ 模型仓 ARCHIVE.md ｜ 总档案 models/opus-mt-zh-nl-ct2-int8.md

### 11. OPUS-MT 中→乌 CT2 int8（乌克兰语）

- ModelScope 仓库：[PassByYou888/opus-mt-zh-uk-ct2-int8](https://www.modelscope.cn/models/PassByYou888/opus-mt-zh-uk-ct2-int8)
- 在本项目的作用：中→乌翻译方向（离线 CTranslate2）
- 模型作用（通用）：Helsinki-NLP OPUS-MT 中→乌翻译模型的 CTranslate2 int8 版本（基座 Helsinki-NLP/opus-mt-zh-uk），补 CTranslate2-LF 中文到乌克兰语的离线翻译方向。
- 任务类型 / 批次：机器翻译（Machine Translation） · 第 5 批 · 7 个文件 · 64.8 MiB
- 原始发源地（上游）：Helsinki-NLP/opus-mt-zh-uk（Helsinki-NLP 原版；由本流程用 CTranslate2 4.9.5 本地转换为 int8） — https://huggingface.co/Helsinki-NLP/opus-mt-zh-uk
- 许可：Apache-2.0（本仓为上游原版权重的本地 CTranslate2 int8 转换版；上游模型卡标注 Apache-2.0。）（可商用）
- 许可注意：本仓为上游原版权重的本地 CTranslate2 int8 转换版；上游模型卡标注 Apache-2.0。
- 下载：`modelscope download --model PassByYou888/opus-mt-zh-uk-ct2-int8 --local_dir ./models/opus-mt-zh-uk-ct2-int8`
- 单模型存档：https://www.modelscope.cn/models/PassByYou888/opus-mt-zh-uk-ct2-int8 ｜ 模型仓 ARCHIVE.md ｜ 总档案 models/opus-mt-zh-uk-ct2-int8.md

### 12. OPUS-MT 中→德/英/法/葡/西 CT2 int8（德语、英语、法语、葡萄牙语、西班牙语五语）

- ModelScope 仓库：[PassByYou888/opus-mt-tc-bible-big-zhx-multi5-ct2-int8](https://www.modelscope.cn/models/PassByYou888/opus-mt-tc-bible-big-zhx-multi5-ct2-int8)
- 在本项目的作用：中→德/英/法/葡/西翻译方向（离线 CTranslate2）
- 模型作用（通用）：Helsinki-NLP OPUS-MT 中→德/英/法/葡/西翻译模型的 CTranslate2 int8 版本（基座 Helsinki-NLP/opus-mt-tc-bible-big-zhx-deu_eng_fra_por_spa），补 CTranslate2-LF 中文到德语、英语、法语、葡萄牙语、西班牙语五语的离线翻译方向。
- 任务类型 / 批次：机器翻译（Machine Translation） · 第 5 批 · 8 个文件 · 235.4 MiB
- 原始发源地（上游）：Helsinki-NLP/opus-mt-tc-bible-big-zhx-deu_eng_fra_por_spa（Helsinki-NLP 原版；由本流程用 CTranslate2 4.9.5 本地转换为 int8） — https://huggingface.co/Helsinki-NLP/opus-mt-tc-bible-big-zhx-deu_eng_fra_por_spa
- 许可：Apache-2.0（本仓为上游原版权重的本地 CTranslate2 int8 转换版；上游模型卡标注 Apache-2.0。）（可商用）
- 许可注意：本仓为上游原版权重的本地 CTranslate2 int8 转换版；上游模型卡标注 Apache-2.0。
- 下载：`modelscope download --model PassByYou888/opus-mt-tc-bible-big-zhx-multi5-ct2-int8 --local_dir ./models/opus-mt-tc-bible-big-zhx-multi5-ct2-int8`
- 单模型存档：https://www.modelscope.cn/models/PassByYou888/opus-mt-tc-bible-big-zhx-multi5-ct2-int8 ｜ 模型仓 ARCHIVE.md ｜ 总档案 models/opus-mt-tc-bible-big-zhx-multi5-ct2-int8.md

## 相关链接

- 网站存档（可搜索、按任务与项目筛选）：https://zpascal.net/models.html
- ModelScope 总档案（数据集）：https://www.modelscope.cn/datasets/PassByYou888/z-model-library-archive
- ModelScope 组织主页：https://www.modelscope.cn/organization/PassByYou888
