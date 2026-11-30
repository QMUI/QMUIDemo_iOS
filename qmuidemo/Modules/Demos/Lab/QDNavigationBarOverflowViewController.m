//
//  QDNavigationBarOverflowViewController.m
//  qmuidemo
//
//  Created by MoLice on 2026/11/12.
//  Copyright © 2026 QMUI Team. All rights reserved.
//

#import "QDNavigationBarOverflowViewController.h"
#import <objc/runtime.h>

/*
 背景（实测 iOS 27.2，iPhone Duo 与普通 iPhone；iOS 18.3 没有该行为）：
 iOS 26 起，导航栏放不下的 UIBarButtonItem 会被自动收纳进一个 "..."（SF Symbol ellipsis）按钮，
 点击它弹出系统 UIMenu，菜单项由各 item 的 title / image / target-action 合成。

 它有两条**行为不同**的实现链路，这个 demo 两种都覆盖：
 ┌─ 横向导航栏：普通 iPhone、或 Duo 上把窗口拖窄时的 UINavigationBar，按钮横向排列，
 │   "..." 在 UINavigationBar 的 view 层级里。
 └─ 竖栏（iPhone Duo）：按钮被放进窗口右侧一条竖向胶囊里（私有的 _UIFloatingBarContainerView，
     不在 UINavigationBar 层级内），放不下时在竖栏下方单独出现一个圆形 "..."。

 实测结论（iOS 27.2）：
 | 手段                                              | 横向导航栏 | Duo 竖栏 |
 | UINavigationItem.overflowPresentationSource != nil | 可判断有没有 "..." | 同样可用 |
 | UINavigationItem.additionalOverflowItems（公开）    | 生效      | 生效，且 provider 在每次弹菜单时回调 |
 | UIBarButtonItemGroup.menuRepresentation（公开）     | 生效，且只回调被收纳的 group | 完全忽略 |
 | UIBarButtonItemGroup.representativeItem（公开）     | 生效，点击走业务 action | 忽略，仍走系统 "..." |
 | 改系统那个 "..." item 的 menu / primaryAction        | 生效      | 生效 |
 | 读 item.menu 并手动展开，拿到系统合成的那批 UIAction  | 生效      | 生效 |
 | hook -[_UINavigationBarContentViewLayout _overflowItem] 等 ObjC 方法 | 从未被调用（实现已搬到 Swift） | 同样没被调用 |
 */

/// demo 放这么多按钮，是为了在「横向导航栏」和「Duo 竖栏」两种形态下都能撑出 "..."（竖栏约能放 8 个）
static const NSInteger kDemoItemCount = 16;

typedef NS_ENUM(NSUInteger, QDOverflowMode) {
    QDOverflowModeSystemDefault,            // 系统默认行为
    QDOverflowModeAdditionalOverflowItems,  // 公开 API：往系统菜单追加业务项，并借 provider 感知菜单被构建
    QDOverflowModeMenuRepresentation,       // 公开 API：感知被收纳的 item 并自定义它们在菜单里的样子（竖栏无效）
    QDOverflowModeRepresentativeItem,       // 公开 API：折叠成业务自己的按钮，点击完全由业务处理（竖栏无效）
    QDOverflowModeTakeOverSystemItem,       // 私有：把系统那个 "..." item 的 menu 置 nil，改挂 target-action
    QDOverflowModeSystemItemPrimaryAction,  // 私有：给系统那个 "..." item 设置 primaryAction（点击走业务，长按仍弹系统菜单）
    QDOverflowModeReuseSystemMenu,          // 私有：把系统合成的那批 UIAction 读出来，拼进业务自己的 menu
};

static NSString * const kSectionTitleForSystem = @"系统默认行为";
static NSString * const kSectionTitleForPublicAPI = @"公开 API 方案";
static NSString * const kSectionTitleForPrivateAPI = @"私有方案（仅供研究，不建议上线）";

