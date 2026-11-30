//
//  QDTabAPIViewController.m
//  qmuidemo
//
//  Created by molice on 2026/11/5.
//  Copyright © 2026 QMUI Team. All rights reserved.
//

#import "QDTabAPIViewController.h"

typedef NS_ENUM(NSUInteger, QDTabAPIStyle) {
    QDTabAPIStyleLegacy,    // viewControllers + UITabBarItem
    QDTabAPIStyleTab,       // tabs（内容与 Legacy 等价，便于逐像素对比）
    QDTabAPIStyleTabGroup,  // tabs + UITabGroup + UISearchTab
};

static NSString *QDTabAPIStyleName(QDTabAPIStyle style) {
    switch (style) {
        case QDTabAPIStyleLegacy: return @"viewControllers + UITabBarItem";
        case QDTabAPIStyleTab: return @"tabs（UITab）";
        case QDTabAPIStyleTabGroup: return @"tabs + UITabGroup + UISearchTab";
    }
}

#pragma mark - 子页面：在内容区展示运行时状态

/// 状态展示在内容区中央，而不是页面顶部或底部，这样无论系统把 tabBar 放在底部（iPhone）
/// 还是顶部（iPad）、或者额外展示 sidebar，都不会被遮挡。
@interface QDTabAPIContentViewController : QMUICommonViewController

@property(nonatomic, copy) NSString *displayName;
@property(nonatomic, assign) QDTabAPIStyle style;
@property(nonatomic, weak) UITabBarController *observedTabBarController;
@property(nonatomic, copy) void (^didTouchCloseBlock)(void);
@end

@interface QDTabAPIContentViewController ()
@property(nonatomic, strong) UILabel *nameLabel;
@property(nonatomic, strong) UILabel *stateLabel;
@property(nonatomic, strong) QMUIButton *closeButton;
@end

@implementation QDTabAPIContentViewController

- (void)initSubviews {
    [super initSubviews];

    self.nameLabel = [[UILabel alloc] qmui_initWithFont:UIFontBoldMake(20) textColor:UIColor.qd_titleTextColor];
    self.nameLabel.textAlignment = NSTextAlignmentCenter;
    self.nameLabel.numberOfLines = 0;
    self.nameLabel.text = self.displayName;// displayName 可能在 initSubviews 之前就被赋值，这里补一次
    [self.view addSubview:self.nameLabel];

    self.stateLabel = [[UILabel alloc] qmui_initWithFont:CodeFontMake(11) textColor:UIColor.qd_descriptionTextColor];
    self.stateLabel.numberOfLines = 0;
    [self.view addSubview:self.stateLabel];

    self.closeButton = [QDUIHelper generateLightBorderedButton];
    [self.closeButton setTitle:@"关闭" forState:UIControlStateNormal];
    [self.closeButton addTarget:self action:@selector(handleCloseButtonEvent) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.closeButton];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    // tabBar 的 items 由系统异步生成，viewDidLoad 时读不到，这里刷新一次
    [self updateStateLabel];
}

- (void)updateStateLabel {
    UITabBarController *tabBarController = self.observedTabBarController;
    if (!tabBarController) return;

    NSMutableString *text = [NSMutableString string];
    [text appendFormat:@"搭建方式：%@\n\n", QDTabAPIStyleName(self.style)];
    [text appendFormat:@"viewControllers.count = %@\n", @(tabBarController.viewControllers.count)];

    if (@available(iOS 18.0, *)) {
        [text appendFormat:@"tabs.count = %@\n", @(tabBarController.tabs.count)];
        [text appendFormat:@"selectedTab.identifier = %@\n", tabBarController.selectedTab.identifier ?: @"(nil)"];
    }

    // 重点：无论用哪种数据源，tabBar 实例与它的 items 都一直存在
    NSArray<NSString *> *itemTitles = [tabBarController.tabBar.items qmui_mapWithBlock:^id(UITabBarItem *item, NSInteger index) {
        return item.title ?: @"(nil)";
    }];
    [text appendFormat:@"\ntabBar = %@\ntabBar.items = [%@]\n", NSStringFromClass(tabBarController.tabBar.class), [itemTitles componentsJoinedByString:@", "]];

    if (@available(iOS 18.0, *)) {
        [text appendFormat:@"\nmode = %@\n", tabBarController.mode == UITabBarControllerModeTabSidebar ? @"TabSidebar" : (tabBarController.mode == UITabBarControllerModeTabBar ? @"TabBar" : @"Automatic")];
        [text appendFormat:@"sidebar.isHidden = %@", tabBarController.sidebar.isHidden ? @"YES" : @"NO"];
        if (self.traitCollection.horizontalSizeClass == UIUserInterfaceSizeClassCompact) {
            [text appendString:@"\n（compact 宽度下 sidebar 不可用，UITabGroup 会退化为单个 tab）"];
        }
    }

    self.stateLabel.text = text;
    [self.view setNeedsLayout];
}

