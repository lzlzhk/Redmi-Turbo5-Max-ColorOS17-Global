# 网络加速 / vnet 模块

ColorOS 的网络加速（`oplus_network_vnet.ko`）在移植后没有对应模块，导致"网络加速"、"通信共享走虚拟网卡"这类功能没有底层。

## 做了什么

从 warhol 的固件里提取 `oplus_network_vnet.ko`，与本机内核的 `vermagic` 对齐后加载，运行期可在 `lsmod` 里看到 `vnet`。

## 注意（血泪）

- 模块必须以**本机内核版本**为准编译/magic 对齐，跨版本直接 `insmod` 会报 `Invalid module format`
- 加载成功后 `dmesg` 里会看到 `eth9` 一类的虚拟接口，属于正常
- 这块和通信共享强相关：`vnet` + `eth9` 是运行时才会出现的，不是启动即建

## 现状

模块能加载，但通信共享的状态机仍不通（见 [communication-sharing.md](communication-sharing.md)），所以"网络共享"这条路还没有端到端打通。

## 目录

提取中间产物（解包出来的整套 warhol 镜像）体积 50 GB+，已清理，需要时从原始固件包重新提取。脚本没有保留 —— 如果需要，欢迎补一个"从 super 提取 ko + 对齐 vermagic"的脚本（PR 目标）。