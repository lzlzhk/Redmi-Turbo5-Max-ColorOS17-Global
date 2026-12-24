# 分区结构与构建模型

## super 布局

`super` 是 12 GiB 的物理分区（bootloader 里 `partition-size:super = 0x300000000`），使用 **virtual A/B**，我们只写 `_a` 槽。

| 分区 | 来源 | 大小 |
|---|---|---|
| `system_a` | 我们打的 EROFS | ≈ 6.82 GiB |
| `vendor_a` | dash 原厂 | 2.24 GiB |
| `odm_a` | dash 原厂 | 1.22 GiB |
| `vendor_dlkm_a` | dash 原厂 | 0.02 GiB |
| `system_dlkm_a` | dash 原厂 | 0.01 GiB |
| `odm_dlkm_a` | dash 原厂 | ≈ 0 |

约束（写死在 `build_super.ps1`）：

```
group main_a 上限   12873367552  (11.99 GiB)
super 总尺寸        12874416128
```

超上限时 `lpmake` 会直接失败或产出无法挂载的镜像，脚本在打包前先按 `system + vendor + odm + dlkm` 估算并拦截。

## 为什么只换 system

dash 的 `vendor/odm` 里是小米的相机 HAL、指纹 HAL、充电、射频校准数据。换成 OPPO 的 vendor 会直接把相机/指纹/信号全打断。所以整个移植的边界是：**OPPO 的 framework 层 + dash 的 HAL 层**，靠 `my_stock` 里的机型身份属性骗过上层。

## system 树里的几处"怪结构"

构建源树的根**不是** `/`，而是"以 `/system` 为根"的视角，因此：

| 源树路径 | 设备路径 | 说明 |
|---|---|---|
| `system/` | `/system` | |
| `system/system_ext/` | `/system/system_ext`（`/system_ext` 是指过去的链接） | ColorOS 把 system_ext 塞在 system 里面 |
| `system/etc/` | `/system/etc`（实为 `/system/system/etc` 的链接） | |
| `my_stock/` | `/my_stock`（`/system/my_stock` 的链接） | 机型定制区，`app/` 与 `priv-app/` 都在这里 |
| `my_manifest/build.prop` | `/my_manifest/build.prop` | 机型身份属性（改 device/model 就在这里） |

**这条结构直接决定 SELinux 标签能不能匹配上**，见 [fixes/selinux-labels.md](04-fixes/selinux-labels.md)。

## SELinux 两张表

CK 打包 EROFS 时会读 `meta/` 下两个文件，**都是逐路径精确匹配、不是正则通配**：

- `meta/system_file_contexts`：`<设备绝对路径> u:object_r:<label>:s0`，例
  `/system/my_stock/app/AIMemory/AIMemory\.apk u:object_r:system_file:s0`
- `meta/system_fs_config`：`<设备路径去掉开头斜杠> uid gid mode`，例
  `system/my_stock/app/AIMemory/AIMemory.apk 0 0 0644`

**凡是新增路径，两张表都要补一行**，否则文件会落到 `u:object_r:unlabeled:s0`。原厂已有的路径（比如替换同名文件）不需要动。

## 打包参数

```
fs pack-erofs <src> <out.img> --config-dir <meta> --name system \
  --compression lz4hc --level 9 --block-size 4096 --volume-name system
super pack <super.img> --group main --size 12874416128 --slot-mode virtual_ab --sparse \
  --part system_a=... --part vendor_a=... --part odm_a=... \
  --part vendor_dlkm_a=... --part odm_dlkm_a=... --part system_dlkm_a=...
```

单次耗时（i7 级 PC、NVMe）：EROFS 约 8.5–9 分钟，super 合成约 4 分钟，刷入约 4.5 分钟。