- (void)handleCloseButtonEvent {
    if (self.didTouchCloseBlock) {
        self.didTouchCloseBlock();
    }
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];

    UIEdgeInsets safeAreaInsets = self.view.safeAreaInsets;
    CGFloat contentMinX = 20 + safeAreaInsets.left;
    CGFloat contentWidth = CGRectGetWidth(self.view.bounds) - contentMinX - (20 + safeAreaInsets.right);

    self.nameLabel.frame = CGRectMake(contentMinX, 0, contentWidth, QMUIViewSelfSizingHeight);
    self.stateLabel.frame = CGRectMake(contentMinX, CGRectGetMaxY(self.nameLabel.frame) + 20, contentWidth, QMUIViewSelfSizingHeight);
    self.closeButton.frame = CGRectMake(contentMinX, CGRectGetMaxY(self.stateLabel.frame) + 24, contentWidth, CGRectGetHeight(self.closeButton.frame));

    // 整体垂直居中
    CGFloat totalHeight = CGRectGetMaxY(self.closeButton.frame);
    CGFloat offsetY = CGFloatGetCenter(CGRectGetHeight(self.view.bounds), totalHeight);
    for (UIView *subview in @[self.nameLabel, self.stateLabel, self.closeButton]) {
        subview.frame = CGRectSetY(subview.frame, CGRectGetMinY(subview.frame) + offsetY);
    }
}

- (void)setDisplayName:(NSString *)displayName {
    _displayName = displayName;
    self.nameLabel.text = displayName;
    [self.view setNeedsLayout];
}

@end

#pragma mark - 主页面

@interface QDTabAPIViewController ()

@property(nonatomic, strong) UIScrollView *scrollView;
@property(nonatomic, strong) UILabel *tipsLabel;
@property(nonatomic, strong) NSArray<QMUIButton *> *buttons;
@end

@implementation QDTabAPIViewController

- (void)initSubviews {
    [super initSubviews];

    self.scrollView = [[UIScrollView alloc] init];
    self.scrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    [self.view addSubview:self.scrollView];

    self.tipsLabel = [[UILabel alloc] init];
    self.tipsLabel.numberOfLines = 0;
    self.tipsLabel.attributedText = ({
        NSString *text = @"UITab（iOS 18）替换的是 UITabBarController 的数据源，而不是 UITabBar 这个渲染层：\n\n1. tabs 与 viewControllers 互斥，后设置的生效，另一个会变成空数组；\n2. 无论用哪种写法，tabBarController.tabBar 实例和它的 items 都照常存在，QMUI 对 UITabBar/UITabBarItem 的扩展依然有效；\n3. UITab 用 identifier 标识，view controller 由 viewControllerProvider 懒加载，不再依附于 view controller；\n4. UITab 会自动把 SF Symbols 换成 fill 变体，传统写法则保持你传入的描边样式；\n5. UITabGroup 在 compact 宽度（iPhone）下退化为单个 tab，只有 regular 宽度（iPad）才会展示 sidebar。\n\n下面三个按钮会各自全屏打开一个 UITabBarController。之所以用全屏 present 而不是嵌在本页里，是因为 iPad 上系统会把 tab bar 浮在顶部并自行接管 safe area，嵌套时布局会和外层导航栏打架。";
        NSMutableAttributedString *attributedString = [[NSMutableAttributedString alloc] initWithString:text attributes:@{NSFontAttributeName: UIFontMake(12), NSForegroundColorAttributeName: UIColor.qd_descriptionTextColor, NSParagraphStyleAttributeName: [NSMutableParagraphStyle qmui_paragraphStyleWithLineHeight:20]}];
        NSDictionary *codeAttributes = CodeAttributes(12);
        [attributedString.string enumerateCodeStringUsingBlock:^(NSString *codeString, NSRange codeRange) {
            [attributedString addAttributes:codeAttributes range:codeRange];
        }];
        attributedString;
    });
    [self.scrollView addSubview:self.tipsLabel];

    NSMutableArray<QMUIButton *> *buttons = [NSMutableArray array];
    for (QDTabAPIStyle style = QDTabAPIStyleLegacy; style <= QDTabAPIStyleTabGroup; style++) {
        QMUIButton *button = [QDUIHelper generateLightBorderedButton];
        [button setTitle:QDTabAPIStyleName(style) forState:UIControlStateNormal];
        button.tag = style;
        [button addTarget:self action:@selector(handleStyleButtonEvent:) forControlEvents:UIControlEventTouchUpInside];
        [self.scrollView addSubview:button];
        [buttons addObject:button];
    }
    self.buttons = buttons.copy;
}

