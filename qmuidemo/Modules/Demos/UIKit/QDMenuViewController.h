//
//  QDMenuViewController.h
//  qmuidemo
//
//  Created by molice on 2026/11/9.
//  Copyright © 2026 QMUI Team. All rights reserved.
//

#import "QDCommonViewController.h"

NS_ASSUME_NONNULL_BEGIN

/**
 集中演示 UIBarButtonItem / UIButton 上系统菜单（UIMenu）的各种用法，每个区块都把「用与不用某个特性」的写法并排放在一起，便于直接对比表现差异：
 1. UIBarButtonItem 的触发方式：只有 menu、action + menu、changesSelectionAsPrimaryAction；
 2. 菜单内容何时生成：普通 menu、手动重建、UIDeferredMenuElement 的 cached / uncached provider；
 3. 单选：手动维护 state、UIMenuOptionsSingleSelection、pop-up button；
 4. 分组与层级：DisplayInline、子菜单、DisplayAsPalette、preferredElementSize；
 5. 菜单项外观：image、subtitle、state、attributes、displayPreferences，以及 iOS 27 的 preferredImageVisibility、highlightStateUpdateHandler；
 6. 点击后不收起与刷新正在显示的菜单：KeepsMenuPresented、updateVisibleMenuWithBlock:；
 7. 菜单项顺序：preferredMenuElementOrder；
 8. 载体：UIButton、UIBarButtonItem、自定义 UIControl（含 menuAttachmentPointForConfiguration:、代码 dismissMenu）、UIContextMenuInteraction、UIEditMenuInteraction（可代码弹出），以及 performPrimaryAction 能否用代码弹出菜单；
 9. 分隔线：通过 DisplayInline 分组控制分隔线位置，以及空组、嵌套组的表现；
 10. 未读数与红点：标题、副标题、SF Symbol、自绘图片等变通方案，以及 iOS 26 的 UIBarButtonItemBadge；
 11. 多选：KeepsMenuPresented + 重新赋值 menu 实现多选（UIButton 与 UIBarButtonItem），以及不刷新、点完收起、模拟 Checkbox 的对照；
 12. 勾选样式：selectedImage、Palette、Small / Medium 下的选中态，以及系统勾能否自定义；
 13. 在菜单行里放自定义 view：私有类 UICustomViewMenuElement 整行替换系统排版，与「往系统行里注入 subview」的对照；
 14. 用系统菜单的壳装整块自定义面板：整个菜单只放一个自定义元素，从而完全沿用系统的打开 / 关闭动画，并验证面板内部的控件能否响应触摸，以及菜单宽度的改写。

 每个区块底部有运行时日志，用于观察 provider 调用次数、selectedElements 等实际表现。
 */
@interface QDMenuViewController : QDCommonViewController

@end

NS_ASSUME_NONNULL_END
