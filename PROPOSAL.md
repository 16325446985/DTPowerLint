# DTPowerLint：设备树电源依赖图审查器（项目申报候选）

## 真实需求
Linux 嵌入式设备常通过设备树描述稳压器与消费者的供电关系。设备树编译与通用 schema 检查不能替代针对整板电源依赖链的审查；当一个上游供电节点被禁用、或者出现循环依赖时，错误可能沿多个下游设备传播。传统人工逐条追查供电属性耗时，且版本差异不容易检查。

## 生态增量
- 不重做 DTS/DTB 解析、编译或 overlay。采用 `xlyyyyyy112/moon-fdt@0.1.0` 进行 DTB 解码和树定位；`noweizongqing/dtbscope@0.3.0` 是另一个可选解析器，本项目不复制其实现。
- MoonFDT 已有通用引用检查、资源链接及结构 diff。本项目专注电源域语义：明确上游→下游的供应图、循环成员与受阻拓扑、禁用节点的影响传播、固定稳压器约束、两版本影响分析，以及可用于代码审查的诊断路径。
- 独立纯 MoonBit 的图分析 API：与输入解析器解耦，允许板卡设计团队传入显式供电关系进行安全审查。

## 项目路线
1. 以合成供电图实现拓扑层级、循环检测、禁用供电传播、反向影响分析；以测试验证环路、共享电源和无关分支。
2. 接入 MoonFDT 现有公开 API，将有效的 `*-supply` phandle 引用转换成带出处的边；识别无效/重复引用、状态继承及固定稳压器电压约束。未能解析的引用单独报告，不凭空修复。
3. CLI 读取本地 DTB，输出确定性的文本/JSON 和可选 Graphviz 视图，提供基线对比；编写完全合成的 DTS/DTB 回归案例，覆盖 native 与 JS/Wasm（工具链支持时）。
4. 增加 README、API 文档、自动化构建测试、可复现的验证报告。通过赛事初审后在经授权的公开仓库增量开发，最终由用户审核并发布到 mooncakes.io。

## 验收定义
有可运行的 CLI 和库，至少包括四类诊断以及边来源；真实 DTB 样本全为自主合成，无真实企业数据；核心算法在测试中可证实误报和漏报边界；不把静态依赖排序说成硬件真实上电时序，不替代 dt-schema / 硬件或驱动验证。AI 辅助开发如实披露。

参考：Linux 固定稳压器与通用稳压器 binding（https://www.kernel.org/doc/Documentation/devicetree/bindings/regulator/fixed-regulator.yaml 、https://www.kernel.org/doc/Documentation/devicetree/bindings/regulator/regulator.yaml）；现有库 https://mooncakes.io/docs/xlyyyyyy112/moon-fdt@0.1.0、https://mooncakes.io/docs/noweizongqing/dtbscope@0.3.0 。