static NSString * const kTitleForSystemDefault = @"默认：一堆 rightBarButtonItems";
static NSString * const kTitleForAdditionalOverflowItems = @"additionalOverflowItems：追加业务项";
static NSString * const kTitleForMenuRepresentation = @"menuRepresentation：感知 + 自定义菜单项";
static NSString * const kTitleForRepresentativeItem = @"representativeItem：自己接管点击";
static NSString * const kTitleForTakeOverSystemItem = @"接管系统 \"...\"：menu = nil + action";
static NSString * const kTitleForSystemItemPrimaryAction = @"接管系统 \"...\"：primaryAction";
static NSString * const kTitleForReuseSystemMenu = @"读出系统 menu 的菜单项并复用";

#pragma mark - 访问私有链路的辅助方法

/// `_UIButtonBarButton` 是每个 bar button item 对应的按钮视图，`_UIFloatingBarContainerView` 是 Duo 竖栏的容器，
/// 两者都是私有类，类名拆成若干子串再拼接，避免二进制里出现完整的私有符号字符串。
static NSString *QDButtonBarButtonClassName(void) {
    return [NSString qmui_stringByConcat:@"_", @"UIButtonBar", @"Button", nil];
}

static NSString *QDFloatingBarContainerViewClassName(void) {
    return [NSString qmui_stringByConcat:@"_", @"UIFloatingBar", @"ContainerView", nil];
}

/// 把系统 overflow menu 里真正的菜单项取出来。
///
/// `UIBarButtonItem.menu` 是公开属性，能直接读到那个 UIMenu 对象，但它的 children 永远只有一个
/// `UIDeferredMenuElement` 占位（title 为 "Loading…"），真正的菜单项要等菜单弹出时系统调 provider 才生成，
/// 而且生成结果不会写回这个 UIMenu（菜单弹出前后读到的都是同一个未展开的占位，
/// `-[UIDeferredMenuElement fulfilledElements]` 也一直返回空数组）。
///
/// 所以想主动拿到「系统会显示哪几项」，只能从 deferred element 内部把 provider 的 block 取出来自己调一次。
/// 实测该 block 是同步回调的，返回的是一批 UIAction，title / image 与被收纳的 UIBarButtonItem 一一对应，
/// 且这些 UIAction 可以直接放进业务自己的 UIMenu 复用（点击后系统会正常触发原 item 的 target-action）。
static NSArray<UIMenuElement *> *QDExpandedElementsOfMenu(UIMenu *menu) {
    NSMutableArray<UIMenuElement *> *result = [NSMutableArray array];
    for (UIMenuElement *child in menu.children) {
        if (![child isKindOfClass:UIDeferredMenuElement.class]) {
            [result addObject:child];
            continue;
        }
        // UIDeferredMenuElement._elementProvider 是私有 ivar，其中的 __providerBlock 才是真正的 provider，
        // 两个符号都做拆分拼接，避免二进制里出现完整的私有符号字符串
        Ivar providerIvar = class_getInstanceVariable(UIDeferredMenuElement.class, [NSString qmui_stringByConcat:@"_", @"element", @"Provider", nil].UTF8String);
        id provider = providerIvar ? object_getIvar(child, providerIvar) : nil;
        if (!provider) continue;

        Ivar blockIvar = class_getInstanceVariable([provider class], [NSString qmui_stringByConcat:@"_", @"_", @"provider", @"Block", nil].UTF8String);
        id providerBlock = blockIvar ? object_getIvar(provider, blockIvar) : nil;
        if (!providerBlock) continue;

        @try {
            void (^block)(void (^)(NSArray<UIMenuElement *> *)) = providerBlock;
            block(^(NSArray<UIMenuElement *> *elements) {
                [result addObjectsFromArray:elements];
            });
        } @catch (NSException *exception) {}
    }
    return result.copy;
}

/// 递归收集 view 层级里指定类名的 view（iOS 26+ 导航栏内容被 SwiftUI 承载层包了很多层，必须递归）
static void QDCollectViewsWithClassName(UIView *view, NSString *className, NSMutableArray<UIView *> *result) {
    if ([NSStringFromClass(view.class) isEqualToString:className]) {
        [result addObject:view];
    }
    for (UIView *subview in view.subviews) {
        QDCollectViewsWithClassName(subview, className, result);
    }
}

