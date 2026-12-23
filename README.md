# 幸运星抢兑 iOS（未签名 ipa）

Swift 原生实现，功能对齐 Android 版「幸运星抢兑」：

- 粘贴淘宝/饿了么 Cookie → 读取兑换商城（自动申领 `_m_h5_tk`）
- 商品图 + 名称 + 需星 + 开售/补货时间，「可兑换 / 星不够」两栏
- 点商品 → 定时抢兑：日期快捷胶囊 + 时:分 滚轮（默认商品开售时间）+ 秒微调、并发数 / 提前毫秒 / 最长重试

构建：GitHub Actions（macos-14）用 xcodegen 生成工程，`xcodebuild CODE_SIGNING_ALLOWED=NO` 出未签名 ipa，产物在 Release。

自签安装：Sideloadly / AltStore / 爱思助手均可。
