# framework.jar：AudioParaManger 存根

## 现象

移植后小米相机（`com.android.camera`）一进**录像**就退，拍照正常。

## 根因

HyperOS 的相机在录像初始化时强引用小米私有类 `android.media.AudioParaManger`（注意是 `Manger`，拼写如此）。ColorOS 的 `framework.jar` 里没有这个类 → `NoClassDefFoundError` → 相机主动退出。

## 改法

往 `framework.jar` 里补一个**存根类**（`classes7.dex`），方法体为空/返回默认值，只求链接通过：

- 只改 `framework.jar`，不动别的 jar，不动 `vendor/odm`
- 体积必须仍在 50–60 MB 区间（脚本里有断言）
- 存根方法返回"无害默认值"，不要抛异常，否则录像初始化会换一种方式崩

## 验证

- 录像能起，能正常停止
- 1080p / 4K60 分别验证（4K60 还依赖相机 HAL 的 `session` 能力）

## 类似坑

同一个思路还用在 `oplus-services.jar` 的 `OplusSohCompat`（见 [soh-battery.md](soh-battery.md)）：**缺类就补存根/适配类，而不是去改厂商 APK**。