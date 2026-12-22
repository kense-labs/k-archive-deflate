# 有限域契约验证

- 实现提交 `3f685530184b28b953253b107070624e942afe18`，工具 `k v0.8.5 (runtime 05df1a2ae2ee)`
- [端到端程序](../tests/e2e.k) 通过。验证范围为纯 K 解码原始 DEFLATE 单流，支持存储、固定、动态 Huffman 块，输入和输出各至多 64 MiB，严格拒绝尾随字节。decode_named 对归档相对名做词法检查，不落盘。原始流无校验和，由上层验证完整性。未证明所有编码树、路径别名与内存峰值。
- [独立判据及枚举](model.k) 生成 251 个观察值，期望为真的有 41 个，为假的有 210 个。
- 输入边界为存储块长度与预算各 0–6，正常、反码错误、截断、保留类型。另用系统 zlib 按 0、1、2、6、8、9 级生成并交叉解压六个样本，覆盖长度 37–8193、尾截断 0–2 和预算差 -1–1，逐字节核对独立循环模式与失败保留。
- 契约文件 SHA-256 为 `83a82a9421181bc1ec998d10d89e56a84b757ce79ed93d006ff47a68ec813da9`。

## 结果

```text
states: 501 generated, 251 distinct, 0 left on queue, depth 2
actions (times enabled): Done=250 Evaluate=250
VERDICT: PASS
states: 503 generated, 252 distinct, 0 left on queue, depth 2
actions (times enabled): Done=251 Evaluate=251
VERDICT: PASS
```

TLC 穷举前 N−1 和全部 N 个观察值。每个编号由 K 测试程序的循环确定。每行包含编号、独立预期、实际判定与后置条件。模型校验判定相符且后置条件成立。检查对象是实际 K 代码在有限域内的结果表，不覆盖未枚举输入、真实并发交错、编译器正确性或外部服务行为。

## 反例

在临时副本把 `if n > limit - b.len` 改为 `if n >= limit - b.len` 后，第 0 号观察值出现反例。预期 1，实际 0，后置条件 1。模型中反转 Observed 判断也触发 ContractHolds 违规。原始源码未被更改。

## 复核

运行 `k run tests/e2e.k` 和 `k run verification/model.k`。正式复核使用 kense 主仓库的 [验证脚本](https://github.com/kense-labs/kense/blob/main/ecosystem/verify.py) 和 dmoka/skills 的 model-check-design 工具。
