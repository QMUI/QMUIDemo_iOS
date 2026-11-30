//
//  QDLiquidGlassControlsViewController.m
//  qmuidemo
//
//  Created by molice on 2026/11/5.
//  Copyright © 2026 QMUI Team. All rights reserved.
//

#import "QDLiquidGlassControlsViewController.h"

typedef NS_ENUM(NSUInteger, QDGlassBackgroundType) {
    QDGlassBackgroundTypePhoto,     // 照片，最能体现玻璃的折射与取色
    QDGlassBackgroundTypeText,      // 密集文字，用于检查前景内容的可读性
    QDGlassBackgroundTypeColorGrid, // 彩色网格，高对比边界最能暴露玻璃边缘的畸变
    QDGlassBackgroundTypeWhite,
    QDGlassBackgroundTypeBlack,
};

@interface QDLiquidGlassControlsViewController ()

// 背景层
@property(nonatomic, strong) UIScrollView *backgroundScrollView;
@property(nonatomic, strong) UIView *backgroundContentView;
@property(nonatomic, assign) QDGlassBackgroundType backgroundType;

// 被测控件层
@property(nonatomic, strong) UIVisualEffectView *customGlassView;// 自绘玻璃，作为与系统控件对比的参照
@property(nonatomic, strong) UILabel *environmentLabel;
@property(nonatomic, strong) UISearchBar *searchBar;
@property(nonatomic, strong) UISegmentedControl *segmentedControl;
@property(nonatomic, strong) NSArray<UIButton *> *glassButtons;
@property(nonatomic, strong) UISlider *slider;
@property(nonatomic, strong) UIToolbar *toolbar;
@property(nonatomic, strong) UITabBar *tabBar;
@end

@implementation QDLiquidGlassControlsViewController

- (void)didInitialize {
    [super didInitialize];
    self.backgroundType = QDGlassBackgroundTypePhoto;
}

#pragma mark - 初始化

- (void)initSubviews {
    [super initSubviews];

    [self initBackgroundViews];
    [self initCustomGlassView];
    [self initSystemControls];
}

- (void)initBackgroundViews {
    self.backgroundScrollView = [[UIScrollView alloc] init];
    self.backgroundScrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    self.backgroundScrollView.showsVerticalScrollIndicator = NO;
    [self.view addSubview:self.backgroundScrollView];

    self.backgroundContentView = [[UIView alloc] init];
    [self.backgroundScrollView addSubview:self.backgroundContentView];

    [self reloadBackgroundContent];
}

/// 自绘一条 UIGlassEffect 胶囊，放在最上面作为参照，方便和下方的系统控件对比材质差异
- (void)initCustomGlassView {
    UIVisualEffect *effect = nil;
#ifdef IOS26_SDK_ALLOWED
    if (@available(iOS 26.0, *)) {
        effect = [UIGlassEffect effectWithStyle:UIGlassEffectStyleRegular];
    }
#endif
    if (!effect) {
        effect = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial];
    }
    self.customGlassView = [[UIVisualEffectView alloc] initWithEffect:effect];
    BOOL capsuleApplied = NO;
#ifdef IOS26_SDK_ALLOWED
    if (@available(iOS 26.0, *)) {
        self.customGlassView.cornerConfiguration = UICornerConfiguration.capsuleConfiguration;
        capsuleApplied = YES;
    }
#endif
    if (!capsuleApplied) {
        self.customGlassView.layer.cornerRadius = 22;
        self.customGlassView.clipsToBounds = YES;
    }
    [self.view addSubview:self.customGlassView];

    self.environmentLabel = [[UILabel alloc] qmui_initWithFont:UIFontMake(12) textColor:UIColor.qd_titleTextColor];
    self.environmentLabel.textAlignment = NSTextAlignmentCenter;
    self.environmentLabel.adjustsFontSizeToFitWidth = YES;
    self.environmentLabel.minimumScaleFactor = .8;
    self.environmentLabel.text = [NSString stringWithFormat:@"自绘 UIGlassEffect · IS_LIQUID_GLASS = %@ · iOS %@", IS_LIQUID_GLASS ? @"YES" : @"NO", UIDevice.currentDevice.systemVersion];
    [self.customGlassView.contentView addSubview:self.environmentLabel];
}