/// 从 object 出发，沿 object 型 ivar 递归把 UIBarButtonItem 捞出来。
/// iOS 26+ 按钮与 item 之间夹着 Swift 对象，没有稳定可用的 getter，只能这样反查。
static void QDCollectBarButtonItems(id object, NSInteger depth, NSMutableArray<UIBarButtonItem *> *result, NSMutableSet *visited) {
    if (!object || depth < 0) return;
    NSValue *key = [NSValue valueWithNonretainedObject:object];
    if ([visited containsObject:key]) return;
    [visited addObject:key];

    if ([object isKindOfClass:UIBarButtonItem.class]) {
        if (![result containsObject:object]) [result addObject:object];
        return;
    }

    Class cls = [object class];
    while (cls && cls != NSObject.class) {
        unsigned int count = 0;
        Ivar *ivars = class_copyIvarList(cls, &count);
        for (unsigned int i = 0; i < count; i++) {
            const char *typeEncoding = ivar_getTypeEncoding(ivars[i]);
            if (!typeEncoding || typeEncoding[0] != '@') continue;// 只读 object 型 ivar，避免把 scalar 当成指针
            @try {
                id value = object_getIvar(object, ivars[i]);
                if (value) QDCollectBarButtonItems(value, depth - 1, result, visited);
            } @catch (NSException *exception) {}
        }
        free(ivars);
        cls = class_getSuperclass(cls);
    }
}

#pragma mark - Demo

@interface QDNavigationBarOverflowViewController ()

@property(nonatomic, assign) QDOverflowMode mode;
@property(nonatomic, copy) NSArray<UIBarButtonItem *> *demoItems;
@property(nonatomic, strong) UIBarButtonItemGroup *representativeGroup;
@property(nonatomic, strong) UILabel *statusLabel;
/// 系统每次构建 overflow 菜单时，由 menuRepresentation 的 provider 回调收集到的收纳项
@property(nonatomic, strong) NSMutableArray<NSString *> *buildingMenuItemTitles;
@property(nonatomic, weak) UIBarButtonItem *takenOverOverflowItem;
/// 在业务替换 menu 之前，先把系统原始 menu 的状态记下来，否则状态栏展示的就是业务自己那份了
@property(nonatomic, copy) NSString *originalMenuDescription;
@end

@implementation QDNavigationBarOverflowViewController

- (void)initDataSource {
    [super initDataSource];
    self.dataSource = [[QMUIOrderedDictionary alloc] initWithKeysAndObjects:
                       kSectionTitleForSystem, [[QMUIOrderedDictionary alloc] initWithKeysAndObjects:
                                                kTitleForSystemDefault, @"空间不足时多余的按钮被收进 \"...\"，点击弹出系统 UIMenu",
                                                nil],
                       kSectionTitleForPublicAPI, [[QMUIOrderedDictionary alloc] initWithKeysAndObjects:
                                                   kTitleForAdditionalOverflowItems, @"两种形态都生效：往系统菜单末尾追加业务项，provider 回调即「用户点开了菜单」",
                                                   kTitleForMenuRepresentation, @"只有被收纳的 group 才回调 provider，借此感知收纳项并替换其菜单样式（竖栏下被忽略）",
                                                   kTitleForRepresentativeItem, @"折叠成业务自己的 \"...\"，点击走业务 action 弹 QMUIMoreOperationController（竖栏下被忽略）",
                                                   nil],
                       kSectionTitleForPrivateAPI, [[QMUIOrderedDictionary alloc] initWithKeysAndObjects:
                                                    kTitleForTakeOverSystemItem, @"直接改系统那个 \"...\" item：清掉 menu 并挂 action，点击完全由业务处理",
                                                    kTitleForSystemItemPrimaryAction, @"保留 menu 再加 primaryAction，点击走业务、长按仍是系统菜单",
                                                    kTitleForReuseSystemMenu, @"item.menu 只有一个未展开的占位，手动展开拿到系统合成的 UIAction 后拼进自己的 menu",
                                                    nil],
                       nil];
}

- (void)initSubviews {
    [super initSubviews];
    self.statusLabel = [[UILabel alloc] qmui_initWithFont:UIFontMake(13) textColor:UIColor.qd_descriptionTextColor];
    self.statusLabel.numberOfLines = 0;
    self.tableView.tableHeaderView = [[UIView alloc] init];
    [self.tableView.tableHeaderView addSubview:self.statusLabel];
}

