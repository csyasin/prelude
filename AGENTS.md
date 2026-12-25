# Prelude 项目约定

## 图标

- 新增或替换图标时，优先通过 Hugeicons 插件的 `search_icons` 按功能和语义搜索，统一使用 **Stroke Rounded** 风格。插件不可用时，直接搜索项目内置图标库。
- 使用前通过 `HugeIcons.contains(_:)` 或 `Sources/PreludeCore/Resources/hugeicons.json` 核对图标名。代码和 `preluderc` 均使用内置库中的完整英文名称，例如 `volume-high`。若官方图标尚未收录，优先选用库中语义相近的图标。
- 复用项目现有组件。SwiftUI 界面使用 `HugeIcon`，AppKit 菜单使用 `HugeIcon.menuImage(_:)`，按键序列和快捷菜单中的分组、指令图标沿用 `SequenceGlyph` 和 `ShortcutIcon`。
- 不引入 SF Symbols、其他图标库或手绘替代图标。保留 Prelude 品牌标志和自动识别的应用原生图标。

## Git 提交

- 自动生成的 Git 提交信息须包含类型前缀，例如 `feat:`、`fix:`。