- (void)initSystemControls {
    self.searchBar = [[UISearchBar alloc] init];
    self.searchBar.placeholder = @"UISearchBar";
    self.searchBar.backgroundImage = [UIImage new];// 去掉默认的不透明背景，否则看不到玻璃下的内容
    [self.view addSubview:self.searchBar];

    self.segmentedControl = [[UISegmentedControl alloc] initWithItems:@[@"UISegmented", @"Control", @"外观"]];
    self.segmentedControl.selectedSegmentIndex = 0;
    [self.view addSubview:self.segmentedControl];

    self.glassButtons = @[[self generateGlassButtonWithKind:0],
                          [self generateGlassButtonWithKind:1],
                          [self generateGlassButtonWithKind:2],
                          [self generateGlassButtonWithKind:3]];
    [self.glassButtons enumerateObjectsUsingBlock:^(UIButton *button, NSUInteger idx, BOOL *stop) {
        [self.view addSubview:button];
    }];

    self.slider = [[UISlider alloc] init];
    self.slider.value = .6;
    [self.view addSubview:self.slider];

    self.toolbar = [[UIToolbar alloc] init];
    self.toolbar.items = [self generateToolbarItems];
    [self.view addSubview:self.toolbar];

    self.tabBar = [[UITabBar alloc] init];
    self.tabBar.items = @[[self tabBarItemWithTitle:@"UITabBar" systemImage:@"square.grid.2x2" tag:0],
                          [self tabBarItemWithTitle:@"选中态" systemImage:@"sparkles" tag:1],
                          [self tabBarItemWithTitle:@"折射" systemImage:@"drop" tag:2],
                          [self tabBarItemWithTitle:@"更多" systemImage:@"ellipsis" tag:3]];
    self.tabBar.selectedItem = self.tabBar.items.firstObject;
    [self.view addSubview:self.tabBar];
}

/// kind: 0 glass、1 prominentGlass、2 clearGlass、3 prominentClearGlass
- (UIButton *)generateGlassButtonWithKind:(NSInteger)kind {
    UIButtonConfiguration *configuration = nil;
    NSString *title = nil;
#ifdef IOS26_SDK_ALLOWED
    if (@available(iOS 26.0, *)) {
        switch (kind) {
            case 0: configuration = UIButtonConfiguration.glassButtonConfiguration; title = @"glass"; break;
            case 1: configuration = UIButtonConfiguration.prominentGlassButtonConfiguration; title = @"prominentGlass"; break;
            case 2: configuration = UIButtonConfiguration.clearGlassButtonConfiguration; title = @"clearGlass"; break;
            default: configuration = UIButtonConfiguration.prominentClearGlassButtonConfiguration; title = @"prominentClearGlass"; break;
        }
    }
#endif
    if (!configuration) {
        // iOS 26 以下没有玻璃按钮，用观感最接近的几种 configuration 兜底，标题也标明实际用的是什么
        switch (kind) {
            case 0: configuration = UIButtonConfiguration.grayButtonConfiguration; title = @"gray(fallback)"; break;
            case 1: configuration = UIButtonConfiguration.filledButtonConfiguration; title = @"filled(fallback)"; break;
            case 2: configuration = UIButtonConfiguration.plainButtonConfiguration; title = @"plain(fallback)"; break;
            default: configuration = UIButtonConfiguration.tintedButtonConfiguration; title = @"tinted(fallback)"; break;
        }
    }
    configuration.title = title;
    configuration.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey, id> *(NSDictionary<NSAttributedStringKey, id> *incoming) {
        NSMutableDictionary *result = incoming.mutableCopy;
        result[NSFontAttributeName] = UIFontMake(13);
        return result.copy;
    };
    return [UIButton buttonWithConfiguration:configuration primaryAction:nil];
}

