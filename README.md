# k-archive-deflate

K0285 · 原始压缩流 · **v0.2.0** · K `>=0.8.5` · [MIT](LICENSE) · [生态目录](https://github.com/kense-labs/kense/tree/main/ecosystem)

纯 K 解码原始 DEFLATE 单流，支持存储、固定、动态 Huffman 块，输入和输出各至多 64 MiB，严格拒绝尾随字节。decode_named 对归档相对名做词法检查，不落盘。原始流无校验和，由上层验证完整性。未证明所有编码树、路径别名与内存峰值。

## 架构与安装

公开接口与实现位于 [`archive_deflate.k`](archive_deflate.k)。

在消费项目运行以下命令安装并锁定兼容版本，随后在源码中 `import archive_deflate;`：

```sh
k add kense-labs/k-archive-deflate --version "^0.2.0"
k lock
k audit
```

## 本地验证与版本演进

[实现](archive_deflate.k) · [端到端测试](tests/e2e.k) · [形式化验证与反例](verification/README.md) · [变更日志](CHANGELOG.md)

```sh
k task ci
# 或分步执行：
k install --locked --offline
k test --locked --offline
k verify
k build --locked --offline
k publish --dry-run
```

验证域：存储块长度与预算各 0–6，正常、反码错误、截断、保留类型。另用系统 zlib 按 0、1、2、6、8、9 级生成并交叉解压六个样本，覆盖长度 37–8193、尾截断 0–2 和预算差 -1–1，逐字节核对独立循环模式与失败保留。

[设计](DESIGN.md)、[接口草案](API.md)与[验收规划](ACCEPTANCE.md)保留立项约定；版本演进遵循 [SemVer 2.0.0](https://github.com/kense-labs/kense/blob/main/ecosystem/VERSIONING.md)。