- (void)handleStyleButtonEvent:(QMUIButton *)button {
    QDTabAPIStyle style = button.tag;
    UITabBarController *tabBarController = [self generateTabBarControllerWithStyle:style];
    tabBarController.modalPresentationStyle = UIModalPresentationFullScreen;
    [self presentViewController:tabBarController animated:YES completion:nil];
}

#pragma mark - 搭建 UITabBarController

- (UITabBarController *)generateTabBarControllerWithStyle:(QDTabAPIStyle)style {
    UITabBarController *tabBarController = [[UITabBarController alloc] init];
    switch (style) {
        case QDTabAPIStyleLegacy:
            [self setupLegacyStyleForTabBarController:tabBarController];
            break;
        case QDTabAPIStyleTab:
            [self setupTabStyleForTabBarController:tabBarController];
            break;
        case QDTabAPIStyleTabGroup:
            [self setupTabGroupStyleForTabBarController:tabBarController];
            break;
    }
    return tabBarController;
}

static NSArray<NSString *> *QDTabAPITitles(void) {
    return @[@"消息", @"文档", @"通讯录", @"我"];
}

static NSArray<NSString *> *QDTabAPISymbols(void) {
    // 官方建议传 outline（描边）变体，由系统按上下文决定要不要换成 fill
    return @[@"bubble.left", @"folder", @"person.2", @"person.crop.circle"];
}

- (QDTabAPIContentViewController *)generateContentViewControllerWithName:(NSString *)name style:(QDTabAPIStyle)style {
    QDTabAPIContentViewController *viewController = [[QDTabAPIContentViewController alloc] init];
    viewController.displayName = name;
    viewController.style = style;
    viewController.didTouchCloseBlock = ^{
        [self dismissViewControllerAnimated:YES completion:nil];
    };
    return viewController;
}

/// 写法一：传统的 viewControllers + UITabBarItem，标签依附在 view controller 上
- (void)setupLegacyStyleForTabBarController:(UITabBarController *)tabBarController {
    NSMutableArray<UIViewController *> *viewControllers = [NSMutableArray array];
    [QDTabAPITitles() enumerateObjectsUsingBlock:^(NSString *title, NSUInteger idx, BOOL *stop) {
        QDTabAPIContentViewController *viewController = [self generateContentViewControllerWithName:title style:QDTabAPIStyleLegacy];
        viewController.observedTabBarController = tabBarController;
        viewController.tabBarItem = [[UITabBarItem alloc] initWithTitle:title image:[UIImage systemImageNamed:QDTabAPISymbols()[idx]] tag:idx];
        [viewControllers addObject:viewController];
    }];
    tabBarController.viewControllers = viewControllers;
}

/// 写法二：UITab，标签独立于 view controller，view controller 由 provider 懒加载
- (void)setupTabStyleForTabBarController:(UITabBarController *)tabBarController {
    if (@available(iOS 18.0, *)) {
        __weak __typeof(self)weakSelf = self;
        __weak __typeof(tabBarController)weakTabBarController = tabBarController;
        NSMutableArray<UITab *> *tabs = [NSMutableArray array];
        [QDTabAPITitles() enumerateObjectsUsingBlock:^(NSString *title, NSUInteger idx, BOOL *stop) {
            UITab *tab = [[UITab alloc] initWithTitle:title
                                                image:[UIImage systemImageNamed:QDTabAPISymbols()[idx]]
                                           identifier:[NSString stringWithFormat:@"qd.tab.%@", @(idx)]
                               viewControllerProvider:^UIViewController *(__kindof UITab *tab) {
                // 只有真正要显示时才会走到这里，这是与写法一最大的结构性差异
                QDTabAPIContentViewController *viewController = [weakSelf generateContentViewControllerWithName:title style:QDTabAPIStyleTab];
                viewController.observedTabBarController = weakTabBarController;
                return viewController;
            }];
            [tabs addObject:tab];
        }];
        tabBarController.tabs = tabs;
    } else {
        [self setupLegacyStyleForTabBarController:tabBarController];
    }
}