- (NSArray<UIBarButtonItem *> *)generateToolbarItems {
    UIBarButtonItem *(^item)(NSString *, SEL) = ^UIBarButtonItem *(NSString *systemImageName, SEL action) {
        return [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:systemImageName] style:UIBarButtonItemStylePlain target:nil action:action];
    };

    UIBarButtonItem *item1 = item(@"trash", nil);
    UIBarButtonItem *item2 = item(@"arrowshape.turn.up.right", nil);

    // 单独关掉共享的玻璃背景，用来对比「有玻璃底」和「无玻璃底」的差异
    UIBarButtonItem *item3 = item(@"bookmark", nil);
#ifdef IOS26_SDK_ALLOWED
    if (@available(iOS 26.0, *)) {
        item3.hidesSharedBackground = YES;
    }
#endif

    // 突出样式，iOS 26 起取代了原来的 UIBarButtonItemStyleDone
    UIBarButtonItem *item4 = [[UIBarButtonItem alloc] initWithTitle:@"完成" style:UIBarButtonItemStylePlain target:nil action:nil];
#ifdef IOS26_SDK_ALLOWED
    if (@available(iOS 26.0, *)) {
        item4.style = UIBarButtonItemStyleProminent;
    }
#endif

    return @[item1, item2, item3, UIBarButtonItem.flexibleSpaceItem, item4];
}

- (UITabBarItem *)tabBarItemWithTitle:(NSString *)title systemImage:(NSString *)systemImageName tag:(NSInteger)tag {
    return [[UITabBarItem alloc] initWithTitle:title image:[UIImage systemImageNamed:systemImageName] tag:tag];
}

#pragma mark - 导航栏菜单

- (void)setupNavigationItems {
    [super setupNavigationItems];
    UIBarButtonItem *item = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"slider.horizontal.3"] menu:nil];
    self.navigationItem.rightBarButtonItem = item;
    AddAccessibilityLabel(item, @"切换背景与明暗");
    [self updateNavigationMenu];
}

- (void)updateNavigationMenu {
    __weak __typeof(self)weakSelf = self;

    UIAction *(^backgroundAction)(NSString *, QDGlassBackgroundType) = ^UIAction *(NSString *title, QDGlassBackgroundType type) {
        UIAction *action = [UIAction actionWithTitle:title image:nil identifier:nil handler:^(__kindof UIAction *action) {
            weakSelf.backgroundType = type;
            [weakSelf reloadBackgroundContent];
            [weakSelf.view setNeedsLayout];
            [weakSelf updateNavigationMenu];
        }];
        action.state = weakSelf.backgroundType == type ? UIMenuElementStateOn : UIMenuElementStateOff;
        return action;
    };

    UIMenu *backgroundMenu = [UIMenu menuWithTitle:@"背景"
                                             image:nil
                                        identifier:nil
                                           options:UIMenuOptionsDisplayInline
                                          children:@[backgroundAction(@"照片", QDGlassBackgroundTypePhoto),
                                                     backgroundAction(@"密集文字", QDGlassBackgroundTypeText),
                                                     backgroundAction(@"彩色网格", QDGlassBackgroundTypeColorGrid),
                                                     backgroundAction(@"纯白", QDGlassBackgroundTypeWhite),
                                                     backgroundAction(@"纯黑", QDGlassBackgroundTypeBlack)]];

    // 只改当前页面的明暗，不动全局主题，避免干扰 Demo 工程的 QDThemeManager
    BOOL isDark = self.overrideUserInterfaceStyle == UIUserInterfaceStyleDark;
    UIAction *styleAction = [UIAction actionWithTitle:isDark ? @"切换为浅色" : @"切换为深色" image:nil identifier:nil handler:^(__kindof UIAction *action) {
        weakSelf.overrideUserInterfaceStyle = isDark ? UIUserInterfaceStyleLight : UIUserInterfaceStyleDark;
        [weakSelf updateNavigationMenu];
    }];
    UIMenu *styleMenu = [UIMenu menuWithTitle:@"" image:nil identifier:nil options:UIMenuOptionsDisplayInline children:@[styleAction]];

    self.navigationItem.rightBarButtonItem.menu = [UIMenu menuWithChildren:@[backgroundMenu, styleMenu]];
}

