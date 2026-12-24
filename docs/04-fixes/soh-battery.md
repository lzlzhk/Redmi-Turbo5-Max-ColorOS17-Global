# 电池健康：最大容量显示百分比

## 现象

设置 → 电池 → 电池健康里的"最大电池容量"读不出来（空白 / 0%）。

## 根因

OPPO 的 `oplus-services.jar` 走的是自家 `qti_battery_charger` 一类的节点（`charge_full` / `charge_full_design`），dash 的充电 HAL 是小米的，这些节点不存在或路径不同，于是读到 0。

## 改法

在 `oplus-services.jar` 里补一个兼容类 `OplusSohCompat`：优先读 OPPO 节点，读不到就回退到 dash 实际提供的能力（`charge_full` / `charge_full_design` 或 `POWER_SUPPLY_*`），最后按 `full / design` 算百分比。

产物哈希见 `build_super.ps1` 断言表（`oplus-services.jar`）。

## 验证

- 设置里能显示百分比，且数值稳定（不随充电瞬间跳变）
- 拔插充电器后仍一致

## 备注

用户对这块的结论是"按真实值读，不修就不修" —— 最终形态是**读真实值**，不要为了显示好看去伪造常量。