/// 写法三：UITabGroup + UISearchTab。iPad 上会额外提供 sidebar，iPhone 上分组会退化为单个 tab
- (void)setupTabGroupStyleForTabBarController:(UITabBarController *)tabBarController {
    if (@available(iOS 18.0, *)) {
        __weak __typeof(self)weakSelf = self;
        __weak __typeof(tabBarController)weakTabBarController = tabBarController;

        UIViewController *(^contentProvider)(NSString *) = ^UIViewController *(NSString *name) {
            QDTabAPIContentViewController *viewController = [weakSelf generateContentViewControllerWithName:name style:QDTabAPIStyleTabGroup];
            viewController.observedTabBarController = weakTabBarController;
            return viewController;
        };

        UITab *messageTab = [[UITab alloc] initWithTitle:@"消息"
                                                   image:[UIImage systemImageNamed:@"bubble.left"]
                                              identifier:@"qd.group.message"
                                  viewControllerProvider:^UIViewController *(__kindof UITab *tab) {
            return contentProvider(@"消息");
        }];

        NSArray<NSString *> *childTitles = @[@"全部文档", @"我的收藏", @"最近删除"];
        NSArray<NSString *> *childSymbols = @[@"doc.text", @"star", @"trash"];
        NSMutableArray<UITab *> *children = [NSMutableArray array];
        [childTitles enumerateObjectsUsingBlock:^(NSString *title, NSUInteger idx, BOOL *stop) {
            [children addObject:[[UITab alloc] initWithTitle:title
                                                       image:[UIImage systemImageNamed:childSymbols[idx]]
                                                  identifier:[NSString stringWithFormat:@"qd.group.doc.%@", @(idx)]
                                      viewControllerProvider:^UIViewController *(__kindof UITab *tab) {
                return contentProvider(title);
            }]];
        }];

        UITabGroup *documentGroup = [[UITabGroup alloc] initWithTitle:@"文档"
                                                                image:[UIImage systemImageNamed:@"folder"]
                                                           identifier:@"qd.group.document"
                                                             children:children
                                               viewControllerProvider:^UIViewController *(__kindof UITab *tab) {
            return contentProvider(@"文档（分组自身）");
        }];
        documentGroup.allowsReordering = YES;
        documentGroup.sidebarActions = @[[UIAction actionWithTitle:@"刷新" image:[UIImage systemImageNamed:@"arrow.clockwise"] identifier:nil handler:^(__kindof UIAction *action) {
            [QMUITips showSucceed:@"点击了 sidebarActions" inView:weakTabBarController.view hideAfterDelay:1.2];
        }]];

        // 允许用户在 sidebar 的编辑态里隐藏它，用于演示自定义能力
        UITab *optionalTab = [[UITab alloc] initWithTitle:@"通讯录"
                                                    image:[UIImage systemImageNamed:@"person.2"]
                                               identifier:@"qd.group.contact"
                                   viewControllerProvider:^UIViewController *(__kindof UITab *tab) {
            return contentProvider(@"通讯录");
        }];
        optionalTab.allowsHiding = YES;

        UISearchTab *searchTab = [[UISearchTab alloc] initWithViewControllerProvider:^UIViewController *(__kindof UITab *tab) {
            return contentProvider(@"搜索");
        }];
        searchTab.preferredPlacement = UITabPlacementPinned;

        tabBarController.tabs = @[messageTab, documentGroup, optionalTab, searchTab];
        // 只要 tabs 里有 UITabGroup，regular 宽度下系统就会自动同时提供 tab bar 与 sidebar，
        // 这里显式声明只是为了让意图更清楚；compact 宽度（iPhone）下该设置不生效。
        tabBarController.mode = UITabBarControllerModeTabSidebar;
    } else {
        [self setupLegacyStyleForTabBarController:tabBarController];
    }
}

#pragma mark - 布局

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];

    UIEdgeInsets safeAreaInsets = self.view.safeAreaInsets;
    CGFloat contentMinX = 16 + safeAreaInsets.left;
    CGFloat contentWidth = CGRectGetWidth(self.view.bounds) - contentMinX - (16 + safeAreaInsets.right);

    self.scrollView.frame = CGRectMake(0, self.qmui_navigationBarMaxYInViewCoordinator, CGRectGetWidth(self.view.bounds), CGRectGetHeight(self.view.bounds) - self.qmui_navigationBarMaxYInViewCoordinator);

    CGFloat minY = 20;
    self.tipsLabel.frame = CGRectMake(contentMinX, minY, contentWidth, QMUIViewSelfSizingHeight);
    minY = CGRectGetMaxY(self.tipsLabel.frame) + 24;

    for (QMUIButton *button in self.buttons) {
        button.frame = CGRectMake(contentMinX, minY, contentWidth, CGRectGetHeight(button.frame));
        minY = CGRectGetMaxY(button.frame) + 12;
    }

    self.scrollView.contentSize = CGSizeMake(contentWidth, minY + 20 + safeAreaInsets.bottom);
}

@end