#pragma mark - 背景

- (void)reloadBackgroundContent {
    [self.backgroundContentView.subviews enumerateObjectsUsingBlock:^(UIView *subview, NSUInteger idx, BOOL *stop) {
        [subview removeFromSuperview];
    }];
    self.backgroundContentView.backgroundColor = nil;

    switch (self.backgroundType) {
        case QDGlassBackgroundTypePhoto: {
            for (NSInteger i = 0; i < 7; i++) {
                NSString *imageName = [NSString stringWithFormat:@"image%@", @(i)];// UIImageMake 是宏，参数里不能带逗号，所以先算好名字
                UIImageView *imageView = [[UIImageView alloc] initWithImage:UIImageMake(imageName)];
                imageView.contentMode = UIViewContentModeScaleAspectFill;
                imageView.clipsToBounds = YES;
                [self.backgroundContentView addSubview:imageView];
            }
            break;
        }
        case QDGlassBackgroundTypeText: {
            UILabel *label = [[UILabel alloc] qmui_initWithFont:UIFontMake(17) textColor:UIColor.qd_titleTextColor];
            label.numberOfLines = 0;
            NSMutableString *text = [NSMutableString string];
            for (NSInteger i = 0; i < 60; i++) {
                [text appendFormat:@"第%@行 液态玻璃 Liquid Glass 会对背后的内容做折射与取色，文字密集时最容易看出可读性问题。\n", @(i)];
            }
            label.text = text;
            [self.backgroundContentView addSubview:label];
            break;
        }
        case QDGlassBackgroundTypeColorGrid: {
            UIView *gridView = [[UIView alloc] init];
            gridView.backgroundColor = [UIColor colorWithPatternImage:[self colorGridTileImage]];
            [self.backgroundContentView addSubview:gridView];
            break;
        }
        case QDGlassBackgroundTypeWhite: {
            self.backgroundContentView.backgroundColor = UIColorWhite;
            break;
        }
        case QDGlassBackgroundTypeBlack: {
            self.backgroundContentView.backgroundColor = UIColorBlack;
            break;
        }
    }
}

/// 彩色网格的平铺单元：相邻色块的高对比边界最能暴露玻璃边缘的折射畸变
- (UIImage *)colorGridTileImage {
    NSArray<UIColor *> *colors = @[UIColorTheme1, UIColorTheme3, UIColorTheme5, UIColorTheme7,
                                   UIColorBlack, UIColorWhite, UIColorTheme9, UIColorTheme6];
    CGFloat cellSize = 44;
    NSInteger column = 4;
    NSInteger row = 2;
    CGSize tileSize = CGSizeMake(cellSize * column, cellSize * row);
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:tileSize];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        for (NSInteger i = 0; i < column * row; i++) {
            UIColor *color = colors[i % colors.count];
            CGRect rect = CGRectMake((i % column) * cellSize, (i / column) * cellSize, cellSize, cellSize);
            CGContextSetFillColorWithColor(context.CGContext, color.CGColor);
            CGContextFillRect(context.CGContext, rect);
        }
    }];
}

