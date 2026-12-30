# HANDOFF

## 2026-12-30 汉化 + 玻璃页橙线优化（未构建、未推送、未发 Release）
- 汉化：en/zh-Hans/zh-Hant 三表补齐并对齐至 869 条键完全一致（玻璃页、System Files 标签、Credits 描述与许可证长文）；修复 zh 表弯引号键与 MTE 键不一致；`Respring` 译名改为「重新载入桌面/重新載入桌面」（上游其余字符串未大改）。脚本复查玻璃页/标签/Credits 字面量缺失键 = 0（图标名除外）。
- 页面：GlassControlView 按 Claude Duet 橙线重排——衬线大标题+细橙线、状态紧凑行、预览、预设选中态、外观滑杆带数值、单项 DisclosureGroup 折叠带摘要、Dock 背景、关于；底部 safeAreaInset 应用主按钮整行陶土橙 #D97757 + 次级等宽；预览去俗艳渐变/彩色圆，改暖中性底+陶土光晕并跟随模糊/透明/压暗/边框/反射/Dock 隐藏联动。lara.swift 仅 System Files 标签走 L()。
- 应用层修复：apply 失败且引擎无消息时状态不再卡「正在应用」；预设选中态由实时配置推导，手动改动自动取消勾选；Dock 隐藏与折射实验功能加已知问题标注。漏洞引擎/ANE 模板/RemoteCall/偏移未动，配置键 GlasserGlassControlConfig 两侧一致已核，modulesSheer 绕开未回退。
- 验证：字符串表 python 解析无坏行/无重复键/三表键集相等；Swift 括号平衡；本机无 swiftc/plutil，未编译、未真机验。预览图 preview/glasser-preview-dark.png 与 -light.png（402×874@2x，非真机）。
- 2026-12-30 追加审计修复：apply 统一收口（桥接原因优先、偏好结果分开报、失败回滚已存配置、Reset 同 Apply 需 rcready 且成功后才清配置）、全局开关双域镜像写入（.GlobalPreferences + com.apple.springboard）并回读、Reset 按玻璃键恢复原始偏好（PreferenceStore.restore(keys:)）、running 禁用控件/Respring + 90 秒看门狗、Dock 经典栏提示只显一次、Setup 拉取中/失败态与日志入口（工具栏+本页 sheet）、配置逐元素容错解析、PreferenceStore 加递归锁、预览系数对齐桥接 0.85 并标示意、Credits kolbicz 去重/标题走 L()/头像失败占位。引擎层问题（折射 0 候选、profile 缺失、成功率）只标注未改。
- 2026-12-30 预览自查再打磨（用户「自己看吧，还可以改」）：导航改 inline 小标题、标题区压缩（title 衬线+40×2 橙线+footnote 副题）、就绪状态改无卡细行、listSectionSpacing 16；预设改 2×2 网格卡（图标+名+两行说明，选中陶土橙描边/淡底+勾，minHeight 96）；预览重做——控制中心 2×2 圆形图标按钮（WiFi 陶土橙激活态）+亮度/音量竖胶囊滑杆、静态细橙线抽象曲线（clip 内）、玻璃高光边渐变+折射斜光、Dock 图标渐变+高光+系统图标、浅色底加深暖色保对比、高度 216→196；滑杆行图标/数值对齐（数值 48 宽右对齐）；底部栏说明降 caption、加顶分隔线、次级按钮 semibold。功能零删减、无新文案（三表仍 869 对齐、缺失键 0）、引擎未动、未推送未构建。预览图已覆盖重出并目检深浅两版（预设说明不裁切、图标非文字药丸、无豆腐块）。