- (void)setupNavigationItems {
    [super setupNavigationItems];
    [self applyMode:QDOverflowModeSystemDefault];
}

- (void)didSelectCellWithTitle:(NSString *)title {
    if ([title isEqualToString:kTitleForSystemDefault]) {
        [self applyMode:QDOverflowModeSystemDefault];
    } else if ([title isEqualToString:kTitleForAdditionalOverflowItems]) {
        [self applyMode:QDOverflowModeAdditionalOverflowItems];
    } else if ([title isEqualToString:kTitleForMenuRepresentation]) {
        [self applyMode:QDOverflowModeMenuRepresentation];
    } else if ([title isEqualToString:kTitleForRepresentativeItem]) {
        [self applyMode:QDOverflowModeRepresentativeItem];
    } else if ([title isEqualToString:kTitleForTakeOverSystemItem]) {
        [self applyMode:QDOverflowModeTakeOverSystemItem];
    } else if ([title isEqualToString:kTitleForSystemItemPrimaryAction]) {
        [self applyMode:QDOverflowModeSystemItemPrimaryAction];
    } else if ([title isEqualToString:kTitleForReuseSystemMenu]) {
        [self applyMode:QDOverflowModeReuseSystemMenu];
    }
    [self.tableView qmui_clearSelection];
}

#pragma mark - 各种模式

- (NSArray<UIBarButtonItem *> *)generateDemoItems {
    NSArray<NSArray<NSString *> *> *configs = @[
        @[@"星标", @"star"],
        @[@"喜欢", @"heart"],
        @[@"提醒", @"bell"],
        @[@"收藏", @"bookmark"],
        @[@"分享", @"square.and.arrow.up"],
        @[@"删除", @"trash"],
        @[@"设置", @"gear"],
        @[@"新建", @"plus"],
        @[@"编辑", @"pencil"],
        @[@"文件夹", @"folder"],
        @[@"发送", @"paperplane"],
        @[@"收件箱", @"tray"],
        @[@"归档", @"archivebox"],
        @[@"文档", @"doc"],
        @[@"标记", @"flag"],
        @[@"标签", @"tag"],
    ];
    NSMutableArray<UIBarButtonItem *> *items = [NSMutableArray array];
    for (NSInteger i = 0; i < MIN(kDemoItemCount, (NSInteger)configs.count); i++) {
        NSArray<NSString *> *config = configs[i];
        UIBarButtonItem *item = [UIBarButtonItem qmui_itemWithImage:[UIImage systemImageNamed:config.lastObject] target:self action:@selector(handleDemoItemEvent:)];
        // title 不参与导航栏显示（因为设置了 image），但系统合成 overflow 菜单时会用它作为菜单项文字
        item.title = config.firstObject;
        AddAccessibilityLabel(item, config.firstObject);
        [items addObject:item];
    }
    return items.copy;
}

