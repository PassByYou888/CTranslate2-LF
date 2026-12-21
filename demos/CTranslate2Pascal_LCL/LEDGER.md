# CTranslate2Pascal_Demo 编号台账

- 编号：1499
- 工程：`_1499_CTranslate2_LCL`
- 形态：Lazarus 4.8 + FPC 3.2.2 + LCL
- 用途：CTranslate2 × LingoFuse 翻译服务自检台：选择 auto/cpu/gpu 后端，启动本地服务，8 项 API 检查（info/模型/双向翻译/tokenize/批量/负向），输出 JSON、日志、截图后停服
- exe 体积：13,790,208 B
- 验收：BUILD OK；0.3.0 重编 13,790,208 B；`--auto` exit 0，8/8 PASS（2026-12-21：CPU 环境 auto 回退 CPU 8/8 PASS；GPU 环境（CUDA） 临时 GPU 8/8 PASS；GPU 环境（CUDA） 显式 `--backend=cpu` 与显式 `--backend=gpu` 各 8/8 PASS，backend=cpu / backend=cuda, device=cuda:0, compute=int8；截图见 `source-data\cpu_explicit\`、`source-data\gpu_explicit\`）

上一批最大编号 1498，本台 1499 为 CTranslate2 系列首台。逐台说明见 `README.md`。