#pragma mark - 布局

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];

    CGFloat viewWidth = CGRectGetWidth(self.view.bounds);
    CGFloat viewHeight = CGRectGetHeight(self.view.bounds);
    UIEdgeInsets safeAreaInsets = self.view.safeAreaInsets;
    CGFloat contentMinX = 16 + safeAreaInsets.left;
    CGFloat contentWidth = viewWidth - contentMinX - (16 + safeAreaInsets.right);

    [self layoutBackgroundWithViewWidth:viewWidth viewHeight:viewHeight];

    // 从上往下依次排布，控件之间留出足够间距，便于看到背景并观察各自的玻璃边缘
    CGFloat minY = self.qmui_navigationBarMaxYInViewCoordinator + 16;

    self.customGlassView.frame = CGRectMake(contentMinX, minY, contentWidth, 44);
    self.environmentLabel.frame = CGRectInset(self.customGlassView.bounds, 16, 0);
    minY = CGRectGetMaxY(self.customGlassView.frame) + 20;

    self.searchBar.frame = CGRectMake(contentMinX, minY, contentWidth, 52);
    minY = CGRectGetMaxY(self.searchBar.frame) + 20;

    self.segmentedControl.frame = CGRectMake(contentMinX, minY, contentWidth, 32);
    minY = CGRectGetMaxY(self.segmentedControl.frame) + 24;

    // 四个玻璃按钮两行两列
    CGFloat buttonSpacing = 12;
    CGFloat buttonWidth = flat((contentWidth - buttonSpacing) / 2);
    CGFloat buttonHeight = 44;
    [self.glassButtons enumerateObjectsUsingBlock:^(UIButton *button, NSUInteger idx, BOOL *stop) {
        CGFloat x = contentMinX + (idx % 2) * (buttonWidth + buttonSpacing);
        CGFloat y = minY + (idx / 2) * (buttonHeight + buttonSpacing);
        button.frame = CGRectMake(x, y, buttonWidth, buttonHeight);
    }];
    minY = CGRectGetMaxY(self.glassButtons.lastObject.frame) + 24;

    self.slider.frame = CGRectMake(contentMinX, minY, contentWidth, 32);

    // 底部两条栏：tabBar 贴底，toolbar 浮在它上方。都给全宽，观察系统在液态玻璃下如何改写它们的形态
    CGFloat tabBarHeight = [self.tabBar sizeThatFits:CGSizeMake(viewWidth, CGFLOAT_MAX)].height + safeAreaInsets.bottom;
    self.tabBar.frame = CGRectMake(0, viewHeight - tabBarHeight, viewWidth, tabBarHeight);

    CGFloat toolbarHeight = 56;
    self.toolbar.frame = CGRectMake(0, CGRectGetMinY(self.tabBar.frame) - 12 - toolbarHeight, viewWidth, toolbarHeight);
}

- (void)layoutBackgroundWithViewWidth:(CGFloat)viewWidth viewHeight:(CGFloat)viewHeight {
    self.backgroundScrollView.frame = self.view.bounds;

    CGFloat contentHeight = 0;
    switch (self.backgroundType) {
        case QDGlassBackgroundTypePhoto: {
            CGFloat imageHeight = 220;
            [self.backgroundContentView.subviews enumerateObjectsUsingBlock:^(UIView *subview, NSUInteger idx, BOOL *stop) {
                subview.frame = CGRectMake(0, idx * imageHeight, viewWidth, imageHeight);
            }];
            contentHeight = self.backgroundContentView.subviews.count * imageHeight;
            break;
        }
        case QDGlassBackgroundTypeText: {
            UILabel *label = self.backgroundContentView.subviews.firstObject;
            label.frame = CGRectMake(16, 16, viewWidth - 32, QMUIViewSelfSizingHeight);
            contentHeight = CGRectGetMaxY(label.frame) + 16;
            break;
        }
        case QDGlassBackgroundTypeColorGrid: {
            contentHeight = viewHeight * 2;
            self.backgroundContentView.subviews.firstObject.frame = CGRectMake(0, 0, viewWidth, contentHeight);
            break;
        }
        default: {
            contentHeight = viewHeight * 2;
            break;
        }
    }

    contentHeight = MAX(contentHeight, viewHeight + 1);// 保证纯色背景下也能滚动，便于观察玻璃是否随滚动变化
    self.backgroundContentView.frame = CGRectMake(0, 0, viewWidth, contentHeight);
    self.backgroundScrollView.contentSize = CGSizeMake(viewWidth, contentHeight);
}

#pragma mark - 其他

- (BOOL)shouldHideKeyboardWhenTouchInView:(UIView *)view {
    return YES;// 点击空白处收起 UISearchBar 的键盘
}

@end