- (void)applyMode:(QDOverflowMode)mode {
    self.mode = mode;
    self.takenOverOverflowItem = nil;
    self.originalMenuDescription = nil;
    self.buildingMenuItemTitles = nil;
    self.representativeGroup = nil;
    self.demoItems = [self generateDemoItems];

    self.navigationItem.rightBarButtonItems = nil;
    if (@available(iOS 16.0, *)) {
        self.navigationItem.trailingItemGroups = @[];
        self.navigationItem.additionalOverflowItems = nil;
    }

    switch (mode) {
        case QDOverflowModeSystemDefault:
        case QDOverflowModeTakeOverSystemItem:
        case QDOverflowModeSystemItemPrimaryAction:
        case QDOverflowModeReuseSystemMenu: {
            self.navigationItem.rightBarButtonItems = self.demoItems;
            break;
        }
        case QDOverflowModeAdditionalOverflowItems: {
            self.navigationItem.rightBarButtonItems = self.demoItems;
            if (@available(iOS 16.0, *)) {
                // 公开 API，两种形态都生效：往系统 overflow 菜单末尾追加业务自己的菜单项。
                // 用 elementWithUncachedProvider: 的话，每次用户点开 "..." 都会回调一次，
                // 所以它也是「用户点开了系统菜单」这个时机的公开感知手段（但没法阻止菜单弹出）。
                __weak __typeof(self)weakSelf = self;
                self.navigationItem.additionalOverflowItems = [UIDeferredMenuElement elementWithUncachedProvider:^(void (^completion)(NSArray<UIMenuElement *> *elements)) {
                    [weakSelf handleOverflowMenuWillBuild];
                    UIAction *action = [UIAction actionWithTitle:@"业务追加的菜单项" image:[UIImage systemImageNamed:@"wand.and.stars"] identifier:nil handler:^(UIAction *action) {
                        [QMUITips showWithText:@"点击了业务追加的菜单项" inView:weakSelf.view hideAfterDelay:1.2];
                    }];
                    completion(@[action]);
                }];
            }
            break;
        }
        case QDOverflowModeMenuRepresentation: {
            if (@available(iOS 16.0, *)) {
                // 每个 item 装进一个 UIBarButtonItemGroup，并给 group 设置 menuRepresentation。
                // 横向导航栏下，系统构建 overflow 菜单时只会向「被收纳的那几个 group」取 menuRepresentation，
                // 所以 elementWithUncachedProvider: 既能精确感知收纳了哪些 item，也能完全自定义它们在菜单里的呈现。
                // 注意：Duo 竖栏那条链路不读 menuRepresentation，这个方案在竖栏下无效（菜单仍是系统合成的原样）。
                __weak __typeof(self)weakSelf = self;
                NSMutableArray<UIBarButtonItemGroup *> *groups = [NSMutableArray array];
                for (UIBarButtonItem *item in self.demoItems) {
                    UIBarButtonItemGroup *group = [[UIBarButtonItemGroup alloc] initWithBarButtonItems:@[item] representativeItem:nil];
                    NSString *itemTitle = item.title;
                    group.menuRepresentation = [UIDeferredMenuElement elementWithUncachedProvider:^(void (^completion)(NSArray<UIMenuElement *> *elements)) {
                        [weakSelf markItemTitleCollapsedIntoMenu:itemTitle];
                        UIAction *action = [UIAction actionWithTitle:[NSString stringWithFormat:@"业务自定义 - %@", itemTitle] image:[UIImage systemImageNamed:@"wand.and.stars"] identifier:nil handler:^(UIAction *action) {
                            [QMUITips showWithText:[NSString stringWithFormat:@"点击了自定义菜单项「%@」", itemTitle] inView:weakSelf.view hideAfterDelay:1.2];
                        }];
                        completion(@[action]);
                    }];
                    [groups addObject:group];
                }
                self.navigationItem.trailingItemGroups = groups.copy;
            }
            break;
        }
        case QDOverflowModeRepresentativeItem: {
            if (@available(iOS 16.0, *)) {
                // 把这些 item 装进同一个 group，并给 group 一个 representativeItem。
                // 横向导航栏下空间不足时，系统会把整个 group 折叠成这个 representativeItem（而不是收进系统的 "..."），
                // 而 representativeItem 只要有 target-action，点击就走业务自己的 action，于是可以弹任意 UI；
                // 此时 group.barButtonItems 天然就是「被折叠进去的那批 item」，连反查都不用。
                // 注意：Duo 竖栏那条链路会忽略 representativeItem，仍然走系统的 "..."（isDisplayingRepresentativeItem 为 NO）。
                UIBarButtonItem *representativeItem = [UIBarButtonItem qmui_itemWithImage:[UIImage systemImageNamed:@"ellipsis"] target:self action:@selector(handleRepresentativeItemEvent:)];
                representativeItem.title = @"更多";
                AddAccessibilityLabel(representativeItem, @"更多");
                self.representativeGroup = [[UIBarButtonItemGroup alloc] initWithBarButtonItems:self.demoItems representativeItem:representativeItem];
                self.navigationItem.trailingItemGroups = @[self.representativeGroup];
            }
            break;
        }
    }
    [self updateStatusLabel];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    // "..." 是布局之后才出现的，所以接管动作和状态刷新都放在这里（内部做了幂等判断）
    [self takeOverSystemOverflowItemIfNeeded];
    [self updateStatusLabel];
}

