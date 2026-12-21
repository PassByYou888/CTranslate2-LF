# CTranslate2Pascal_Demo 编号台账

| 编号 | 工程 | 形态 | 用途 | exe 体积 | 验收 |
|---|---|---|---|---|---|
| 1499 | `_1499_CTranslate2_LCL` | Lazarus 4.8 + FPC 3.2.2 + LCL | CTranslate2 × LingoFuse 翻译服务自检台：选择 auto/cpu/gpu 后端，启动本地服务，8 项 API 检查（info/模型/双向翻译/tokenize/批量/负向），输出 JSON、日志、截图后停服 | 13,790,208 B | BUILD OK；0.3.0 重编 13,790,208 B；`--auto` exit 0，8/8 PASS（2026-12-21，AIBASE4：GPU 变体 auto 回退 CPU，service_start 12,375 ms；HPC888 临时 GPU 实测 `--backend=gpu --auto` 8/8 PASS，backend=cuda/device=cuda:0/compute=int8，service_start 8,516 ms） |

上一批最大编号 1498，本台 1499 为 CTranslate2 系列首台。逐台说明见 `README.md`。