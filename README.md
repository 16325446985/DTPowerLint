# DTPowerLint (申报原型 / proposal prototype)

DTPowerLint 用 MoonBit 对 Linux DeviceTree 的供电依赖做静态检查。它使用现有 MoonFDT DTB 编解码库，而不是重新编写 DTB 解析器。所有项目输入示例均为人工合成。

## 快速运行
先按 [MoonBit 官方安装教程](https://docs.moonbitlang.com/en/latest/tutorial/tour.html) 配置 MoonBit CLI；需要 Node.js 运行 JS CLI。依赖版本已固定。首次在空白环境中执行时，需要联网初始化 Mooncakes 依赖索引：

```sh
moon update
moon check --deny-warn
moon test --target js --deny-warn
moon build --target js --deny-warn
moon run cmd/main -- fixtures/disabled-source.dtb
```

最后一条命令故意报告失效依赖，退出码 1（示例包含禁用上游）：

```text
Supply edges:
  /source -> /regulator (vin-supply)
  /regulator -> /example-load (vdd-supply)
Dependency layers (not physical sequencing):
  Layer 0
    /source
  Layer 1
    /regulator
  Layer 2
    /example-load
DISABLED-UPSTREAM /regulator
DISABLED-UPSTREAM /example-load
```

- 退出码 0：本工具覆盖的规则未检出问题；不代表硬件正确。
- 退出码 1：供电循环、禁用上游传播或属性诊断。
- 退出码 2：输入、使用或解码错误，包括重复 phandle。
- CLI 只读本地 DTB，不操作设备/内核，不读取板卡真实电源状态。

示例 DTS 为人工编写，DTB 由独立的固定测试向量生成脚本 `python3 scripts/build_fixture.py` 生成；该脚本仅用于测试，不是另一个通用解析器。也可以用自己的、获授权的设备树运行本工具。

## 实现范围
| 功能 | 当前状态 |
| --- | --- |
| 图依赖分层、共享上游、循环成员与受阻下游 | 原生 MoonBit，已测试 |
| 上游被禁用后的有效消费者影响、父节点状态继承 | 已测试 |
| 供电边保留 consumer/provider 完整路径和属性名 | 已测试 |
| 无法解析的 phandle、非单 cell 引用、固定稳压器不等电压范围 | 已测试 |
| 版本变更对比、phandle 编号变化保持图身份 | 库 API 已测试 |
| CLI 读取真正 DTB、文本/JSON/DOT | 已测试 JS/Node |
| 语义差异 CLI、版本化 JSON 和 Graphviz DOT | 已测试 |
| 迭代 SCC、邻接索引和千节点链 | 1200 节点测试通过；非性能基准 |
| 更多 binding 规则、正式性能基准 | 后续计划 |

图核心使用邻接索引、分层拓扑排序、迭代强连通分量（SCC）和多源传播；排序和哈希表操作之外，核心遍历约 O(V+E)。已覆盖 1200 节点链，不声称具备未经验证的极端规模性能。路径顺序为 MoonBit 字符串默认排序；未解析的引用单独诊断，层级为剩余已知图，而不应当据此实际控制任何供电系统。

不存在 regulator-name 的节点也可能是合法供电提供方（例如非标准 PMIC 节点）；本原型不凭一个属性断定非法。固定电压范围规则只在两项电压属性均存在时比较。真实硬件、运行态、模拟电气仿真、驱动时序、dt-schema 检测不在当前范围内。


## CLI 与持续验证

    # JSON 便于 CI 或自定义程序消费
    moon run cmd/main -- --json fixtures/healthy-source.dtb
    # DOT 可交给 Graphviz dot -Tsvg 生成 SVG；存在诊断时退出码为 1
    moon run cmd/main -- --dot fixtures/disabled-source.dtb > supply.dot
    # 语义版本对比（新增风险退出码 1，已有风险不视为新增）
    moon run cmd/main -- --diff fixtures/healthy-source.dtb fixtures/disabled-source.dtb
    bash scripts/verify.sh

详细机器报告字段及退出码见 [CLI contract](docs/cli-contract.md)。本地验证使用 MoonBit CLI 0.1.20261218、moonc 1.0.0-rc3+59b6157b9；GitHub Actions 配置安装对应 SDK 并执行验证。首次远程运行退出码 255；在空白本地 HOME 中复现了缺少 Mooncakes 依赖索引的问题，`scripts/verify.sh` 现在先执行 `moon update`。修订后的远程验证仍待运行。源码仓库中不包含 SDK、缓存、凭据或企业数据。

## API
- `analyze(nodes, edges)`: 纯图分析，输入可独立于 DTB。
- `downstream(edges, seed)`: 查询单节点向下游失效影响范围，包含起始节点。
- `analyze_tree(tree)`、`analyze_dtb(bytes)`: MoonFDT 适配层。
- `compare_power(before, after)`: 语义比较边增删、状态变化、诊断变化和新增风险。

## 生态与来源
- [MoonFDT 0.1.0](https://mooncakes.io/docs/xlyyyyyy112/moon-fdt@0.1.0) (Apache-2.0)：解析、结构、phandle、字节属性。
- [DTBScope 0.3.0](https://mooncakes.io/docs/noweizongqing/dtbscope@0.3.0)：已有设备树编译、检查与 overlay 能力，故不重复。
- [Linux 固定稳压器 binding](https://www.kernel.org/doc/Documentation/devicetree/bindings/regulator/fixed-regulator.yaml)
- [Linux 通用稳压器 binding](https://www.kernel.org/doc/Documentation/devicetree/bindings/regulator/regulator.yaml)

本项目由 AI 协助开发，尚未正式提交赛事或验收。旧版 AI 辅助开发路线图保留于 docs/AI_ASSISTED_ROADMAP.md（原 PROPOSAL.md），仅作开发记录，不是参赛者亲自撰写的申报书，不应作为赛事申请提交。本仓库使用 Apache-2.0 许可证（详见 LICENSE），保留依赖项目原有许可与署名；不声称已获得主办方认可。