/// 接管系统自己造的那个 "..." item
- (void)takeOverSystemOverflowItemIfNeeded {
    if (self.mode != QDOverflowModeTakeOverSystemItem && self.mode != QDOverflowModeSystemItemPrimaryAction && self.mode != QDOverflowModeReuseSystemMenu) return;

    UIBarButtonItem *overflowItem = [self systemOverflowItem];
    if (!overflowItem || overflowItem == self.takenOverOverflowItem) return;
    self.takenOverOverflowItem = overflowItem;

    if (self.mode == QDOverflowModeReuseSystemMenu) {
        // 把系统合成好的那批 UIAction 读出来，拼进业务自己的 UIMenu 再设置回去。
        // 这样既保留了系统菜单的交互，又能自由地增删改排序、分组、加标题。
        self.originalMenuDescription = [self descriptionOfMenu:overflowItem.menu];
        NSArray<UIMenuElement *> *systemElements = QDExpandedElementsOfMenu(overflowItem.menu);
        NSMutableArray<UIMenuElement *> *children = [NSMutableArray array];
        [children addObject:[UIAction actionWithTitle:@"业务插进来的第一项" image:[UIImage systemImageNamed:@"wand.and.stars"] identifier:nil handler:^(UIAction *action) {
            [QMUITips showWithText:@"点击了业务插进来的项" inView:self.view hideAfterDelay:1.2];
        }]];
        // 系统那批 UIAction 直接复用，点击后仍会正常触发原 UIBarButtonItem 的 target-action
        [children addObjectsFromArray:systemElements];
        overflowItem.menu = [UIMenu menuWithTitle:[NSString stringWithFormat:@"系统收纳了 %@ 项", @(systemElements.count)] children:children.copy];
        return;
    }

    if (self.mode == QDOverflowModeTakeOverSystemItem) {
        // menu 必须清掉，否则点击仍然走系统菜单（item 上的 menu 优先级高于 target-action）
        overflowItem.menu = nil;
        overflowItem.target = self;
        overflowItem.action = @selector(handleSystemOverflowItemEvent:);
    } else {
        // 保留 menu 的同时设置 primaryAction：实测系统会把 item 从 menuOnTouchDown 改成 menuOnLongPress，
        // 即点击走 primaryAction、长按才弹系统菜单
        __weak __typeof(self)weakSelf = self;
        overflowItem.primaryAction = [UIAction actionWithTitle:@"" image:overflowItem.image identifier:nil handler:^(UIAction *action) {
            [weakSelf handleSystemOverflowItemEvent:nil];
        }];
    }
}

#pragma mark - 事件

- (void)handleDemoItemEvent:(UIBarButtonItem *)item {
    [QMUITips showWithText:[NSString stringWithFormat:@"点击了「%@」", item.title] inView:self.view hideAfterDelay:1.2];
}

- (void)handleRepresentativeItemEvent:(UIBarButtonItem *)item {
    NSArray<UIBarButtonItem *> *collapsedItems = self.representativeGroup.isDisplayingRepresentativeItem ? self.representativeGroup.barButtonItems : @[];
    [self showCustomPanelWithItems:collapsedItems];
}

- (void)handleSystemOverflowItemEvent:(UIBarButtonItem *)item {
    [self showCustomPanelWithItems:[self collapsedDemoItems]];
}

/// 系统即将构建 overflow 菜单（即用户点开了 "..."）
- (void)handleOverflowMenuWillBuild {
    __weak __typeof(self)weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        NSArray<UIBarButtonItem *> *collapsedItems = [weakSelf collapsedDemoItems];
        NSString *text = collapsedItems.count ? [[collapsedItems valueForKey:@"title"] componentsJoinedByString:@"、"] : @"无";
        [QMUITips showWithText:[NSString stringWithFormat:@"菜单正在构建，当前收纳了：%@", text] inView:weakSelf.view hideAfterDelay:2];
    });
}

/// 业务自己构造的面板，内容就是被收纳起来的那些 item
- (void)showCustomPanelWithItems:(NSArray<UIBarButtonItem *> *)items {
    if (!items.count) {
        [QMUITips showInfo:@"当前没有按钮被收纳" inView:self.view hideAfterDelay:1.5];
        return;
    }
    NSMutableArray<QMUIMoreOperationItemView *> *itemViews = [NSMutableArray array];
    for (UIBarButtonItem *item in items) {
        [itemViews addObject:[QMUIMoreOperationItemView itemViewWithImage:item.image title:item.title handler:^(QMUIMoreOperationController *moreOperationController, QMUIMoreOperationItemView *itemView) {
            [moreOperationController hideToBottom];
            [self handleDemoItemEvent:item];
        }]];
    }
    QMUIMoreOperationController *moreOperationController = [[QMUIMoreOperationController alloc] init];
    moreOperationController.items = @[itemViews.copy];
    [moreOperationController showFromBottom];
}

#pragma mark - 感知「哪些 item 被收纳了」

/// 系统构建 overflow 菜单时，由 menuRepresentation 的 provider 回调过来，逐个汇总后统一提示
- (void)markItemTitleCollapsedIntoMenu:(NSString *)title {
    if (!self.buildingMenuItemTitles) {
        self.buildingMenuItemTitles = [NSMutableArray array];
        // provider 是逐个同步回调的，下一个 runloop 再统一汇总
        __weak __typeof(self)weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            NSArray<NSString *> *titles = weakSelf.buildingMenuItemTitles.copy;
            weakSelf.buildingMenuItemTitles = nil;
            if (titles.count) {
                [QMUITips showWithText:[NSString stringWithFormat:@"menuRepresentation 感知到收纳了：%@", [titles componentsJoinedByString:@"、"]] inView:weakSelf.view hideAfterDelay:2];
            }
            [weakSelf updateStatusLabel];
        });
    }
    [self.buildingMenuItemTitles addObject:title];
}

/// 导航栏（含 Duo 竖栏）里所有按钮视图。竖栏不在 UINavigationBar 层级内，所以要从 window 开始找
- (NSArray<UIView *> *)allBarButtonViews {
    NSMutableArray<UIView *> *result = [NSMutableArray array];
    UIView *root = self.view.window ?: self.navigationController.navigationBar;
    QDCollectViewsWithClassName(root, QDButtonBarButtonClassName(), result);
    return result.copy;
}

/// 当前真正显示出来的 demo item（没出现在这里的，就是被收纳进 "..." 或被折叠了）
- (NSArray<UIBarButtonItem *> *)visibleDemoItems {
    NSMutableArray<UIBarButtonItem *> *result = [NSMutableArray array];
    for (UIView *button in [self allBarButtonViews]) {
        NSMutableArray<UIBarButtonItem *> *items = [NSMutableArray array];
        QDCollectBarButtonItems(button, 4, items, [NSMutableSet set]);
        for (UIBarButtonItem *item in items) {
            if ([self.demoItems containsObject:item]) [result addObject:item];
        }
    }
    return result.copy;
}

- (NSArray<UIBarButtonItem *> *)collapsedDemoItems {
    NSMutableArray<UIBarButtonItem *> *result = [self.demoItems mutableCopy];
    [result removeObjectsInArray:[self visibleDemoItems]];
    return result.copy;
}

/// 系统自己造的那个 "..." item：它不属于业务创建的任何 item，且图片是 ellipsis
- (UIBarButtonItem *)systemOverflowItem {
    for (UIView *button in [self allBarButtonViews]) {
        NSMutableArray<UIBarButtonItem *> *items = [NSMutableArray array];
        QDCollectBarButtonItems(button, 4, items, [NSMutableSet set]);
        for (UIBarButtonItem *item in items) {
            if ([self.demoItems containsObject:item]) continue;
            // 没有公开 API 能判断「这个 image 是不是 ellipsis 符号」，demo 里用 description 粗略识别，
            // 顺便可以把返回按钮等其他系统 item 排除掉
            if ([item.image.description containsString:@"ellipsis"]) return item;
        }
    }
    return nil;
}

/// 当前是不是 iPhone Duo 的竖栏形态
- (BOOL)isFloatingBarLayout {
    NSMutableArray<UIView *> *containers = [NSMutableArray array];
    UIView *root = self.view.window;
    if (!root) return NO;
    QDCollectViewsWithClassName(root, QDFloatingBarContainerViewClassName(), containers);
    for (UIView *container in containers) {
        NSMutableArray<UIView *> *buttons = [NSMutableArray array];
        QDCollectViewsWithClassName(container, QDButtonBarButtonClassName(), buttons);
        if (buttons.count) return YES;
    }
    return NO;
}

- (NSString *)descriptionOfMenu:(UIMenu *)menu {
    if (!menu) return @"(没有 \"...\"，无 menu)";
    NSInteger deferredCount = 0;
    for (UIMenuElement *child in menu.children) {
        if ([child isKindOfClass:UIDeferredMenuElement.class]) deferredCount++;
    }
    return [NSString stringWithFormat:@"能读到 UIMenu 对象，children %@ 个（未展开的占位 %@ 个），手动展开后 %@ 个",
            @(menu.children.count), @(deferredCount), @(QDExpandedElementsOfMenu(menu).count)];
}

- (void)updateStatusLabel {
    BOOL overflowButtonVisible = NO;
    if (@available(iOS 16.0, *)) {
        // 公开 API：overflow 按钮存在时才有值（返回的是一个 popover 锚点，也可以用它来弹业务自己的 popover）
        overflowButtonVisible = self.navigationItem.overflowPresentationSource != nil;
    }
    NSArray<UIBarButtonItem *> *collapsedItems = [self collapsedDemoItems];
    NSString *collapsedText = collapsedItems.count ? [[collapsedItems valueForKey:@"title"] componentsJoinedByString:@"、"] : @"无";
    NSString *modeText = @[@"系统默认",
                           @"additionalOverflowItems",
                           @"menuRepresentation",
                           @"representativeItem",
                           @"menu = nil + action",
                           @"primaryAction",
                           @"读出系统 menu 并复用"][self.mode];

    // 顺带展示「能不能拿到那个 UIMenu」：公开属性能拿到对象，但 children 只有一个未展开的占位
    NSString *menuText = self.originalMenuDescription ?: [self descriptionOfMenu:[self systemOverflowItem].menu];

    self.statusLabel.text = [NSString stringWithFormat:
                             @"当前模式：%@\n"
                             @"导航栏形态：%@\n"
                             @"系统 \"...\" 是否出现：%@（overflowPresentationSource %@ nil）\n"
                             @"被收纳的按钮：%@\n"
                             @"系统 overflow item 的 menu：%@\n\n"
                             @"旋转屏幕、或在 iPhone Duo 上拖动窗口宽度，可以看到收纳数量实时变化。iOS 26 以下不会自动收纳。",
                             modeText,
                             [self isFloatingBarLayout] ? @"竖栏（iPhone Duo）" : [NSString stringWithFormat:@"横向导航栏（宽 %.0fpt）", CGRectGetWidth(self.navigationController.navigationBar.bounds)],
                             overflowButtonVisible ? @"是" : @"否",
                             overflowButtonVisible ? @"!=" : @"==",
                             collapsedText,
                             menuText];

    UIEdgeInsets padding = UIEdgeInsetsMake(16, 16, 16, 16);
    CGFloat limitWidth = CGRectGetWidth(self.tableView.bounds) - UIEdgeInsetsGetHorizontalValue(padding);
    if (limitWidth <= 0) return;
    CGSize size = [self.statusLabel sizeThatFits:CGSizeMake(limitWidth, CGFLOAT_MAX)];
    self.statusLabel.frame = CGRectMake(padding.left, padding.top, limitWidth, size.height);
    CGFloat headerHeight = size.height + UIEdgeInsetsGetVerticalValue(padding);
    UIView *header = self.tableView.tableHeaderView;
    if (!CGSizeEqualToSize(header.bounds.size, CGSizeMake(CGRectGetWidth(self.tableView.bounds), headerHeight))) {
        header.frame = CGRectMake(0, 0, CGRectGetWidth(self.tableView.bounds), headerHeight);
        self.tableView.tableHeaderView = header;// 重新赋值才会生效
    }
}

@end
