//
//  QDMenuViewController.m
//  qmuidemo
//
//  Created by molice on 2026/11/9.
//  Copyright © 2026 QMUI Team. All rights reserved.
//

#import "QDMenuViewController.h"
#import <objc/message.h>

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 270000
#define QD_MENU_IOS27_SDK_ALLOWED YES
#endif

typedef NS_ENUM(NSInteger, QDMenuRefreshMode) {
    QDMenuRefreshModeNone,              // 什么都不做
    QDMenuRefreshModeUpdateVisibleMenu, // 用 contextMenuInteraction 刷新正在显示的菜单
    QDMenuRefreshModeReassignMenu,      // 直接重新赋值 button.menu
};

typedef NS_ENUM(NSInteger, QDMenuMultiSelectionMode) {
    QDMenuMultiSelectionModeRefresh,    // KeepsMenuPresented + 每次变化后重新赋值 menu
    QDMenuMultiSelectionModeNoRefresh,  // KeepsMenuPresented，但不重新赋值 menu
    QDMenuMultiSelectionModeDismiss,    // 不加 KeepsMenuPresented，点一次收起一次
    QDMenuMultiSelectionModeCheckbox,   // state 恒为 Off，自己切换图片模拟 checkbox
};

/// 一个多选菜单的数据与载体
@interface QDMenuMultiSelectionContext : NSObject
@property(nonatomic, copy) NSString *name;
@property(nonatomic, assign) QDMenuMultiSelectionMode mode;
@property(nonatomic, strong) NSMutableSet<NSString *> *selectedTitles;
@property(nonatomic, copy) void (^applyMenu)(UIMenu *menu);
@property(nonatomic, copy) UIMenu *(^currentMenu)(void);
@end

@implementation QDMenuMultiSelectionContext
@end

static NSString *QDMenuCurrentTimeString(void) {
    static NSDateFormatter *formatter = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        formatter = [[NSDateFormatter alloc] init];
        formatter.dateFormat = @"HH:mm:ss";
    });
    return [formatter stringFromDate:NSDate.date];
}

static NSAttributedString *QDMenuAttributedText(NSString *text) {
    NSMutableAttributedString *attributedString = [[NSMutableAttributedString alloc] initWithString:text attributes:@{NSFontAttributeName: UIFontMake(12), NSForegroundColorAttributeName: UIColor.qd_descriptionTextColor, NSParagraphStyleAttributeName: [NSMutableParagraphStyle qmui_paragraphStyleWithLineHeight:20]}];
    NSDictionary *codeAttributes = CodeAttributes(12);
    [attributedString.string enumerateCodeStringUsingBlock:^(NSString *codeString, NSRange codeRange) {
        [attributedString addAttributes:codeAttributes range:codeRange];
    }];
    return attributedString;
}

static NSArray<NSString *> *QDMenuSortTitles(void) {
    return @[@"按名称", @"按修改时间", @"按大小"];
}

static UIMenu *QDMenuInlineGroup(NSString *title, NSArray<UIMenuElement *> *children) {
    return [UIMenu menuWithTitle:title image:nil identifier:nil options:UIMenuOptionsDisplayInline children:children];
}

#pragma mark - 未读标记图片

/// 红色胶囊 + 白色文字，模拟常见的未读数角标
static UIImage *QDMenuCapsuleBadgeImage(NSString *text) {
    UIFont *font = [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];
    NSDictionary *attributes = @{NSFontAttributeName: font, NSForegroundColorAttributeName: UIColor.whiteColor};
    CGSize textSize = [text sizeWithAttributes:attributes];
    CGFloat height = 18;
    CGSize size = CGSizeMake(MAX(height, ceil(textSize.width) + 10), height);
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size];
    UIImage *image = [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [UIColor.systemRedColor setFill];
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, size.width, size.height) cornerRadius:height / 2] fill];
        [text drawAtPoint:CGPointMake((size.width - textSize.width) / 2, (size.height - textSize.height) / 2) withAttributes:attributes];
    }];
    // 必须 AlwaysOriginal，否则菜单会按 template 渲染，整张图被染成单色
    return [image imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
}

/// 纯红点
static UIImage *QDMenuRedDotImage(CGFloat diameter) {
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(diameter, diameter)];
    UIImage *image = [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [UIColor.systemRedColor setFill];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(0, 0, diameter, diameter)] fill];
    }];
    return [image imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
}

/// 在功能图标的右上角合成一个红点
static UIImage *QDMenuSymbolWithRedDotImage(NSString *systemImageName) {
    UIImage *symbol = [UIImage systemImageNamed:systemImageName withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:17]];
    CGSize size = symbol.size;
    CGFloat diameter = 7;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size];
    UIImage *image = [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [[symbol imageWithTintColor:UIColor.labelColor] drawInRect:CGRectMake(0, 0, size.width, size.height)];
        [UIColor.systemRedColor setFill];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(size.width - diameter, 0, diameter, diameter)] fill];
    }];
    return [image imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
}

#pragma mark - 载体卡片的通用样式

static UILabel *QDMenuSetupCardView(UIView *view, NSString *text) {
    view.backgroundColor = [UIColor.qd_tintColor colorWithAlphaComponent:.1];
    view.layer.cornerRadius = 12;
    UILabel *label = [[UILabel alloc] qmui_initWithFont:UIFontMake(13) textColor:UIColor.qd_titleTextColor];
    label.numberOfLines = 0;
    label.text = text;
    [view addSubview:label];
    return label;
}

static CGSize QDMenuCardSizeThatFits(UILabel *label, CGSize size) {
    CGFloat labelHeight = [label sizeThatFits:CGSizeMake(size.width - 32, CGFLOAT_MAX)].height;
    return CGSizeMake(size.width, labelHeight + 40);
}

#pragma mark - 区块视图

/// 一个演示区块：标题 + 说明 + 若干触发控件 + 运行时日志
@interface QDMenuSectionView : UIView

@property(nonatomic, strong, readonly) UILabel *titleLabel;
@property(nonatomic, strong, readonly) UILabel *detailLabel;
@property(nonatomic, strong, readonly) UILabel *logLabel;
@property(nonatomic, copy) NSArray<UIView *> *demoViews;

- (instancetype)initWithTitle:(NSString *)title detail:(NSString *)detail;
- (void)log:(NSString *)text;

/// 按给定宽度排版子 view，返回区块总高度
- (CGFloat)layoutForWidth:(CGFloat)width;
@end

@interface QDMenuSectionView ()
@property(nonatomic, strong) NSMutableArray<NSString *> *logs;
@end

@implementation QDMenuSectionView

- (instancetype)initWithTitle:(NSString *)title detail:(NSString *)detail {
    if (self = [super initWithFrame:CGRectZero]) {
        self.logs = [NSMutableArray array];

        _titleLabel = [[UILabel alloc] qmui_initWithFont:UIFontBoldMake(16) textColor:UIColor.qd_titleTextColor];
        _titleLabel.numberOfLines = 0;
        _titleLabel.text = title;
        [self addSubview:_titleLabel];

        _detailLabel = [[UILabel alloc] init];
        _detailLabel.numberOfLines = 0;
        _detailLabel.attributedText = QDMenuAttributedText(detail);
        [self addSubview:_detailLabel];

        _logLabel = [[UILabel alloc] qmui_initWithFont:CodeFontMake(11) textColor:UIColor.qd_descriptionTextColor];
        _logLabel.numberOfLines = 0;
        _logLabel.text = @"（运行时日志会显示在这里）";
        [self addSubview:_logLabel];
    }
    return self;
}

- (void)setDemoViews:(NSArray<UIView *> *)demoViews {
    [_demoViews makeObjectsPerformSelector:@selector(removeFromSuperview)];
    _demoViews = demoViews.copy;
    for (UIView *view in _demoViews) {
        [self addSubview:view];
    }
    [self.qmui_viewController.view setNeedsLayout];
}

- (void)log:(NSString *)text {
    [self.logs addObject:[NSString stringWithFormat:@"[%@] %@", QDMenuCurrentTimeString(), text]];
    // 只保留最近几条，避免区块无限变高
    while (self.logs.count > 6) {
        [self.logs removeObjectAtIndex:0];
    }
    self.logLabel.text = [self.logs componentsJoinedByString:@"\n"];
    [self.qmui_viewController.view setNeedsLayout];
}

- (CGFloat)layoutForWidth:(CGFloat)width {
    self.titleLabel.frame = CGRectMake(0, 0, width, QMUIViewSelfSizingHeight);
    CGFloat minY = CGRectGetMaxY(self.titleLabel.frame) + 8;

    self.detailLabel.frame = CGRectMake(0, minY, width, QMUIViewSelfSizingHeight);
    minY = CGRectGetMaxY(self.detailLabel.frame) + 12;

    for (UIView *view in self.demoViews) {
        CGFloat height = MAX(40, [view sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)].height);
        view.frame = CGRectMake(0, minY, width, height);
        minY = CGRectGetMaxY(view.frame) + 10;
    }

    self.logLabel.frame = CGRectMake(0, minY, width, QMUIViewSelfSizingHeight);
    return CGRectGetMaxY(self.logLabel.frame);
}

@end

#pragma mark - 载体：自定义 UIControl

/// UIControl 只有在子类实现了 contextMenuInteraction:configurationForMenuAtLocation: 时才会创建 contextMenuInteraction，
/// 再配合 showsMenuAsPrimaryAction 就能像 UIButton 一样单击弹出菜单，这是让任意 view 单击弹出竖向菜单的唯一公开方式。
@interface QDMenuAttachedControl : UIControl

@property(nonatomic, strong, readonly) UILabel *label;

/// YES 则重写 menuAttachmentPointForConfiguration:，让菜单从手指点击的位置弹出；NO 则使用系统默认位置
@property(nonatomic, assign) BOOL attachesToTouchLocation;

@property(nonatomic, copy) UIMenu *(^menuProvider)(QDMenuAttachedControl *control);
@property(nonatomic, copy) void (^logBlock)(NSString *text);

/// 菜单已经显示出来之后的回调，用于在菜单的真实 view 层级上做文章
@property(nonatomic, copy) void (^didDisplayMenuBlock)(QDMenuAttachedControl *control);
@end

@interface QDMenuAttachedControl ()
@property(nonatomic, assign) CGPoint lastTouchLocation;
@end

@implementation QDMenuAttachedControl

- (instancetype)initWithFrame:(CGRect)frame {
    if (self = [super initWithFrame:frame]) {
        _label = QDMenuSetupCardView(self, nil);
        self.contextMenuInteractionEnabled = YES;
        self.showsMenuAsPrimaryAction = YES;
    }
    return self;
}

- (CGSize)sizeThatFits:(CGSize)size {
    return QDMenuCardSizeThatFits(self.label, size);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.label.frame = CGRectInset(self.bounds, 16, 20);
}

- (void)log:(NSString *)text {
    if (self.logBlock) {
        self.logBlock(text);
    }
}

- (UIContextMenuConfiguration *)contextMenuInteraction:(UIContextMenuInteraction *)interaction configurationForMenuAtLocation:(CGPoint)location {
    self.lastTouchLocation = location;
    [self log:[NSString stringWithFormat:@"configurationForMenuAtLocation: %@", NSStringFromCGPoint(location)]];
    __weak __typeof(self)weakSelf = self;
    return [UIContextMenuConfiguration configurationWithIdentifier:nil previewProvider:nil actionProvider:^UIMenu *(NSArray<UIMenuElement *> *suggestedActions) {
        return weakSelf.menuProvider ? weakSelf.menuProvider(weakSelf) : nil;
    }];
}

- (CGPoint)menuAttachmentPointForConfiguration:(UIContextMenuConfiguration *)configuration {
    CGPoint point = self.attachesToTouchLocation ? self.lastTouchLocation : [super menuAttachmentPointForConfiguration:configuration];
    [self log:[NSString stringWithFormat:@"menuAttachmentPoint = %@", NSStringFromCGPoint(point)]];
    return point;
}

- (void)contextMenuInteraction:(UIContextMenuInteraction *)interaction willDisplayMenuForConfiguration:(UIContextMenuConfiguration *)configuration animator:(id<UIContextMenuInteractionAnimating>)animator {
    [super contextMenuInteraction:interaction willDisplayMenuForConfiguration:configuration animator:animator];
    [self log:@"willDisplayMenu"];
    if (self.didDisplayMenuBlock) {
        __weak __typeof(self)weakSelf = self;
        // willDisplay 时菜单的 cell 还没布局完，等一帧再处理
        [animator addCompletion:^{
            if (weakSelf.didDisplayMenuBlock) weakSelf.didDisplayMenuBlock(weakSelf);
        }];
    }
}

- (void)contextMenuInteraction:(UIContextMenuInteraction *)interaction willEndForConfiguration:(UIContextMenuConfiguration *)configuration animator:(id<UIContextMenuInteractionAnimating>)animator {
    [super contextMenuInteraction:interaction willEndForConfiguration:configuration animator:animator];
    [self log:@"willEnd"];
}

@end

#pragma mark - 载体：UIContextMenuInteraction

/// 普通 UIView 通过 addInteraction: 挂一个 UIContextMenuInteraction，只能长按（或指针右键）触发
@interface QDMenuContextMenuView : UIView <UIContextMenuInteractionDelegate>

@property(nonatomic, strong, readonly) UILabel *label;
@property(nonatomic, copy) UIMenu *(^menuProvider)(void);
@property(nonatomic, copy) void (^logBlock)(NSString *text);
@end

@implementation QDMenuContextMenuView

- (instancetype)initWithFrame:(CGRect)frame {
    if (self = [super initWithFrame:frame]) {
        _label = QDMenuSetupCardView(self, nil);
        [self addInteraction:[[UIContextMenuInteraction alloc] initWithDelegate:self]];
    }
    return self;
}

- (CGSize)sizeThatFits:(CGSize)size {
    return QDMenuCardSizeThatFits(self.label, size);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.label.frame = CGRectInset(self.bounds, 16, 20);
}

- (void)log:(NSString *)text {
    if (self.logBlock) {
        self.logBlock(text);
    }
}

- (UIContextMenuConfiguration *)contextMenuInteraction:(UIContextMenuInteraction *)interaction configurationForMenuAtLocation:(CGPoint)location {
    __weak __typeof(self)weakSelf = self;
    return [UIContextMenuConfiguration configurationWithIdentifier:nil previewProvider:nil actionProvider:^UIMenu *(NSArray<UIMenuElement *> *suggestedActions) {
        return weakSelf.menuProvider ? weakSelf.menuProvider() : nil;
    }];
}

- (void)contextMenuInteraction:(UIContextMenuInteraction *)interaction willDisplayMenuForConfiguration:(UIContextMenuConfiguration *)configuration animator:(id<UIContextMenuInteractionAnimating>)animator {
    NSString *appearance = @"Unknown";
    switch (interaction.menuAppearance) {
        case UIContextMenuInteractionAppearanceRich: appearance = @"Rich"; break;
        case UIContextMenuInteractionAppearanceCompact: appearance = @"Compact"; break;
        default: break;
    }
    [self log:[NSString stringWithFormat:@"willDisplayMenu，menuAppearance = %@", appearance]];
}

- (void)contextMenuInteraction:(UIContextMenuInteraction *)interaction willEndForConfiguration:(UIContextMenuConfiguration *)configuration animator:(id<UIContextMenuInteractionAnimating>)animator {
    [self log:@"willEnd"];
}

@end

#pragma mark - 载体：UIEditMenuInteraction

/// UIEditMenuInteraction 是唯一可以用代码在任意位置弹出的菜单，但样式是横向的编辑菜单，不是竖向列表
API_AVAILABLE(ios(16.0))
@interface QDMenuEditMenuView : UIView <UIEditMenuInteractionDelegate>

@property(nonatomic, strong, readonly) UILabel *label;
@property(nonatomic, strong, readonly) UIEditMenuInteraction *editMenuInteraction;
@property(nonatomic, copy) UIMenu *(^menuProvider)(void);
@property(nonatomic, copy) void (^logBlock)(NSString *text);

/// point 为 self 坐标系
- (void)presentMenuAtPoint:(CGPoint)point;
@end

@implementation QDMenuEditMenuView

- (instancetype)initWithFrame:(CGRect)frame {
    if (self = [super initWithFrame:frame]) {
        _label = QDMenuSetupCardView(self, nil);
        _editMenuInteraction = [[UIEditMenuInteraction alloc] initWithDelegate:self];
        [self addInteraction:_editMenuInteraction];
        [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleTapGestureRecognizer:)]];
    }
    return self;
}

- (CGSize)sizeThatFits:(CGSize)size {
    return QDMenuCardSizeThatFits(self.label, size);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.label.frame = CGRectInset(self.bounds, 16, 20);
}

- (void)log:(NSString *)text {
    if (self.logBlock) {
        self.logBlock(text);
    }
}

- (void)handleTapGestureRecognizer:(UITapGestureRecognizer *)gestureRecognizer {
    [self presentMenuAtPoint:[gestureRecognizer locationInView:self]];
}

- (void)presentMenuAtPoint:(CGPoint)point {
    [self log:[NSString stringWithFormat:@"presentEditMenu at %@", NSStringFromCGPoint(point)]];
    [self.editMenuInteraction presentEditMenuWithConfiguration:[UIEditMenuConfiguration configurationWithIdentifier:nil sourcePoint:point]];
}

- (UIMenu *)editMenuInteraction:(UIEditMenuInteraction *)interaction menuForConfiguration:(UIEditMenuConfiguration *)configuration suggestedActions:(NSArray<UIMenuElement *> *)suggestedActions {
    // suggestedActions 是从响应链收集的系统编辑项（拷贝、粘贴等），这里不需要
    [self log:[NSString stringWithFormat:@"menuForConfiguration，suggestedActions.count = %@（已忽略）", @(suggestedActions.count)]];
    return self.menuProvider ? self.menuProvider() : nil;
}

- (void)editMenuInteraction:(UIEditMenuInteraction *)interaction willPresentMenuForConfiguration:(UIEditMenuConfiguration *)configuration animator:(id<UIEditMenuInteractionAnimating>)animator {
    [self log:@"willPresentMenu"];
}

- (void)editMenuInteraction:(UIEditMenuInteraction *)interaction willDismissMenuForConfiguration:(UIEditMenuConfiguration *)configuration animator:(id<UIEditMenuInteractionAnimating>)animator {
    [self log:@"willDismissMenu"];
}

@end

#pragma mark 让自定义行拥有与系统行一致的点击背景

static UIView *QDMenuFindSubviewOfClass(UIView *view, Class class) {
    if ([view isKindOfClass:class]) return view;
    for (UIView *subview in view.subviews) {
        UIView *result = QDMenuFindSubviewOfClass(subview, class);
        if (result) return result;
    }
    return nil;
}

/**
 系统画点击背景的链路是：-[_UIContextMenuCell setHighlighted:] 先问 actionView 要 contentShape，
 再按这个形状去配置 cell 的 backgroundView。普通行的 actionView 就是它的 contentView，
 而 -[_UIContextMenuCustomViewCell actionView] 固定返回 nil，于是形状退化成 [UIShape rectShape]，
 表现为整行通栏的直角灰底，与相邻的系统行对不上。

 所以这里把 actionView 改成返回我们自己的行 view，并由它提供 contentShape。
 一旦 actionView 不为 nil，系统还会向它发送下面这几个消息，少实现一个就会崩，所以 QDMenuCustomRowView 全部补上了。

 注意形状不能写死：实测 iOS 18.3 的系统行是 UIShape.rect（通栏直角），iOS 27.2 是左右缩进 10、圆角 22 的胶囊，
 所以 contentShape 的实现是「从同一个菜单里的系统行上抄一份」，这样不用关心版本差异。
 */
@interface QDMenuCustomRowView : UIView
@end

@implementation QDMenuCustomRowView

/// 从同一个菜单里的系统普通行上抄形状；整个菜单都是自定义行时返回 nil，退回系统默认形状
- (nullable id)contentShape {// 返回值实为 UIShape（iOS 17+），用 id 以兼容更低版本
    UIView *cell = self.superview;
    while (cell && ![NSStringFromClass(cell.class) hasSuffix:@"Cell"]) cell = cell.superview;

    for (UIView *sibling in cell.superview.subviews) {
        if (sibling == cell || ![NSStringFromClass(sibling.class) hasSuffix:@"Cell"]) continue;
        if ([NSStringFromClass(sibling.class) containsString:[NSString qmui_stringByConcat:@"Custom", @"View", nil]]) continue;
        @try {
            SEL actionViewSelector = NSSelectorFromString([NSString qmui_stringByConcat:@"action", @"View", nil]);
            UIView *actionView = ((UIView *(*)(id, SEL))objc_msgSend)(sibling, actionViewSelector);
            id shape = actionView ? ((id (*)(id, SEL))objc_msgSend)(actionView, NSSelectorFromString(@"contentShape")) : nil;
            if (shape) return shape;
        } @catch (NSException *exception) {}
    }
    return nil;
}

// 成为 actionView 之后会收到的消息，业务可在这里额外响应高亮、选中等状态
- (void)setControlState:(UIControlState)state withAnimationCoordinator:(nullable id)coordinator {}
- (void)setControlState:(UIControlState)state animated:(BOOL)animated {}
- (void)setTypeSelectState:(NSInteger)typeSelectState {}
- (NSInteger)typeSelectState { return 0; }
- (void)_inheritRelevantPropertiesFromContentView:(id)contentView {}
- (void)setShouldHighlightOnHover:(BOOL)shouldHighlightOnHover {}
- (BOOL)shouldHighlightOnHover { return YES; }
- (void)_updateHoverStyleIfNeeded {}
- (nullable UIColor *)_primaryBackgroundColorForCurrentState { return nil; }

@end

/// 把自定义行的 cell 的 actionView 指向 QDMenuCustomRowView，否则系统拿不到 contentShape
static void QDMenuSetupCustomViewCellHookIfNeeded(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        Class cellClass = NSClassFromString([NSString qmui_stringByConcat:@"_", @"UIContextMenu", @"CustomView", @"Cell", nil]);
        SEL actionViewSelector = NSSelectorFromString([NSString qmui_stringByConcat:@"action", @"View", nil]);
        if (![cellClass instancesRespondToSelector:actionViewSelector]) return;

#pragma mark - -[_UIContextMenuCustomViewCell actionView]
        // 原实现固定返回 nil，所以这里不需要调用 originalIMPProvider
        OverrideImplementation(cellClass, actionViewSelector, ^id(__unsafe_unretained Class originClass, SEL originCMD, IMP (^originalIMPProvider)(void)) {
            return ^UIView *(UIView *selfObject) {
                return QDMenuFindSubviewOfClass(selfObject, QDMenuCustomRowView.class);
            };
        });
    });
}

#pragma mark 按菜单维度控制宽度

static UIMenuIdentifier const QDMenuPanelMenuIdentifier = @"qd.menu.panel";
static UIMenuIdentifier const QDMenuInteractivePanelMenuIdentifier = @"qd.menu.panel.interactive";
static UIMenuIdentifier const QDMenuWideMenuIdentifier = @"qd.menu.wide";

/**
 系统菜单宽度由 -[_UIContextMenuPlatformMetrics defaultMenuWidth] 决定，而 metrics 是按 idiom 缓存的单例，
 光 hook 它只能做到全局改宽度。要精确到单个菜单，还需要知道「当前正在构建的是哪个菜单」：
 -[_UIContextMenuView _newListViewWithMenu:position:] 的第一个参数就是真正的 UIMenu（实测），
 于是在它里面按 menu.identifier 查表、设置好当前宽度，再调用原实现即可。

 UIMenu 会被 UIKit 拷贝，但 identifier 在拷贝后保持不变，所以用 identifier 作为 key 是可靠的。
 注意子菜单是用自己的 identifier 再次走这个方法，需要单独注册宽度，否则回到系统默认。
 */
static NSMutableDictionary<UIMenuIdentifier, NSNumber *> *QDMenuWidthByIdentifier(void) {
    static NSMutableDictionary *dictionary = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        dictionary = [NSMutableDictionary dictionary];
    });
    return dictionary;
}

/// 当前正在构建的菜单的宽度，0 表示用系统默认
static CGFloat QDMenuCurrentWidth = 0;

static void QDMenuSetupMenuWidthHookIfNeeded(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        Class metricsClass = NSClassFromString([NSString qmui_stringByConcat:@"_", @"UIContextMenu", @"Platform", @"Metrics", nil]);
        SEL widthSelector = NSSelectorFromString([NSString qmui_stringByConcat:@"default", @"MenuWidth", nil]);
        if ([metricsClass instancesRespondToSelector:widthSelector]) {

#pragma mark - -[_UIContextMenuPlatformMetrics defaultMenuWidth]
            OverrideImplementation(metricsClass, widthSelector, ^id(__unsafe_unretained Class originClass, SEL originCMD, IMP (^originalIMPProvider)(void)) {
                return ^CGFloat(id selfObject) {
                    if (QDMenuCurrentWidth > 0) return QDMenuCurrentWidth;
                    CGFloat (*originSelectorIMP)(id, SEL) = (CGFloat (*)(id, SEL))originalIMPProvider();
                    return originSelectorIMP(selfObject, originCMD);
                };
            });
        }

        Class menuViewClass = NSClassFromString([NSString qmui_stringByConcat:@"_", @"UIContextMenu", @"View", nil]);
        SEL listViewSelector = NSSelectorFromString([NSString qmui_stringByConcat:@"_new", @"ListViewWithMenu:", @"position:", nil]);
        if ([menuViewClass instancesRespondToSelector:listViewSelector]) {

#pragma mark - -[_UIContextMenuView _newListViewWithMenu:position:]
            OverrideImplementation(menuViewClass, listViewSelector, ^id(__unsafe_unretained Class originClass, SEL originCMD, IMP (^originalIMPProvider)(void)) {
                return ^UIView *(UIView *selfObject, UIMenu *menu, NSInteger position) {
                    // 每次构建菜单列表前，按当前菜单的 identifier 决定宽度，没注册则恢复系统默认
                    NSNumber *width = [menu isKindOfClass:UIMenu.class] ? QDMenuWidthByIdentifier()[menu.identifier] : nil;
                    QDMenuCurrentWidth = width.doubleValue;

                    UIView * (*originSelectorIMP)(id, SEL, UIMenu *, NSInteger) = (UIView * (*)(id, SEL, UIMenu *, NSInteger))originalIMPProvider();
                    return originSelectorIMP(selfObject, originCMD, menu, position);
                };
            });
        }
    });
}

/// 为指定 identifier 的菜单注册宽度，传 0 表示恢复系统默认
static void QDMenuRegisterWidth(CGFloat width, UIMenuIdentifier identifier) {
    QDMenuSetupMenuWidthHookIfNeeded();
    QDMenuWidthByIdentifier()[identifier] = width > 0 ? @(width) : nil;
}

#pragma mark 整块自定义面板

/**
 当整个菜单只有一个自定义元素时，系统菜单就退化成「一个壳」：打开 / 关闭动画、从按钮形变展开、
 点击外部关闭、旋转时自动收起全部由系统负责，内容则完全由业务控制。

 两种用法的差异只在于**有没有给元素设置 primaryActionHandler**：
 · 设了：整块面板可点击，按下去有高亮背景，点击后菜单收起（适合纯展示 + 整块跳转）；
 · 不设：面板不可点、也没有高亮，此时面板内部的控件能否响应触摸，就是本区块要验证的问题。
 */
@interface QDMenuCustomPanelView : QDMenuCustomRowView

@property(nonatomic, copy) void (^logBlock)(NSString *text);

- (instancetype)initWithInteractive:(BOOL)interactive;
@end

@implementation QDMenuCustomPanelView

- (instancetype)initWithInteractive:(BOOL)interactive {
    if (self = [super initWithFrame:CGRectZero]) {
        self.translatesAutoresizingMaskIntoConstraints = NO;

        UILabel *titleLabel = [[UILabel alloc] qmui_initWithFont:UIFontBoldMake(17) textColor:UIColor.qd_titleTextColor];
        titleLabel.text = interactive ? @"交互面板" : @"纯展示面板";
        titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:titleLabel];

        UILabel *detailLabel = [[UILabel alloc] qmui_initWithFont:UIFontMake(13) textColor:UIColor.qd_descriptionTextColor];
        detailLabel.numberOfLines = 0;
        detailLabel.text = interactive ? @"下面的控件能否响应，就是要验证的问题" : @"没有内部控件，整块可点";
        detailLabel.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:detailLabel];

        NSMutableArray<NSLayoutConstraint *> *constraints = [NSMutableArray arrayWithArray:@[
            [titleLabel.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:16],
            [titleLabel.topAnchor constraintEqualToAnchor:self.topAnchor constant:14],
            [detailLabel.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:16],
            [detailLabel.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-16],
            [detailLabel.topAnchor constraintEqualToAnchor:titleLabel.bottomAnchor constant:6],
        ]];

        if (!interactive) {
            [constraints addObject:[detailLabel.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-14]];
            [NSLayoutConstraint activateConstraints:constraints];
            return self;
        }

        __weak __typeof(self)weakSelf = self;

        UISwitch *switcher = [[UISwitch alloc] init];
        switcher.translatesAutoresizingMaskIntoConstraints = NO;
        [switcher addAction:[UIAction actionWithHandler:^(UIAction *action) {
            UISwitch *sender = action.sender;
            [weakSelf log:[NSString stringWithFormat:@"UISwitch 被拨动，on = %@", sender.isOn ? @"YES" : @"NO"]];
        }] forControlEvents:UIControlEventValueChanged];
        [self addSubview:switcher];

        UILabel *switchLabel = [[UILabel alloc] qmui_initWithFont:UIFontMake(15) textColor:UIColor.qd_titleTextColor];
        switchLabel.text = @"开关";
        switchLabel.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:switchLabel];

        UIButton *button = [UIButton buttonWithConfiguration:UIButtonConfiguration.grayButtonConfiguration primaryAction:[UIAction actionWithTitle:@"点我" image:nil identifier:nil handler:^(UIAction *action) {
            [weakSelf log:@"面板内的 UIButton 被点击"];
        }]];
        button.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:button];

        // 横向滚动，验证菜单的手势会不会抢走 pan
        UIScrollView *scrollView = [[UIScrollView alloc] init];
        scrollView.translatesAutoresizingMaskIntoConstraints = NO;
        scrollView.showsHorizontalScrollIndicator = NO;
        [self addSubview:scrollView];

        UIStackView *stackView = [[UIStackView alloc] init];
        stackView.axis = UILayoutConstraintAxisHorizontal;
        stackView.spacing = 8;
        stackView.translatesAutoresizingMaskIntoConstraints = NO;
        [scrollView addSubview:stackView];
        for (NSInteger i = 0; i < 8; i++) {
            UILabel *item = [[UILabel alloc] qmui_initWithFont:UIFontMake(13) textColor:UIColor.whiteColor];
            item.text = [NSString stringWithFormat:@" 卡片 %@ ", @(i + 1)];
            item.backgroundColor = [UIColor qmui_colorWithThemeProvider:^UIColor *(QMUIThemeManager *manager, NSObject<NSCopying> *identifier, NSObject *theme) {
                return UIColor.qd_tintColor;
            }];
            item.layer.cornerRadius = 6;
            item.clipsToBounds = YES;
            item.translatesAutoresizingMaskIntoConstraints = NO;
            [item.widthAnchor constraintEqualToConstant:60].active = YES;
            [stackView addArrangedSubview:item];
        }

        [constraints addObjectsFromArray:@[
            [switchLabel.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:16],
            [switchLabel.centerYAnchor constraintEqualToAnchor:switcher.centerYAnchor],
            [switcher.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-16],
            [switcher.topAnchor constraintEqualToAnchor:detailLabel.bottomAnchor constant:12],

            [button.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:16],
            [button.topAnchor constraintEqualToAnchor:switcher.bottomAnchor constant:12],

            [scrollView.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [scrollView.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
            [scrollView.topAnchor constraintEqualToAnchor:button.bottomAnchor constant:12],
            [scrollView.heightAnchor constraintEqualToConstant:32],
            [scrollView.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-14],

            [stackView.leadingAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.leadingAnchor constant:16],
            [stackView.trailingAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.trailingAnchor constant:-16],
            [stackView.topAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.topAnchor],
            [stackView.bottomAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.bottomAnchor],
            [stackView.heightAnchor constraintEqualToAnchor:scrollView.frameLayoutGuide.heightAnchor],
        ]];
        [NSLayoutConstraint activateConstraints:constraints];
    }
    return self;
}

- (void)log:(NSString *)text {
    if (self.logBlock) {
        self.logBlock(text);
    }
}

@end

#pragma mark - 主页面

@interface QDMenuViewController ()

@property(nonatomic, strong) UIScrollView *scrollView;
@property(nonatomic, strong) UILabel *tipsLabel;
@property(nonatomic, strong) NSMutableArray<QDMenuSectionView *> *sectionViews;

// 菜单内容何时生成
@property(nonatomic, weak) QDMenuSectionView *timingSectionView;
@property(nonatomic, assign) NSInteger externalValue;
@property(nonatomic, strong) UIAction *staticValueAction;
@property(nonatomic, strong) QMUIButton *manualRebuildButton;
@property(nonatomic, assign) NSInteger cachedProviderCallCount;
@property(nonatomic, assign) NSInteger uncachedProviderCallCount;
@property(nonatomic, assign) NSInteger asyncUncachedProviderCallCount;

// 单选
@property(nonatomic, weak) QDMenuSectionView *selectionSectionView;
@property(nonatomic, assign) NSInteger manualSelectedIndex;
@property(nonatomic, strong) QMUIButton *manualSelectionButton;

// 载体
@property(nonatomic, weak) QDMenuSectionView *carrierSectionView;
@property(nonatomic, strong) QMUIButton *carrierButton;
@property(nonatomic, strong) QDMenuAttachedControl *carrierControl;
@property(nonatomic, strong) UIView *carrierEditMenuView;// iOS 16 及以上为 QDMenuEditMenuView

// 未读
@property(nonatomic, weak) QDMenuSectionView *unreadSectionView;
@property(nonatomic, assign) NSInteger unreadCount;
@property(nonatomic, strong) QMUIButton *unreadMenuButton;
@property(nonatomic, strong) UIBarButtonItem *unreadCountBarButtonItem;
@property(nonatomic, strong) UIBarButtonItem *unreadDotBarButtonItem;

// 多选
@property(nonatomic, weak) QDMenuSectionView *multiSelectionSectionView;
@end

@implementation QDMenuViewController

- (void)initSubviews {
    [super initSubviews];

    self.scrollView = [[UIScrollView alloc] init];
    self.scrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    [self.view addSubview:self.scrollView];

    self.tipsLabel = [[UILabel alloc] init];
    self.tipsLabel.numberOfLines = 0;
    self.tipsLabel.attributedText = QDMenuAttributedText(@"UIBarButtonItem / UIButton 点击后出现的系统菜单就是 menu 属性（iOS 14），它由三种元素拼成：\n· UIMenu：容器，负责分组、层级、单选等；\n· UIAction：可点击的菜单项；\n· UIDeferredMenuElement：占位元素，菜单展示时才向你要内容。\n\n每个区块都把「用与不用某个特性」的写法并排放着，区块底部的灰色等宽文字是运行时日志，用来观察实际表现。区块 8 ~ 10 用于评估 UIMenu 能否替代 QMUIPopupMenuView：能挂在哪些载体上、分隔线能否控制、能否显示未读数。");
    [self.scrollView addSubview:self.tipsLabel];

    self.sectionViews = [NSMutableArray array];
    [self addSectionView:[self generateBarButtonItemSection]];
    [self addSectionView:[self generateTimingSection]];
    [self addSectionView:[self generateSelectionSection]];
    [self addSectionView:[self generateHierarchySection]];
    [self addSectionView:[self generateAppearanceSection]];
    [self addSectionView:[self generateKeepsPresentedSection]];
    [self addSectionView:[self generateElementOrderSection]];
    [self addSectionView:[self generateCarrierSection]];
    [self addSectionView:[self generateSeparatorSection]];
    [self addSectionView:[self generateUnreadSection]];
    [self addSectionView:[self generateMultiSelectionSection]];
    [self addSectionView:[self generateCheckmarkStyleSection]];
    [self addSectionView:[self generateCustomRowSection]];
    [self addSectionView:[self generateCustomPanelSection]];
}

- (void)addSectionView:(QDMenuSectionView *)sectionView {
    [self.scrollView addSubview:sectionView];
    [self.sectionViews addObject:sectionView];
}

#pragma mark - 通用工具

- (QMUIButton *)generateMenuButtonWithTitle:(NSString *)title menu:(nullable UIMenu *)menu {
    QMUIButton *button = [QDUIHelper generateLightBorderedButton];
    [button setTitle:title forState:UIControlStateNormal];
    button.titleLabel.adjustsFontSizeToFitWidth = YES;
    button.titleLabel.minimumScaleFactor = .7;
    button.menu = menu;
    // UIButton 必须显式打开才会单击弹菜单，否则只能长按；UIBarButtonItem 则是在没有 action 时自动单击弹出
    button.showsMenuAsPrimaryAction = YES;
    return button;
}

/// 点击后只往区块日志里打一行的普通菜单项
- (UIAction *)logActionWithTitle:(NSString *)title imageName:(nullable NSString *)imageName sectionView:(QDMenuSectionView *)sectionView {
    __weak __typeof(sectionView)weakSectionView = sectionView;
    return [UIAction actionWithTitle:title image:imageName ? [UIImage systemImageNamed:imageName] : nil identifier:nil handler:^(__kindof UIAction *action) {
        [weakSectionView log:[NSString stringWithFormat:@"点击了「%@」", action.title]];
    }];
}

#pragma mark - 1. UIBarButtonItem 的触发方式

- (QDMenuSectionView *)generateBarButtonItemSection {
    QDMenuSectionView *sectionView = [[QDMenuSectionView alloc] initWithTitle:@"1. UIBarButtonItem 的触发方式" detail:@"下面是一个真实的 UIToolbar，左边两个 item 挂的是同一个 menu，区别只在于有没有 action：\n· 「只有 menu」：没有 action，单击直接弹出菜单；\n· 「action + menu」：同时有 primaryAction（或 target/action），单击执行 action，长按才弹出菜单；\n· 「排序」：打开了 changesSelectionAsPrimaryAction（iOS 15），菜单变成单选列表，日志会打印选中后 item.title 的值。\n后面的区块为了排版方便都用 UIButton 演示，menu 的构建方式与 UIBarButtonItem 完全一样。"];
    __weak __typeof(sectionView)weakSectionView = sectionView;

    UIMenu *sharedMenu = [UIMenu menuWithChildren:@[[self logActionWithTitle:@"复制" imageName:@"doc.on.doc" sectionView:sectionView],
                                                    [self logActionWithTitle:@"分享" imageName:@"square.and.arrow.up" sectionView:sectionView],
                                                    [self logActionWithTitle:@"收藏" imageName:@"star" sectionView:sectionView]]];

    UIBarButtonItem *menuOnlyItem = [[UIBarButtonItem alloc] initWithTitle:@"只有 menu" menu:sharedMenu];

    UIBarButtonItem *actionAndMenuItem = [[UIBarButtonItem alloc] initWithPrimaryAction:[UIAction actionWithTitle:@"action + menu" image:nil identifier:nil handler:^(__kindof UIAction *action) {
        [weakSectionView log:@"单击：执行了 primaryAction（长按才会弹菜单）"];
    }]];
    actionAndMenuItem.menu = sharedMenu;

    __block __weak UIBarButtonItem *weakSortItem = nil;
    NSMutableArray<UIAction *> *sortActions = [NSMutableArray array];
    [QDMenuSortTitles() enumerateObjectsUsingBlock:^(NSString *title, NSUInteger idx, BOOL *stop) {
        UIAction *action = [UIAction actionWithTitle:title image:nil identifier:nil handler:^(__kindof UIAction *action) {
            // 系统在 handler 之后才更新 item 的显示，延后一个 runloop 再读
            dispatch_async(dispatch_get_main_queue(), ^{
                [weakSectionView log:[NSString stringWithFormat:@"选中「%@」，此时 item.title = %@", action.title, weakSortItem.title]];
            });
        }];
        action.state = idx == 0 ? UIMenuElementStateOn : UIMenuElementStateOff;
        [sortActions addObject:action];
    }];
    UIBarButtonItem *sortItem = [[UIBarButtonItem alloc] initWithTitle:@"排序" menu:[UIMenu menuWithChildren:sortActions]];
    sortItem.changesSelectionAsPrimaryAction = YES;
    weakSortItem = sortItem;

    UIToolbar *toolbar = [[UIToolbar alloc] init];
    toolbar.items = @[menuOnlyItem, actionAndMenuItem, UIBarButtonItem.flexibleSpaceItem, sortItem];

    sectionView.demoViews = @[toolbar];
    return sectionView;
}

#pragma mark - 2. 菜单内容何时生成

- (QDMenuSectionView *)generateTimingSection {
    QDMenuSectionView *sectionView = [[QDMenuSectionView alloc] initWithTitle:@"2. 菜单内容何时生成" detail:@"menu 是「赋值那一刻」的快照：按头文件说明，UIKit 会对收到的 menu 做不可变拷贝，之后数据变了、甚至直接改原来那个 UIAction 的 title，菜单都不会变。\n先点几次「外部数据 +1」，再依次打开下面几个菜单对比（subtitle 里是菜单内容的生成时间）：\n① 普通 menu：只在初始化时赋值一次，永远是旧数据（+1 时会顺便改它那个 UIAction 实例的 title，用来验证拷贝）；\n② 普通 menu + 手动重建：每次数据变化都重新赋值 menu，数据是对的，但生成时间停在上次重建，而且你得找到所有改数据的地方去重建；\n③ elementWithProvider：第一次打开才调用 provider（故意延迟 1 秒返回，可以看到系统的加载态），之后一直复用第一次的结果；\n④ elementWithUncachedProvider（iOS 15）：每次打开都调用 provider，内容永远是最新的；\n⑤ 同 ④，但 provider 异步 1 秒才 completion：每次打开都会先看到加载态，所以 uncached provider 里应尽量同步 completion。\n③④⑤ 的第一项是固定的普通 UIAction，用来说明 UIDeferredMenuElement 只是菜单里的一个占位元素，可以和普通元素混排。"];
    self.timingSectionView = sectionView;
    __weak __typeof(self)weakSelf = self;
    __weak __typeof(sectionView)weakSectionView = sectionView;

    QMUIButton *increaseButton = [QDUIHelper generateLightBorderedButton];
    increaseButton.qmui_preventsRepeatedTouchUpInsideEvent = NO;
    [increaseButton setTitle:@"外部数据 +1（普通按钮，不是菜单）" forState:UIControlStateNormal];
    [increaseButton addTarget:self action:@selector(handleIncreaseExternalValueEvent) forControlEvents:UIControlEventTouchUpInside];

    self.staticValueAction = [self generateTimingValueActionWithSource:@"①"];
    QMUIButton *staticButton = [self generateMenuButtonWithTitle:@"① 普通 menu（只赋值一次）" menu:[UIMenu menuWithChildren:@[self.staticValueAction]]];

    self.manualRebuildButton = [self generateMenuButtonWithTitle:@"② 普通 menu + 数据变化时重建" menu:[UIMenu menuWithChildren:@[[self generateTimingValueActionWithSource:@"②"]]]];

    UIDeferredMenuElement *cachedElement = [UIDeferredMenuElement elementWithProvider:^(void (^completion)(NSArray<UIMenuElement *> *)) {
        __strong __typeof(weakSelf)strongSelf = weakSelf;
        if (!strongSelf) {
            completion(@[]);
            return;
        }
        strongSelf.cachedProviderCallCount++;
        [weakSectionView log:[NSString stringWithFormat:@"③ provider 第 %@ 次被调用，1 秒后返回", @(strongSelf.cachedProviderCallCount)]];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIAction *action = [weakSelf generateTimingValueActionWithSource:@"③"];
            completion(action ? @[action] : @[]);
        });
    }];
    QMUIButton *cachedButton = [self generateMenuButtonWithTitle:@"③ elementWithProvider（缓存）" menu:[UIMenu menuWithChildren:@[[self generateTimingFixedAction], cachedElement]]];

    UIDeferredMenuElement *uncachedElement = [UIDeferredMenuElement elementWithUncachedProvider:^(void (^completion)(NSArray<UIMenuElement *> *)) {
        __strong __typeof(weakSelf)strongSelf = weakSelf;
        if (!strongSelf) {
            completion(@[]);
            return;
        }
        strongSelf.uncachedProviderCallCount++;
        [weakSectionView log:[NSString stringWithFormat:@"④ provider 第 %@ 次被调用，同步返回", @(strongSelf.uncachedProviderCallCount)]];
        completion(@[[strongSelf generateTimingValueActionWithSource:@"④"]]);
    }];
    QMUIButton *uncachedButton = [self generateMenuButtonWithTitle:@"④ elementWithUncachedProvider" menu:[UIMenu menuWithChildren:@[[self generateTimingFixedAction], uncachedElement]]];

    UIDeferredMenuElement *asyncUncachedElement = [UIDeferredMenuElement elementWithUncachedProvider:^(void (^completion)(NSArray<UIMenuElement *> *)) {
        __strong __typeof(weakSelf)strongSelf = weakSelf;
        if (!strongSelf) {
            completion(@[]);
            return;
        }
        strongSelf.asyncUncachedProviderCallCount++;
        [weakSectionView log:[NSString stringWithFormat:@"⑤ provider 第 %@ 次被调用，1 秒后返回", @(strongSelf.asyncUncachedProviderCallCount)]];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIAction *action = [weakSelf generateTimingValueActionWithSource:@"⑤"];
            completion(action ? @[action] : @[]);
        });
    }];
    QMUIButton *asyncUncachedButton = [self generateMenuButtonWithTitle:@"⑤ elementWithUncachedProvider + 异步" menu:[UIMenu menuWithChildren:@[[self generateTimingFixedAction], asyncUncachedElement]]];

    sectionView.demoViews = @[increaseButton, staticButton, self.manualRebuildButton, cachedButton, uncachedButton, asyncUncachedButton];
    return sectionView;
}

- (UIAction *)generateTimingValueActionWithSource:(NSString *)source {
    UIAction *action = [self logActionWithTitle:[NSString stringWithFormat:@"外部数据 = %@", @(self.externalValue)] imageName:nil sectionView:self.timingSectionView];
    action.subtitle = [NSString stringWithFormat:@"%@ 生成于 %@", source, QDMenuCurrentTimeString()];
    return action;
}

- (UIAction *)generateTimingFixedAction {
    UIAction *action = [self logActionWithTitle:@"固定项" imageName:@"pin" sectionView:self.timingSectionView];
    action.subtitle = @"普通 UIAction，不经过 provider";
    return action;
}

- (void)handleIncreaseExternalValueEvent {
    self.externalValue++;
    // 直接修改 ① 里的 UIAction 实例，用来验证 UIKit 持有的是拷贝
    self.staticValueAction.title = [NSString stringWithFormat:@"外部数据 = %@", @(self.externalValue)];
    self.manualRebuildButton.menu = [UIMenu menuWithChildren:@[[self generateTimingValueActionWithSource:@"②"]]];
    [self.timingSectionView log:[NSString stringWithFormat:@"外部数据 = %@（已改 ① 的 UIAction.title，已重建 ② 的 menu）", @(self.externalValue)]];
}

#pragma mark - 3. 单选

- (QDMenuSectionView *)generateSelectionSection {
    QDMenuSectionView *sectionView = [[QDMenuSectionView alloc] initWithTitle:@"3. 单选" detail:@"① 手动维护：每个 UIAction 的 state 由你根据数据算出来，选中后重新构建整个 menu（Liquid Glass Controls 页面导航栏的菜单就是这么写的）；\n② UIMenuOptionsSingleSelection（iOS 15）：menu 只赋值一次，选中后由系统把勾移到新的项上；\n③ changesSelectionAsPrimaryAction（iOS 15）：在 ② 的基础上，按钮标题也自动变成选中项，即系统的 pop-up button。\n② ③ 的日志会打印 button.menu.selectedElements，用来观察系统是否把选中态写回了 button.menu。"];
    self.selectionSectionView = sectionView;
    __weak __typeof(sectionView)weakSectionView = sectionView;

    self.manualSelectionButton = [self generateMenuButtonWithTitle:@"① 手动维护 state + 重建 menu" menu:nil];
    self.manualSelectionButton.menu = [self generateManualSelectionMenu];

    NSString *(^selectedTitles)(UIMenu *) = ^NSString *(UIMenu *menu) {
        NSArray<NSString *> *titles = [menu.selectedElements qmui_mapWithBlock:^id(UIMenuElement *element, NSInteger index) {
            return element.title;
        }];
        return [NSString stringWithFormat:@"[%@]", [titles componentsJoinedByString:@", "]];
    };

    __block __weak UIButton *weakSingleSelectionButton = nil;
    NSMutableArray<UIAction *> *singleSelectionActions = [NSMutableArray array];
    [QDMenuSortTitles() enumerateObjectsUsingBlock:^(NSString *title, NSUInteger idx, BOOL *stop) {
        UIAction *action = [UIAction actionWithTitle:title image:nil identifier:nil handler:^(__kindof UIAction *action) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [weakSectionView log:[NSString stringWithFormat:@"② 选中「%@」，button.menu.selectedElements = %@", action.title, selectedTitles(weakSingleSelectionButton.menu)]];
            });
        }];
        action.state = idx == 0 ? UIMenuElementStateOn : UIMenuElementStateOff;
        [singleSelectionActions addObject:action];
    }];
    QMUIButton *singleSelectionButton = [self generateMenuButtonWithTitle:@"② UIMenuOptionsSingleSelection" menu:[UIMenu menuWithTitle:@"" image:nil identifier:nil options:UIMenuOptionsSingleSelection children:singleSelectionActions]];
    weakSingleSelectionButton = singleSelectionButton;

    __block __weak UIButton *weakPopUpButton = nil;
    NSMutableArray<UIAction *> *popUpActions = [NSMutableArray array];
    [QDMenuSortTitles() enumerateObjectsUsingBlock:^(NSString *title, NSUInteger idx, BOOL *stop) {
        UIAction *action = [UIAction actionWithTitle:title image:nil identifier:nil handler:^(__kindof UIAction *action) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [weakSectionView log:[NSString stringWithFormat:@"③ 选中「%@」，button 标题 = %@，selectedElements = %@", action.title, weakPopUpButton.currentTitle ?: weakPopUpButton.configuration.title, selectedTitles(weakPopUpButton.menu)]];
            });
        }];
        action.state = idx == 0 ? UIMenuElementStateOn : UIMenuElementStateOff;
        [popUpActions addObject:action];
    }];
    // pop-up button 需要用 UIButtonConfiguration 才会自动显示上下箭头指示器
    UIButton *popUpButton = [UIButton buttonWithConfiguration:UIButtonConfiguration.grayButtonConfiguration primaryAction:nil];
    popUpButton.menu = [UIMenu menuWithChildren:popUpActions];
    popUpButton.showsMenuAsPrimaryAction = YES;
    popUpButton.changesSelectionAsPrimaryAction = YES;
    weakPopUpButton = popUpButton;

    sectionView.demoViews = @[self.manualSelectionButton, singleSelectionButton, popUpButton];
    return sectionView;
}

- (UIMenu *)generateManualSelectionMenu {
    __weak __typeof(self)weakSelf = self;
    NSMutableArray<UIAction *> *actions = [NSMutableArray array];
    [QDMenuSortTitles() enumerateObjectsUsingBlock:^(NSString *title, NSUInteger idx, BOOL *stop) {
        UIAction *action = [UIAction actionWithTitle:title image:nil identifier:nil handler:^(__kindof UIAction *action) {
            weakSelf.manualSelectedIndex = idx;
            weakSelf.manualSelectionButton.menu = [weakSelf generateManualSelectionMenu];
            [weakSelf.selectionSectionView log:[NSString stringWithFormat:@"① 选中「%@」，已重建 menu", action.title]];
        }];
        action.state = idx == self.manualSelectedIndex ? UIMenuElementStateOn : UIMenuElementStateOff;
        [actions addObject:action];
    }];
    return [UIMenu menuWithChildren:actions];
}

#pragma mark - 4. 分组与层级

- (QDMenuSectionView *)generateHierarchySection {
    QDMenuSectionView *sectionView = [[QDMenuSectionView alloc] initWithTitle:@"4. 分组与层级" detail:@"UIMenu 本身也是 UIMenuElement，可以任意嵌套，子 UIMenu 用 options 决定怎么展示：\n① 子 menu 带 UIMenuOptionsDisplayInline：子项平铺进父菜单，组与组之间画分隔线，title 非空时作为小标题；\n② 不带 DisplayInline：子 menu 显示为一行带箭头的入口，点进去才看到子项（内容与 ① 完全相同）；\n③ UIMenuOptionsDisplayAsPalette（iOS 17）：子项横排成一行图标，适合颜色、标签这类选项；\n④ preferredElementSize（iOS 16）：Small 只显示图标横排，Medium 图标 + 标题横排，Large 就是普通的一行一项。"];

    NSArray<UIMenuElement *> *(^groupedChildren)(UIMenuOptions) = ^NSArray<UIMenuElement *> *(UIMenuOptions options) {
        UIMenu *sortMenu = [UIMenu menuWithTitle:@"排序方式" image:[UIImage systemImageNamed:@"arrow.up.arrow.down"] identifier:nil options:options children:@[
            [self logActionWithTitle:@"按名称" imageName:nil sectionView:sectionView],
            [self logActionWithTitle:@"按修改时间" imageName:nil sectionView:sectionView],
            [self logActionWithTitle:@"按大小" imageName:nil sectionView:sectionView],
        ]];
        UIMenu *displayMenu = [UIMenu menuWithTitle:@"显示方式" image:[UIImage systemImageNamed:@"square.grid.2x2"] identifier:nil options:options children:@[
            [self logActionWithTitle:@"图标" imageName:@"square.grid.2x2" sectionView:sectionView],
            [self logActionWithTitle:@"列表" imageName:@"list.bullet" sectionView:sectionView],
        ]];
        return @[sortMenu, displayMenu, [self logActionWithTitle:@"新建文件夹" imageName:@"folder.badge.plus" sectionView:sectionView]];
    };
    QMUIButton *inlineButton = [self generateMenuButtonWithTitle:@"① DisplayInline：平铺 + 分隔线" menu:[UIMenu menuWithChildren:groupedChildren(UIMenuOptionsDisplayInline)]];
    QMUIButton *submenuButton = [self generateMenuButtonWithTitle:@"② 不带 DisplayInline：二级菜单" menu:[UIMenu menuWithChildren:groupedChildren(0)]];

    UIMenuOptions paletteOptions = UIMenuOptionsDisplayInline;
    if (@available(iOS 17.0, *)) {
        paletteOptions |= UIMenuOptionsDisplayAsPalette;
    }
    NSArray<UIColor *> *colors = @[UIColor.systemRedColor, UIColor.systemOrangeColor, UIColor.systemYellowColor, UIColor.systemGreenColor, UIColor.systemBlueColor, UIColor.systemPurpleColor];
    NSArray<NSString *> *colorNames = @[@"红", @"橙", @"黄", @"绿", @"蓝", @"紫"];
    NSMutableArray<UIAction *> *colorActions = [NSMutableArray array];
    [colors enumerateObjectsUsingBlock:^(UIColor *color, NSUInteger idx, BOOL *stop) {
        UIAction *action = [self logActionWithTitle:colorNames[idx] imageName:nil sectionView:sectionView];
        action.image = [[UIImage systemImageNamed:@"circle.fill"] imageWithTintColor:color renderingMode:UIImageRenderingModeAlwaysOriginal];
        [colorActions addObject:action];
    }];
    UIMenu *paletteMenu = [UIMenu menuWithTitle:@"标签颜色" image:nil identifier:nil options:paletteOptions children:colorActions];
    QMUIButton *paletteButton = [self generateMenuButtonWithTitle:@"③ DisplayAsPalette（iOS 17）" menu:[UIMenu menuWithChildren:@[
        paletteMenu,
        [self logActionWithTitle:@"重命名" imageName:@"pencil" sectionView:sectionView],
        [self logActionWithTitle:@"移动" imageName:@"folder" sectionView:sectionView],
    ]]];

    UIMenu *smallMenu = [UIMenu menuWithTitle:@"" image:nil identifier:nil options:UIMenuOptionsDisplayInline children:@[
        [self logActionWithTitle:@"复制" imageName:@"doc.on.doc" sectionView:sectionView],
        [self logActionWithTitle:@"粘贴" imageName:@"doc.on.clipboard" sectionView:sectionView],
        [self logActionWithTitle:@"分享" imageName:@"square.and.arrow.up" sectionView:sectionView],
        [self logActionWithTitle:@"收藏" imageName:@"star" sectionView:sectionView],
    ]];
    UIMenu *mediumMenu = [UIMenu menuWithTitle:@"" image:nil identifier:nil options:UIMenuOptionsDisplayInline children:@[
        [self logActionWithTitle:@"拍照" imageName:@"camera" sectionView:sectionView],
        [self logActionWithTitle:@"相册" imageName:@"photo" sectionView:sectionView],
        [self logActionWithTitle:@"文件" imageName:@"doc" sectionView:sectionView],
    ]];
    UIMenu *largeMenu = [UIMenu menuWithTitle:@"" image:nil identifier:nil options:UIMenuOptionsDisplayInline children:@[
        [self logActionWithTitle:@"Large：普通的一行一项" imageName:@"text.alignleft" sectionView:sectionView],
        [self logActionWithTitle:@"这是默认尺寸" imageName:@"text.alignleft" sectionView:sectionView],
    ]];
    if (@available(iOS 16.0, *)) {
        smallMenu.preferredElementSize = UIMenuElementSizeSmall;
        mediumMenu.preferredElementSize = UIMenuElementSizeMedium;
        largeMenu.preferredElementSize = UIMenuElementSizeLarge;
    }
    QMUIButton *elementSizeButton = [self generateMenuButtonWithTitle:@"④ preferredElementSize（iOS 16）" menu:[UIMenu menuWithChildren:@[smallMenu, mediumMenu, largeMenu]]];

    sectionView.demoViews = @[inlineButton, submenuButton, paletteButton, elementSizeButton];
    return sectionView;
}

#pragma mark - 5. 菜单项外观

- (QDMenuSectionView *)generateAppearanceSection {
    QDMenuSectionView *sectionView = [[QDMenuSectionView alloc] initWithTitle:@"5. 菜单项外观" detail:@"① 基础属性：image、subtitle（iOS 15）、state 的 On / Mixed / Off、attributes 的 Disabled / Destructive / Hidden，以及带 UIMenuOptionsDestructive 的子菜单。Hidden 的项不会显示，但它仍在 children 里；\n② 较新的属性：displayPreferences.maximumNumberOfTitleLines（iOS 17.4）限制标题行数；preferredImageVisibility（iOS 27）强制显示或隐藏图标；highlightStateUpdateHandler（iOS 27）在按住菜单滑过某一项时回调，日志里能看到。"];
    __weak __typeof(sectionView)weakSectionView = sectionView;

    // ① 基础属性
    UIAction *subtitleAction = [self logActionWithTitle:@"带副标题" imageName:@"text.below.photo" sectionView:sectionView];
    subtitleAction.subtitle = @"subtitle 从 iOS 15 开始提供";

    UIAction *stateOnAction = [self logActionWithTitle:@"state = On" imageName:nil sectionView:sectionView];
    stateOnAction.state = UIMenuElementStateOn;
    UIAction *stateMixedAction = [self logActionWithTitle:@"state = Mixed" imageName:nil sectionView:sectionView];
    stateMixedAction.state = UIMenuElementStateMixed;
    UIAction *stateOffAction = [self logActionWithTitle:@"state = Off" imageName:nil sectionView:sectionView];

    UIAction *disabledAction = [self logActionWithTitle:@"Disabled：置灰不可点" imageName:@"nosign" sectionView:sectionView];
    disabledAction.attributes = UIMenuElementAttributesDisabled;
    UIAction *destructiveAction = [self logActionWithTitle:@"Destructive：红色" imageName:@"trash" sectionView:sectionView];
    destructiveAction.attributes = UIMenuElementAttributesDestructive;
    UIAction *hiddenAction = [self logActionWithTitle:@"Hidden：你看不到我" imageName:nil sectionView:sectionView];
    hiddenAction.attributes = UIMenuElementAttributesHidden;

    UIMenu *destructiveSubmenu = [UIMenu menuWithTitle:@"UIMenuOptionsDestructive 子菜单" image:[UIImage systemImageNamed:@"exclamationmark.triangle"] identifier:nil options:UIMenuOptionsDestructive children:@[
        [self logActionWithTitle:@"清空回收站" imageName:nil sectionView:sectionView],
        [self logActionWithTitle:@"注销账号" imageName:nil sectionView:sectionView],
    ]];

    UIMenu *basicMenu = [UIMenu menuWithChildren:@[
        [UIMenu menuWithTitle:@"image / subtitle" image:nil identifier:nil options:UIMenuOptionsDisplayInline children:@[[self logActionWithTitle:@"带图标" imageName:@"star" sectionView:sectionView], subtitleAction]],
        [UIMenu menuWithTitle:@"state" image:nil identifier:nil options:UIMenuOptionsDisplayInline children:@[stateOnAction, stateMixedAction, stateOffAction]],
        [UIMenu menuWithTitle:@"attributes" image:nil identifier:nil options:UIMenuOptionsDisplayInline children:@[disabledAction, destructiveAction, hiddenAction]],
        destructiveSubmenu,
    ]];
    QMUIButton *basicButton = [self generateMenuButtonWithTitle:@"① 基础属性" menu:basicMenu];

    // ② 较新的属性
    NSString *longTitle = @"这是一个很长很长的菜单项标题，用来观察标题超出一行之后系统怎么处理换行";
    UIMenu *defaultLinesMenu = [UIMenu menuWithTitle:@"默认：不限制行数" image:nil identifier:nil options:UIMenuOptionsDisplayInline children:@[[self logActionWithTitle:longTitle imageName:nil sectionView:sectionView]]];
    UIMenu *limitedLinesMenu = [UIMenu menuWithTitle:@"maximumNumberOfTitleLines = 1（iOS 17.4）" image:nil identifier:nil options:UIMenuOptionsDisplayInline children:@[[self logActionWithTitle:longTitle imageName:nil sectionView:sectionView]]];
    if (@available(iOS 17.4, *)) {
        UIMenuDisplayPreferences *displayPreferences = [[UIMenuDisplayPreferences alloc] init];
        displayPreferences.maximumNumberOfTitleLines = 1;
        limitedLinesMenu.displayPreferences = displayPreferences;
    }

    UIAction *imageAutomaticAction = [self logActionWithTitle:@"Automatic" imageName:@"photo" sectionView:sectionView];
    UIAction *imageVisibleAction = [self logActionWithTitle:@"Visible" imageName:@"photo" sectionView:sectionView];
    UIAction *imageHiddenAction = [self logActionWithTitle:@"Hidden" imageName:@"photo" sectionView:sectionView];
    UIAction *highlightAction = [self logActionWithTitle:@"按住菜单后手指滑过我" imageName:@"hand.point.up" sectionView:sectionView];
    BOOL iOS27Applied = NO;
#ifdef QD_MENU_IOS27_SDK_ALLOWED
    if (@available(iOS 27.0, *)) {
        imageVisibleAction.preferredImageVisibility = UIMenuElementImageVisibilityVisible;
        imageHiddenAction.preferredImageVisibility = UIMenuElementImageVisibilityHidden;
        highlightAction.highlightStateUpdateHandler = ^(UIMenuElement *element, BOOL isHighlighted) {
            [weakSectionView log:[NSString stringWithFormat:@"「%@」isHighlighted = %@", element.title, isHighlighted ? @"YES" : @"NO"]];
        };
        iOS27Applied = YES;
    }
#endif
    if (!iOS27Applied) {
        for (UIAction *action in @[imageAutomaticAction, imageVisibleAction, imageHiddenAction, highlightAction]) {
            action.subtitle = @"当前系统不支持，需要 iOS 27";
        }
    }
    UIMenu *imageVisibilityMenu = [UIMenu menuWithTitle:@"preferredImageVisibility（iOS 27）" image:nil identifier:nil options:UIMenuOptionsDisplayInline children:@[imageAutomaticAction, imageVisibleAction, imageHiddenAction]];
    UIMenu *highlightMenu = [UIMenu menuWithTitle:@"highlightStateUpdateHandler（iOS 27）" image:nil identifier:nil options:UIMenuOptionsDisplayInline children:@[highlightAction]];

    QMUIButton *newerButton = [self generateMenuButtonWithTitle:@"② 较新的属性（iOS 17.4 / 27）" menu:[UIMenu menuWithChildren:@[defaultLinesMenu, limitedLinesMenu, imageVisibilityMenu, highlightMenu]]];

    sectionView.demoViews = @[basicButton, newerButton];
    return sectionView;
}

#pragma mark - 6. 点击后不收起与刷新正在显示的菜单

- (QDMenuSectionView *)generateKeepsPresentedSection {
    QDMenuSectionView *sectionView = [[QDMenuSectionView alloc] initWithTitle:@"6. 点击后不收起 & 刷新正在显示的菜单" detail:@"UIMenuElementAttributesKeepsMenuPresented（iOS 16）让点击后菜单不收起，适合步进、开关这类需要连续操作的场景。但正在显示的菜单同样是快照，数据变了不会自动刷新。三个按钮都是连点「+1」，区别在于 handler 里做了什么：\n① 什么都不做：日志里的值在变，菜单里的「当前值」不变，关掉再打开也不变；\n② 调用 button.contextMenuInteraction 的 updateVisibleMenuWithBlock:（iOS 14）替换正在显示的菜单，再赋值 button.menu 保证下次打开也是新的；\n③ 只重新赋值 button.menu：实测 iOS 18.3 与 27.2 模拟器上，正在显示的菜单也会跟着刷新，且 UIBarButtonItem 重新赋值 item.menu 同样有效。\n注意 UIBarButtonItem 没有公开 contextMenuInteraction，用不了 ② 的方式，只能用 ③。"];

    NSArray<NSString *> *titles = @[@"① 只加 KeepsMenuPresented", @"② + updateVisibleMenuWithBlock:", @"③ + 重新赋值 button.menu"];
    NSArray<NSNumber *> *modes = @[@(QDMenuRefreshModeNone), @(QDMenuRefreshModeUpdateVisibleMenu), @(QDMenuRefreshModeReassignMenu)];
    NSMutableArray<UIView *> *buttons = [NSMutableArray array];
    [titles enumerateObjectsUsingBlock:^(NSString *title, NSUInteger idx, BOOL *stop) {
        QMUIButton *button = [self generateMenuButtonWithTitle:title menu:nil];
        button.menu = [self generateStepperMenuForButton:button mode:modes[idx].integerValue sectionView:sectionView];
        [buttons addObject:button];
    }];
    sectionView.demoViews = buttons;
    return sectionView;
}

/// 当前值存放在 button.tag 里
- (UIMenu *)generateStepperMenuForButton:(UIButton *)button mode:(QDMenuRefreshMode)mode sectionView:(QDMenuSectionView *)sectionView {
    __weak __typeof(self)weakSelf = self;
    __weak __typeof(button)weakButton = button;
    __weak __typeof(sectionView)weakSectionView = sectionView;

    UIAction *valueAction = [UIAction actionWithTitle:[NSString stringWithFormat:@"当前值：%@", @(button.tag)] image:nil identifier:nil handler:^(__kindof UIAction *action) {}];
    valueAction.subtitle = [NSString stringWithFormat:@"生成于 %@", QDMenuCurrentTimeString()];
    valueAction.attributes = UIMenuElementAttributesDisabled;

    void (^changeValue)(NSInteger) = ^(NSInteger delta) {
        UIButton *strongButton = weakButton;
        if (!strongButton) return;
        strongButton.tag += delta;
        [weakSectionView log:[NSString stringWithFormat:@"%@ 真实值 = %@", [strongButton titleForState:UIControlStateNormal], @(strongButton.tag)]];
        switch (mode) {
            case QDMenuRefreshModeNone:
                break;
            case QDMenuRefreshModeUpdateVisibleMenu: {
                UIMenu *newMenu = [weakSelf generateStepperMenuForButton:strongButton mode:mode sectionView:weakSectionView];
                [strongButton.contextMenuInteraction updateVisibleMenuWithBlock:^UIMenu *(UIMenu *visibleMenu) {
                    return newMenu;
                }];
                strongButton.menu = newMenu;
                break;
            }
            case QDMenuRefreshModeReassignMenu:
                strongButton.menu = [weakSelf generateStepperMenuForButton:strongButton mode:mode sectionView:weakSectionView];
                break;
        }
    };

    UIAction *increaseAction = [UIAction actionWithTitle:@"+1" image:[UIImage systemImageNamed:@"plus"] identifier:nil handler:^(__kindof UIAction *action) {
        changeValue(1);
    }];
    UIAction *decreaseAction = [UIAction actionWithTitle:@"-1" image:[UIImage systemImageNamed:@"minus"] identifier:nil handler:^(__kindof UIAction *action) {
        changeValue(-1);
    }];
    if (@available(iOS 16.0, *)) {
        increaseAction.attributes = UIMenuElementAttributesKeepsMenuPresented;
        decreaseAction.attributes = UIMenuElementAttributesKeepsMenuPresented;
    }

    return [UIMenu menuWithChildren:@[
        valueAction,
        [UIMenu menuWithTitle:@"" image:nil identifier:nil options:UIMenuOptionsDisplayInline children:@[increaseAction, decreaseAction]],
    ]];
}

#pragma mark - 7. 菜单项顺序

- (QDMenuSectionView *)generateElementOrderSection {
    QDMenuSectionView *sectionView = [[QDMenuSectionView alloc] initWithTitle:@"7. 菜单项顺序" detail:@"preferredMenuElementOrder（iOS 16，UIButton 与 UIBarButtonItem 都有）决定菜单项的排列顺序。菜单从按钮下方弹出时几种取值看起来一样，差异出现在菜单只能向上弹出时：\n· Fixed：永远按 children 数组顺序从上到下排；\n· Priority：把 children 的第一个元素放在离手指最近的位置（向上弹出时就是倒序）；\n· Automatic：由系统根据场景决定。\n请先把下面几个按钮滚动到屏幕下半部分再点。"];

    NSArray<NSString *> *titles = @[@"Automatic", @"Priority", @"Fixed"];
    NSMutableArray<UIView *> *buttons = [NSMutableArray array];
    [titles enumerateObjectsUsingBlock:^(NSString *title, NSUInteger idx, BOOL *stop) {
        UIMenu *menu = [UIMenu menuWithChildren:@[
            [self logActionWithTitle:@"children[0]" imageName:@"1.circle" sectionView:sectionView],
            [self logActionWithTitle:@"children[1]" imageName:@"2.circle" sectionView:sectionView],
            [self logActionWithTitle:@"children[2]" imageName:@"3.circle" sectionView:sectionView],
            [self logActionWithTitle:@"children[3]" imageName:@"4.circle" sectionView:sectionView],
        ]];
        QMUIButton *button = [self generateMenuButtonWithTitle:[NSString stringWithFormat:@"preferredMenuElementOrder = %@", title] menu:menu];
        if (@available(iOS 16.0, *)) {
            UIContextMenuConfigurationElementOrder orders[] = {UIContextMenuConfigurationElementOrderAutomatic, UIContextMenuConfigurationElementOrderPriority, UIContextMenuConfigurationElementOrderFixed};
            button.preferredMenuElementOrder = orders[idx];
        }
        [buttons addObject:button];
    }];
    sectionView.demoViews = buttons;
    return sectionView;
}

#pragma mark - 8. UIMenu 的载体

- (QDMenuSectionView *)generateCarrierSection {
    QDMenuSectionView *sectionView = [[QDMenuSectionView alloc] initWithTitle:@"8. UIMenu 的载体" detail:@"UIMenu 只是数据，必须挂到下面几种载体上才能显示，且竖向菜单只能由用户触发，没有类似 showWithAnimated: 的公开 API：\n① UIButton.menu：showsMenuAsPrimaryAction = YES 时单击弹出；= NO 时单击走 target-action，长按才弹出；\n② UIBarButtonItem.menu：没有 action 时单击弹出，有 action 时长按弹出；\n③ 自定义 UIControl 子类：打开 contextMenuInteractionEnabled 与 showsMenuAsPrimaryAction，重写 contextMenuInteraction:configurationForMenuAtLocation: 返回菜单，任意 view 就能像按钮一样单击弹出。第一张卡片用系统默认弹出位置，第二张重写了 menuAttachmentPointForConfiguration:，让菜单从手指点击处弹出（相当于 sourceRect）。菜单最后一项会在 2 秒后调用 contextMenuInteraction.dismissMenu，验证代码关闭；\n④ UIContextMenuInteraction：addInteraction: 到任意 view，只能长按触发，被按住的 view 会浮起、背景模糊；\n⑤ UIEditMenuInteraction（iOS 16）：唯一能用代码在任意位置弹出的方式，但样式是横向编辑菜单（拷贝/粘贴那种），子菜单会变成可展开的一项；\n最后三个按钮分别验证：不依赖用户点击、2 秒后用代码弹出 ⑤；用 performPrimaryAction（iOS 17.4）以代码触发 ① 和 ③，看能否弹出竖向菜单。"];
    self.carrierSectionView = sectionView;
    __weak __typeof(self)weakSelf = self;
    __weak __typeof(sectionView)weakSectionView = sectionView;

    // ① UIButton
    self.carrierButton = [self generateMenuButtonWithTitle:@"① UIButton，showsMenuAsPrimaryAction = YES" menu:[self generateCarrierSampleMenuWithName:@"①" extraElements:nil]];

    QMUIButton *longPressButton = [self generateMenuButtonWithTitle:@"① UIButton，showsMenuAsPrimaryAction = NO" menu:[self generateCarrierSampleMenuWithName:@"① NO" extraElements:nil]];
    longPressButton.showsMenuAsPrimaryAction = NO;
    [longPressButton addTarget:self action:@selector(handleCarrierLongPressButtonEvent) forControlEvents:UIControlEventTouchUpInside];

    // ② UIBarButtonItem
    UIToolbar *toolbar = [[UIToolbar alloc] init];
    UIBarButtonItem *menuItem = [[UIBarButtonItem alloc] initWithTitle:@"② 只有 menu" menu:[self generateCarrierSampleMenuWithName:@"②" extraElements:nil]];
    UIBarButtonItem *actionItem = [[UIBarButtonItem alloc] initWithPrimaryAction:[UIAction actionWithTitle:@"② action + menu" image:nil identifier:nil handler:^(__kindof UIAction *action) {
        [weakSectionView log:@"② 单击执行了 primaryAction，长按才弹菜单"];
    }]];
    actionItem.menu = [self generateCarrierSampleMenuWithName:@"② action" extraElements:nil];
    toolbar.items = @[menuItem, UIBarButtonItem.flexibleSpaceItem, actionItem];

    // ③ 自定义 UIControl
    QDMenuAttachedControl *(^generateControl)(NSString *, NSString *, BOOL) = ^QDMenuAttachedControl *(NSString *name, NSString *text, BOOL attachesToTouchLocation) {
        QDMenuAttachedControl *control = [[QDMenuAttachedControl alloc] init];
        control.label.text = text;
        control.attachesToTouchLocation = attachesToTouchLocation;
        control.logBlock = ^(NSString *log) {
            [weakSectionView log:[NSString stringWithFormat:@"%@ %@", name, log]];
        };
        control.menuProvider = ^UIMenu *(QDMenuAttachedControl *aControl) {
            __weak __typeof(aControl)weakControl = aControl;
            UIAction *dismissAction = [UIAction actionWithTitle:@"2 秒后用代码 dismissMenu" image:[UIImage systemImageNamed:@"timer"] identifier:nil handler:^(__kindof UIAction *action) {
                [weakSectionView log:[NSString stringWithFormat:@"%@ 2 秒后调用 contextMenuInteraction.dismissMenu", name]];
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    [weakControl.contextMenuInteraction dismissMenu];
                });
            }];
            if (@available(iOS 16.0, *)) {
                dismissAction.attributes = UIMenuElementAttributesKeepsMenuPresented;
            }
            return [weakSelf generateCarrierSampleMenuWithName:name extraElements:@[QDMenuInlineGroup(@"", @[dismissAction])]];
        };
        return control;
    };
    self.carrierControl = generateControl(@"③a", @"③a 自定义 UIControl：单击任意位置，菜单在系统默认位置弹出", NO);
    QDMenuAttachedControl *touchLocationControl = generateControl(@"③b", @"③b 自定义 UIControl：单击任意位置，菜单从手指点击处弹出（重写了 menuAttachmentPointForConfiguration:）", YES);

    // ④ UIContextMenuInteraction
    QDMenuContextMenuView *contextMenuView = [[QDMenuContextMenuView alloc] init];
    contextMenuView.label.text = @"④ 普通 UIView + UIContextMenuInteraction：单击没反应，长按才弹出";
    contextMenuView.logBlock = ^(NSString *log) {
        [weakSectionView log:[NSString stringWithFormat:@"④ %@", log]];
    };
    contextMenuView.menuProvider = ^UIMenu *{
        return [weakSelf generateCarrierSampleMenuWithName:@"④" extraElements:nil];
    };

    // ⑤ UIEditMenuInteraction
    if (@available(iOS 16.0, *)) {
        QDMenuEditMenuView *editMenuView = [[QDMenuEditMenuView alloc] init];
        editMenuView.label.text = @"⑤ 普通 UIView + UIEditMenuInteraction：单击任意位置，在该点弹出横向编辑菜单";
        editMenuView.logBlock = ^(NSString *log) {
            [weakSectionView log:[NSString stringWithFormat:@"⑤ %@", log]];
        };
        editMenuView.menuProvider = ^UIMenu *{
            return [weakSelf generateCarrierSampleMenuWithName:@"⑤" extraElements:nil];
        };
        self.carrierEditMenuView = editMenuView;
    } else {
        UIView *placeholderView = [[UIView alloc] init];
        QDMenuSetupCardView(placeholderView, @"⑤ UIEditMenuInteraction 需要 iOS 16");
        self.carrierEditMenuView = placeholderView;
    }

    // 用代码触发
    QMUIButton *presentEditMenuButton = [QDUIHelper generateLightBorderedButton];
    [presentEditMenuButton setTitle:@"2 秒后用代码在 ⑤ 的右上角弹出" forState:UIControlStateNormal];
    [presentEditMenuButton addTarget:self action:@selector(handlePresentEditMenuLaterEvent) forControlEvents:UIControlEventTouchUpInside];

    QMUIButton *performButtonPrimaryAction = [QDUIHelper generateLightBorderedButton];
    performButtonPrimaryAction.tag = 0;
    [performButtonPrimaryAction setTitle:@"对 ① 调用 performPrimaryAction" forState:UIControlStateNormal];
    [performButtonPrimaryAction addTarget:self action:@selector(handlePerformPrimaryActionEvent:) forControlEvents:UIControlEventTouchUpInside];

    QMUIButton *performControlPrimaryAction = [QDUIHelper generateLightBorderedButton];
    performControlPrimaryAction.tag = 1;
    [performControlPrimaryAction setTitle:@"对 ③a 调用 performPrimaryAction" forState:UIControlStateNormal];
    [performControlPrimaryAction addTarget:self action:@selector(handlePerformPrimaryActionEvent:) forControlEvents:UIControlEventTouchUpInside];

    sectionView.demoViews = @[self.carrierButton, longPressButton, toolbar, self.carrierControl, touchLocationControl, contextMenuView, self.carrierEditMenuView, presentEditMenuButton, performButtonPrimaryAction, performControlPrimaryAction];
    return sectionView;
}

/// 各载体共用的示例菜单，带一个子菜单，用于观察不同载体对层级的展示差异
- (UIMenu *)generateCarrierSampleMenuWithName:(NSString *)name extraElements:(nullable NSArray<UIMenuElement *> *)extraElements {
    QDMenuSectionView *sectionView = self.carrierSectionView;
    UIAction *(^action)(NSString *, NSString *) = ^UIAction *(NSString *title, NSString *imageName) {
        return [self logActionWithTitle:[NSString stringWithFormat:@"%@ %@", name, title] imageName:imageName sectionView:sectionView];
    };
    UIAction *deleteAction = action(@"删除", @"trash");
    deleteAction.attributes = UIMenuElementAttributesDestructive;
    UIMenu *moreMenu = [UIMenu menuWithTitle:@"更多" image:[UIImage systemImageNamed:@"ellipsis.circle"] identifier:nil options:0 children:@[action(@"重命名", @"pencil"), deleteAction]];

    NSMutableArray<UIMenuElement *> *children = [NSMutableArray arrayWithArray:@[action(@"复制", @"doc.on.doc"), action(@"分享", @"square.and.arrow.up"), action(@"收藏", @"star"), moreMenu]];
    if (extraElements.count) {
        [children addObjectsFromArray:extraElements];
    }
    return [UIMenu menuWithChildren:children];
}

- (void)handleCarrierLongPressButtonEvent {
    [self.carrierSectionView log:@"① NO 单击触发了 target-action，长按才弹菜单"];
}

- (void)handlePresentEditMenuLaterEvent {
    if (@available(iOS 16.0, *)) {
        [self.carrierSectionView log:@"2 秒后弹出 ⑤，期间可以随便点别处"];
        __weak __typeof(self)weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            QDMenuEditMenuView *editMenuView = (QDMenuEditMenuView *)weakSelf.carrierEditMenuView;
            if (![editMenuView isKindOfClass:QDMenuEditMenuView.class]) return;
            [editMenuView presentMenuAtPoint:CGPointMake(CGRectGetWidth(editMenuView.bounds) - 24, 0)];
        });
    } else {
        [self.carrierSectionView log:@"UIEditMenuInteraction 需要 iOS 16"];
    }
}

- (void)handlePerformPrimaryActionEvent:(UIButton *)sender {
    UIControl *target = sender.tag == 0 ? self.carrierButton : self.carrierControl;
    NSString *name = sender.tag == 0 ? @"①" : @"③a";
    if (@available(iOS 17.4, *)) {
        [self.carrierSectionView log:[NSString stringWithFormat:@"0.5 秒后对 %@ 调用 performPrimaryAction，观察是否弹出菜单", name]];
        // 延迟一下，避开当前按钮自身的点击流程，排除干扰
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [target performPrimaryAction];
        });
    } else {
        [self.carrierSectionView log:@"performPrimaryAction 需要 iOS 17.4"];
    }
}

#pragma mark - 9. 分隔线

- (QDMenuSectionView *)generateSeparatorSection {
    QDMenuSectionView *sectionView = [[QDMenuSectionView alloc] initWithTitle:@"9. 分隔线" detail:@"UIMenu 没有分隔线 API，分隔线来自分组：把连续几项放进同一个 UIMenuOptionsDisplayInline 子菜单，组与组之间系统自动画线，线的颜色、粗细、缩进都改不了。\n① 4 项不分组：没有分隔线；\n② [1, 2] [3, 4] 两组：只在第 2、3 项之间有线；\n③ 每项单独一组：模拟 QMUIPopupMenuView 的 shouldShowItemSeparator；\n④ 组的 title 非空：线下方多一个小标题；\n⑤ 在首、中、尾插入空的 inline 组：看空组会不会产生多余的线或空白；\n⑥ inline 组里再嵌套 inline 组：看嵌套边界会不会画线。"];

    UIAction *(^item)(NSInteger) = ^UIAction *(NSInteger index) {
        return [self logActionWithTitle:[NSString stringWithFormat:@"第 %@ 项", @(index)] imageName:nil sectionView:sectionView];
    };

    UIMenu *noGroupMenu = [UIMenu menuWithChildren:@[item(1), item(2), item(3), item(4)]];
    UIMenu *twoGroupsMenu = [UIMenu menuWithChildren:@[QDMenuInlineGroup(@"", @[item(1), item(2)]), QDMenuInlineGroup(@"", @[item(3), item(4)])]];
    UIMenu *everyItemMenu = [UIMenu menuWithChildren:@[QDMenuInlineGroup(@"", @[item(1)]), QDMenuInlineGroup(@"", @[item(2)]), QDMenuInlineGroup(@"", @[item(3)]), QDMenuInlineGroup(@"", @[item(4)])]];
    UIMenu *titledGroupsMenu = [UIMenu menuWithChildren:@[QDMenuInlineGroup(@"第一组", @[item(1), item(2)]), QDMenuInlineGroup(@"第二组", @[item(3), item(4)])]];
    UIMenu *emptyGroupsMenu = [UIMenu menuWithChildren:@[QDMenuInlineGroup(@"", @[]),
                                                          QDMenuInlineGroup(@"", @[item(1), item(2)]),
                                                          QDMenuInlineGroup(@"", @[]),
                                                          QDMenuInlineGroup(@"", @[item(3), item(4)]),
                                                          QDMenuInlineGroup(@"", @[])]];
    UIMenu *nestedGroupsMenu = [UIMenu menuWithChildren:@[QDMenuInlineGroup(@"", @[item(1), QDMenuInlineGroup(@"", @[item(2), item(3)]), item(4)])]];

    sectionView.demoViews = @[[self generateMenuButtonWithTitle:@"① 不分组" menu:noGroupMenu],
                              [self generateMenuButtonWithTitle:@"② 第 2、3 项之间有线" menu:twoGroupsMenu],
                              [self generateMenuButtonWithTitle:@"③ 每一项之间都有线" menu:everyItemMenu],
                              [self generateMenuButtonWithTitle:@"④ 组带标题" menu:titledGroupsMenu],
                              [self generateMenuButtonWithTitle:@"⑤ 首、中、尾插入空组" menu:emptyGroupsMenu],
                              [self generateMenuButtonWithTitle:@"⑥ inline 组嵌套 inline 组" menu:nestedGroupsMenu]];
    return sectionView;
}

#pragma mark - 10. 未读数与红点

- (QDMenuSectionView *)generateUnreadSection {
    QDMenuSectionView *sectionView = [[QDMenuSectionView alloc] initWithTitle:@"10. 未读数与红点" detail:@"UIMenuElement 没有 badge 属性，下面是几种变通方案，打开菜单逐项对比。菜单内容用 elementWithUncachedProvider 生成，每次打开都是最新的未读数：\nA 把数字写进标题；B 写进副标题；\nC1 SF Symbol 的 bell.badge 配合 paletteColors 把点涂红；C2 同一个符号用 configurationPreferringMulticolor（iOS 16）；\nD 1.circle.fill ~ 50.circle.fill 数字符号，超过 50 换成省略号；\nE 自绘红色胶囊 + 数字；E2 一张很宽的胶囊图，看系统是缩小还是裁剪；\nF 自绘纯红点；G 在功能图标右上角合成一个红点；H 没有图标的一行，用来对比对齐。\nC ~ G 都用 AlwaysOriginal 渲染，避免被菜单染成单色，代价是自绘的图不会跟随深浅色切换。\n菜单最后一项「未读 +1」点击后不收起并刷新正在显示的内容：UIButton 用 updateVisibleMenuWithBlock:，工具栏的 item 用重新赋值 menu 的方式。\n底部工具栏是 iOS 26 的 UIBarButtonItemBadge：铃铛显示未读数，信封显示纯红点。它只能标在打开菜单的按钮上，标不到菜单里的某一行。\n以上都是公开 API 的做法，要想真正在行尾画一个未读胶囊，只能用私有 API，见区块 13。"];
    self.unreadSectionView = sectionView;
    self.unreadCount = 3;

    QMUIButton *increaseButton = [QDUIHelper generateLightBorderedButton];
    increaseButton.qmui_preventsRepeatedTouchUpInsideEvent = NO;
    [increaseButton setTitle:@"未读数 +1（普通按钮，不是菜单）" forState:UIControlStateNormal];
    [increaseButton addTarget:self action:@selector(handleIncreaseUnreadEvent) forControlEvents:UIControlEventTouchUpInside];

    QMUIButton *clearButton = [QDUIHelper generateLightBorderedButton];
    [clearButton setTitle:@"未读清零" forState:UIControlStateNormal];
    [clearButton addTarget:self action:@selector(handleClearUnreadEvent) forControlEvents:UIControlEventTouchUpInside];

    self.unreadMenuButton = [self generateMenuButtonWithTitle:@"打开菜单" menu:[self generateUnreadMenu]];

    UIToolbar *toolbar = [[UIToolbar alloc] init];
    self.unreadCountBarButtonItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"bell"] menu:[self generateUnreadMenu]];
    self.unreadDotBarButtonItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"envelope"] menu:[self generateUnreadMenu]];
    toolbar.items = @[self.unreadCountBarButtonItem, self.unreadDotBarButtonItem, UIBarButtonItem.flexibleSpaceItem];
    [self updateUnreadBarButtonItemBadges];

    sectionView.demoViews = @[increaseButton, clearButton, self.unreadMenuButton, toolbar];
    return sectionView;
}

- (UIMenu *)generateUnreadMenu {
    __weak __typeof(self)weakSelf = self;
    return [UIMenu menuWithChildren:@[[UIDeferredMenuElement elementWithUncachedProvider:^(void (^completion)(NSArray<UIMenuElement *> *)) {
        completion([weakSelf generateUnreadMenuElements] ?: @[]);
    }]]];
}

- (NSArray<UIMenuElement *> *)generateUnreadMenuElements {
    QDMenuSectionView *sectionView = self.unreadSectionView;
    NSInteger count = self.unreadCount;
    BOOL hasUnread = count > 0;
    NSString *countText = count > 99 ? @"99+" : [NSString stringWithFormat:@"%@", @(count)];

    // 文字
    UIAction *titleAction = [self logActionWithTitle:hasUnread ? [NSString stringWithFormat:@"A 消息 (%@)", countText] : @"A 消息" imageName:@"bubble.left" sectionView:sectionView];
    UIAction *subtitleAction = [self logActionWithTitle:@"B 消息" imageName:@"bubble.left" sectionView:sectionView];
    subtitleAction.subtitle = hasUnread ? [NSString stringWithFormat:@"%@ 条未读", countText] : @"没有未读";

    // SF Symbol
    UIAction *paletteAction = [self logActionWithTitle:@"C1 bell.badge + paletteColors" imageName:nil sectionView:sectionView];
    paletteAction.image = hasUnread ? [[UIImage systemImageNamed:@"bell.badge" withConfiguration:[UIImageSymbolConfiguration configurationWithPaletteColors:@[UIColor.systemRedColor, UIColor.labelColor]]] imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal] : [UIImage systemImageNamed:@"bell"];

    UIAction *multicolorAction = [self logActionWithTitle:@"C2 bell.badge + multicolor" imageName:nil sectionView:sectionView];
    if (@available(iOS 16.0, *)) {
        multicolorAction.image = hasUnread ? [[UIImage systemImageNamed:@"bell.badge" withConfiguration:UIImageSymbolConfiguration.configurationPreferringMulticolor] imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal] : [UIImage systemImageNamed:@"bell"];
    } else {
        multicolorAction.subtitle = @"需要 iOS 16";
    }

    UIAction *numberAction = [self logActionWithTitle:@"D 数字符号" imageName:nil sectionView:sectionView];
    NSString *numberImageName = !hasUnread ? @"circle" : (count <= 50 ? [NSString stringWithFormat:@"%@.circle.fill", @(count)] : @"ellipsis.circle.fill");
    numberAction.image = [[UIImage systemImageNamed:numberImageName] imageWithTintColor:UIColor.systemRedColor renderingMode:UIImageRenderingModeAlwaysOriginal];

    // 自绘
    UIAction *capsuleAction = [self logActionWithTitle:@"E 自绘胶囊未读数" imageName:nil sectionView:sectionView];
    capsuleAction.image = hasUnread ? QDMenuCapsuleBadgeImage(countText) : nil;

    UIAction *wideCapsuleAction = [self logActionWithTitle:@"E2 很宽的胶囊图" imageName:nil sectionView:sectionView];
    wideCapsuleAction.image = QDMenuCapsuleBadgeImage(@"新消息 99+");

    UIAction *dotAction = [self logActionWithTitle:@"F 自绘纯红点" imageName:nil sectionView:sectionView];
    dotAction.image = hasUnread ? QDMenuRedDotImage(8) : nil;

    UIAction *symbolWithDotAction = [self logActionWithTitle:@"G 功能图标 + 右上角红点" imageName:@"doc.text" sectionView:sectionView];
    if (hasUnread) {
        symbolWithDotAction.image = QDMenuSymbolWithRedDotImage(@"doc.text");
    }

    UIAction *noImageAction = [self logActionWithTitle:@"H 没有图标" imageName:nil sectionView:sectionView];

    // 菜单开着时修改未读数
    __weak __typeof(self)weakSelf = self;
    UIAction *liveIncreaseAction = [UIAction actionWithTitle:@"未读 +1（不收起并刷新菜单）" image:[UIImage systemImageNamed:@"plus.circle"] identifier:nil handler:^(__kindof UIAction *action) {
        [weakSelf increaseUnreadCountWithDelta:1];
        [weakSelf.unreadMenuButton.contextMenuInteraction updateVisibleMenuWithBlock:^UIMenu *(UIMenu *visibleMenu) {
            return [visibleMenu menuByReplacingChildren:[weakSelf generateUnreadMenuElements]];
        }];
        // UIBarButtonItem 拿不到 contextMenuInteraction，改为重新赋值 menu（实测会刷新正在显示的菜单）
        weakSelf.unreadCountBarButtonItem.menu = [weakSelf generateUnreadMenu];
        weakSelf.unreadDotBarButtonItem.menu = [weakSelf generateUnreadMenu];
    }];
    if (@available(iOS 16.0, *)) {
        liveIncreaseAction.attributes = UIMenuElementAttributesKeepsMenuPresented;
    }

    return @[QDMenuInlineGroup(@"文字", @[titleAction, subtitleAction]),
             QDMenuInlineGroup(@"SF Symbol", @[paletteAction, multicolorAction, numberAction]),
             QDMenuInlineGroup(@"自绘图片", @[capsuleAction, wideCapsuleAction, dotAction, symbolWithDotAction, noImageAction]),
             QDMenuInlineGroup(@"", @[liveIncreaseAction])];
}

- (void)handleIncreaseUnreadEvent {
    [self increaseUnreadCountWithDelta:1];
}

- (void)handleClearUnreadEvent {
    [self increaseUnreadCountWithDelta:-self.unreadCount];
}

- (void)increaseUnreadCountWithDelta:(NSInteger)delta {
    self.unreadCount = MAX(0, self.unreadCount + delta);
    [self updateUnreadBarButtonItemBadges];
    [self.unreadSectionView log:[NSString stringWithFormat:@"未读数 = %@", @(self.unreadCount)]];
}

- (void)updateUnreadBarButtonItemBadges {
    BOOL applied = NO;
#ifdef IOS26_SDK_ALLOWED
    if (@available(iOS 26.0, *)) {
        BOOL hasUnread = self.unreadCount > 0;
        self.unreadCountBarButtonItem.badge = hasUnread ? [UIBarButtonItemBadge badgeWithCount:self.unreadCount] : nil;
        self.unreadDotBarButtonItem.badge = hasUnread ? UIBarButtonItemBadge.indicatorBadge : nil;
        applied = YES;
    }
#endif
    if (!applied) {
        [self.unreadSectionView log:@"UIBarButtonItemBadge 需要 iOS 26"];
    }
}

#pragma mark - 11. 多选

static NSArray<NSString *> *QDMenuMultiSelectionTitles(void) {
    return @[@"照片", @"视频", @"文档", @"音乐"];
}

- (QDMenuSectionView *)generateMultiSelectionSection {
    QDMenuSectionView *sectionView = [[QDMenuSectionView alloc] initWithTitle:@"11. 多选" detail:@"UIMenuOptions 只有 SingleSelection，没有内置多选。不加 SingleSelection 时系统不干涉 state，多个 UIAction 可以同时为 On，menu.selectedElements 会全部返回。所以多选 = 自己维护选中数据 + 每次变化后重建 menu。\n以下各菜单都实现了「至少保留 1 项」的规则（相当于 QMUI 的 shouldSelectItemBlock），以及一个「全选」项：\n① UIButton：KeepsMenuPresented + 重新赋值 button.menu，菜单不收起且勾实时刷新；\n② UIBarButtonItem：同 ①，重新赋值 item.menu；\n③ 对照组：只加 KeepsMenuPresented，不重新赋值，数据在变但勾不动；\n④ 不加 KeepsMenuPresented：每点一次菜单就收起，下次打开才看到新的勾；\n⑤ 模拟 Checkbox：state 恒为 Off，自己在 circle 与 checkmark.circle.fill 之间切换图片，不会出现系统的勾，代价是 selectedElements 永远为空、VoiceOver 不会读出「已选中」。\n日志会打印业务数据与 menu.selectedElements，两者应当一致（⑤ 除外）。"];
    self.multiSelectionSectionView = sectionView;

    QDMenuMultiSelectionContext *(^generateContext)(NSString *, QDMenuMultiSelectionMode) = ^QDMenuMultiSelectionContext *(NSString *name, QDMenuMultiSelectionMode mode) {
        QDMenuMultiSelectionContext *context = [[QDMenuMultiSelectionContext alloc] init];
        context.name = name;
        context.mode = mode;
        context.selectedTitles = [NSMutableSet setWithObject:QDMenuMultiSelectionTitles().firstObject];
        return context;
    };

    // UIButton 载体
    QMUIButton *(^generateButton)(NSString *, QDMenuMultiSelectionMode) = ^QMUIButton *(NSString *name, QDMenuMultiSelectionMode mode) {
        QDMenuMultiSelectionContext *context = generateContext(name, mode);
        QMUIButton *button = [self generateMenuButtonWithTitle:name menu:nil];
        __weak __typeof(button)weakButton = button;
        context.applyMenu = ^(UIMenu *menu) {
            weakButton.menu = menu;
        };
        context.currentMenu = ^UIMenu *{
            return weakButton.menu;
        };
        context.applyMenu([self generateMultiSelectionMenuWithContext:context]);
        return button;
    };

    QMUIButton *refreshButton = generateButton(@"① UIButton：不收起 + 重新赋值 menu", QDMenuMultiSelectionModeRefresh);

    // UIBarButtonItem 载体
    QDMenuMultiSelectionContext *barContext = generateContext(@"② 工具栏多选", QDMenuMultiSelectionModeRefresh);
    UIBarButtonItem *barItem = [[UIBarButtonItem alloc] initWithTitle:barContext.name menu:nil];
    __weak __typeof(barItem)weakBarItem = barItem;
    barContext.applyMenu = ^(UIMenu *menu) {
        weakBarItem.menu = menu;
    };
    barContext.currentMenu = ^UIMenu *{
        return weakBarItem.menu;
    };
    barContext.applyMenu([self generateMultiSelectionMenuWithContext:barContext]);
    UIToolbar *toolbar = [[UIToolbar alloc] init];
    toolbar.items = @[barItem, UIBarButtonItem.flexibleSpaceItem];

    QMUIButton *noRefreshButton = generateButton(@"③ 对照：不收起，但不重新赋值 menu", QDMenuMultiSelectionModeNoRefresh);
    QMUIButton *dismissButton = generateButton(@"④ 不加 KeepsMenuPresented", QDMenuMultiSelectionModeDismiss);
    QMUIButton *checkboxButton = generateButton(@"⑤ 模拟 Checkbox（state 恒为 Off）", QDMenuMultiSelectionModeCheckbox);

    sectionView.demoViews = @[refreshButton, toolbar, noRefreshButton, dismissButton, checkboxButton];
    return sectionView;
}

- (UIMenu *)generateMultiSelectionMenuWithContext:(QDMenuMultiSelectionContext *)context {
    __weak __typeof(self)weakSelf = self;
    BOOL keepsMenuPresented = context.mode != QDMenuMultiSelectionModeDismiss;

    UIAction *(^generateAction)(NSString *, NSString *, BOOL) = ^UIAction *(NSString *title, NSString *selectTitle, BOOL selected) {
        UIAction *action = [UIAction actionWithTitle:title image:nil identifier:nil handler:^(__kindof UIAction *action) {
            [weakSelf toggleMultiSelectionTitle:selectTitle context:context];
        }];
        if (context.mode == QDMenuMultiSelectionModeCheckbox) {
            action.image = [UIImage systemImageNamed:selected ? @"checkmark.circle.fill" : @"circle"];
            action.state = UIMenuElementStateOff;
        } else {
            action.state = selected ? UIMenuElementStateOn : UIMenuElementStateOff;
        }
        if (keepsMenuPresented) {
            if (@available(iOS 16.0, *)) {
                action.attributes = UIMenuElementAttributesKeepsMenuPresented;
            }
        }
        return action;
    };

    NSMutableArray<UIAction *> *actions = [NSMutableArray array];
    for (NSString *title in QDMenuMultiSelectionTitles()) {
        [actions addObject:generateAction(title, title, [context.selectedTitles containsObject:title])];
    }

    // selectTitle 传 nil 表示全选；全选项本身不参与勾选
    UIAction *selectAllAction = [UIAction actionWithTitle:@"全选" image:[UIImage systemImageNamed:@"checklist"] identifier:nil handler:^(__kindof UIAction *action) {
        [weakSelf toggleMultiSelectionTitle:nil context:context];
    }];
    if (keepsMenuPresented) {
        if (@available(iOS 16.0, *)) {
            selectAllAction.attributes = UIMenuElementAttributesKeepsMenuPresented;
        }
    }

    return [UIMenu menuWithChildren:@[QDMenuInlineGroup(@"", actions), QDMenuInlineGroup(@"", @[selectAllAction])]];
}

- (void)toggleMultiSelectionTitle:(nullable NSString *)title context:(QDMenuMultiSelectionContext *)context {
    QDMenuSectionView *sectionView = self.multiSelectionSectionView;
    if (!title) {
        [context.selectedTitles addObjectsFromArray:QDMenuMultiSelectionTitles()];
    } else if ([context.selectedTitles containsObject:title]) {
        if (context.selectedTitles.count <= 1) {
            [sectionView log:[NSString stringWithFormat:@"%@ 至少保留 1 项，已拒绝取消「%@」", context.name, title]];
            // 系统不会自动改 state，所以拒绝时什么都不用做，勾自然保持原样
            return;
        }
        [context.selectedTitles removeObject:title];
    } else {
        [context.selectedTitles addObject:title];
    }

    if (context.mode != QDMenuMultiSelectionModeNoRefresh) {
        context.applyMenu([self generateMultiSelectionMenuWithContext:context]);
    }

    NSArray<NSString *> *dataTitles = [QDMenuMultiSelectionTitles() qmui_filterWithBlock:^BOOL(NSString *item) {
        return [context.selectedTitles containsObject:item];
    }];
    NSArray<NSString *> *menuTitles = [context.currentMenu().selectedElements qmui_mapWithBlock:^id(UIMenuElement *element, NSInteger index) {
        return element.title;
    }];
    [sectionView log:[NSString stringWithFormat:@"%@ 数据 = [%@]，menu.selectedElements = [%@]%@", context.name, [dataTitles componentsJoinedByString:@", "], [menuTitles componentsJoinedByString:@", "], context.mode == QDMenuMultiSelectionModeNoRefresh ? @"（未重建 menu）" : @""]];
}

#pragma mark - 12. 勾选样式

- (QDMenuSectionView *)generateCheckmarkStyleSection {
    QDMenuSectionView *sectionView = [[QDMenuSectionView alloc] initWithTitle:@"12. 勾选样式能否自定义" detail:@"系统的勾没有任何 API 可以替换图片、颜色或位置（Mixed 显示为一条横线）。实测 iOS 18.3 与 27.2 模拟器：\n① selectedImage（iOS 17）：state 为 On 时把 image 换成 selectedImage，但系统的勾依然显示，相当于「勾 + 换图」，不能取代勾；\n② 想要 Checkbox 圆形勾：只能让 state 恒为 Off，自己切换 image（见区块 11 ⑤）。图标位的位置由系统决定，iOS 18 在行尾，iOS 26 起在行首；\n③ Palette（iOS 17）里不显示勾：设置了 selectedImage 的项在 On 时显示 selectedImage，没设置的项 On 时显示灰色底；\n④ preferredElementSize 为 Small / Medium 时也不显示勾，On 的项显示灰色底；\n⑤ 给按钮设 tintColor = systemRed，观察菜单里的勾和图标会不会跟着变色。"];

    UIAction *(^action)(NSString *, NSString *, NSString *, UIMenuElementState) = ^UIAction *(NSString *title, NSString *imageName, NSString *selectedImageName, UIMenuElementState state) {
        UIAction *result = [self logActionWithTitle:title imageName:imageName sectionView:sectionView];
        if (selectedImageName) {
            if (@available(iOS 17.0, *)) {
                result.selectedImage = [UIImage systemImageNamed:selectedImageName];
            } else {
                result.subtitle = @"selectedImage 需要 iOS 17";
            }
        }
        result.state = state;
        return result;
    };
    UIMenuElementState On = UIMenuElementStateOn, Off = UIMenuElementStateOff;

    UIMenu *selectedImageMenu = [UIMenu menuWithChildren:@[
        QDMenuInlineGroup(@"没有 selectedImage", @[action(@"On，无图", nil, nil, On), action(@"On，image = star", @"star", nil, On), action(@"Mixed，image = star", @"star", nil, UIMenuElementStateMixed)]),
        QDMenuInlineGroup(@"有 selectedImage", @[action(@"On，star → star.fill", @"star", @"star.fill", On), action(@"Off，star → star.fill", @"star", @"star.fill", Off), action(@"On，circle → checkmark.circle", @"circle", @"checkmark.circle.fill", On), action(@"Off，circle → checkmark.circle", @"circle", @"checkmark.circle.fill", Off)]),
    ]];

    UIMenu *checkboxMenu = [UIMenu menuWithChildren:@[action(@"state Off + 已勾选图", @"checkmark.circle.fill", nil, Off), action(@"state Off + 未勾选图", @"circle", nil, Off), action(@"state On + 已勾选图（对照）", @"checkmark.circle.fill", nil, On)]];

    UIMenuOptions paletteOptions = UIMenuOptionsDisplayInline;
    if (@available(iOS 17.0, *)) {
        paletteOptions |= UIMenuOptionsDisplayAsPalette;
    }
    UIMenu *paletteMenu = [UIMenu menuWithChildren:@[
        [UIMenu menuWithTitle:@"Palette" image:nil identifier:nil options:paletteOptions children:@[action(@"有 selImg On", @"circle", @"checkmark.circle.fill", On), action(@"有 selImg Off", @"circle", @"checkmark.circle.fill", Off), action(@"无 selImg On", @"star", nil, On), action(@"无 selImg Off", @"star", nil, Off)]],
        action(@"普通项 On（对照）", @"star", nil, On),
    ]];

    UIMenu *smallMenu = QDMenuInlineGroup(@"", @[action(@"粗体 On", @"bold", nil, On), action(@"斜体 Off", @"italic", nil, Off), action(@"下划线 On + selImg", @"underline", @"checkmark", On)]);
    UIMenu *mediumMenu = QDMenuInlineGroup(@"", @[action(@"左对齐 On", @"text.alignleft", nil, On), action(@"居中 Off", @"text.aligncenter", nil, Off), action(@"右对齐 Off", @"text.alignright", nil, Off)]);
    if (@available(iOS 16.0, *)) {
        smallMenu.preferredElementSize = UIMenuElementSizeSmall;
        mediumMenu.preferredElementSize = UIMenuElementSizeMedium;
    }
    UIMenu *elementSizeMenu = [UIMenu menuWithChildren:@[smallMenu, mediumMenu, action(@"普通项 On（对照）", @"star", nil, On)]];

    QMUIButton *tintButton = [self generateMenuButtonWithTitle:@"⑤ 按钮 tintColor = systemRed" menu:[UIMenu menuWithChildren:@[action(@"On，无图", nil, nil, On), action(@"On，image = star", @"star", nil, On), action(@"Off，image = star", @"star", nil, Off)]]];
    tintButton.tintColor = UIColor.systemRedColor;

    sectionView.demoViews = @[[self generateMenuButtonWithTitle:@"① selectedImage（iOS 17）" menu:selectedImageMenu],
                              [self generateMenuButtonWithTitle:@"② 模拟 Checkbox：state 恒为 Off" menu:checkboxMenu],
                              [self generateMenuButtonWithTitle:@"③ Palette 里的选中态" menu:paletteMenu],
                              [self generateMenuButtonWithTitle:@"④ Small / Medium 里的选中态" menu:elementSizeMenu],
                              tintButton];
    return sectionView;
}

#pragma mark - 13. 在菜单行里放自定义 view（私有 API）

/// UICustomViewMenuElement 是 UIKit 的私有类，继承自 UIMenuElement，用 viewProvider 返回的 view 整行替换系统排版。
/// 承载它的 cell 会给这个 view 加上与 cell bounds 等同的约束，所以行高由 view 自身的约束决定。
/// 实测 iOS 18.3 与 27.2 模拟器可用；UIContextMenuInteraction 链路（UIButton / UIBarButtonItem / 自定义 UIControl）支持，
/// UIEditMenuInteraction 不支持，会退回 menuElementRepresentation。
static Class QDMenuCustomViewMenuElementClass(void) {
    return NSClassFromString([NSString qmui_stringByConcat:@"UI", @"CustomView", @"MenuElement", nil]);
}

/// @param handler 点击回调。**必须传**，否则这一行既不可点击、手指按上去也不会有点击背景，
///                因为 -[UIMenuElement _canBeHighlighted] 对自定义元素的实现就是「primaryActionHandler 是否非 nil」。
static UIMenuElement *QDMenuCustomViewElement(UIView *(^viewProvider)(id element), void (^handler)(id sender), UIMenuElement *fallbackElement) {
    Class class = QDMenuCustomViewMenuElementClass();
    SEL selector = NSSelectorFromString([NSString qmui_stringByConcat:@"element", @"WithViewProvider:", nil]);
    if (![class respondsToSelector:selector]) return fallbackElement;

    id element = ((id (*)(id, SEL, id))objc_msgSend)(class, selector, viewProvider);
    if (!element) return fallbackElement;

    SEL handlerSelector = NSSelectorFromString([NSString qmui_stringByConcat:@"setPrimary", @"ActionHandler:", nil]);
    if ([element respondsToSelector:handlerSelector]) {
        ((void (*)(id, SEL, id))objc_msgSend)(element, handlerSelector, handler);
    }

    if (fallbackElement) {
        // 不支持自定义 view 的环境（例如 UIEditMenuInteraction）会改用这个普通元素
        @try {
            [element setValue:fallbackElement forKey:[NSString qmui_stringByConcat:@"menuElement", @"Representation", nil]];
        } @catch (NSException *exception) {}
    }
    return element;
}


/// 自绘一整行：图标 + 标题 + 尾部未读胶囊，全部用 AutoLayout，这样未读胶囊天然占位，不会与标题重叠。
/// @param numberOfLines 标题行数。1 表示单行截断；0 表示自动换行，此时行高会被内容撑开。
static UIView *QDMenuGenerateCustomRowView(NSString *title, NSString *systemImageName, NSString *badgeText, NSInteger numberOfLines) {
    BOOL wraps = numberOfLines != 1;

    UIView *container = [[QDMenuCustomRowView alloc] init];
    container.translatesAutoresizingMaskIntoConstraints = NO;

    UIImageView *iconView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:systemImageName]];
    iconView.tintColor = UIColor.qd_titleTextColor;
    iconView.contentMode = UIViewContentModeScaleAspectFit;
    iconView.translatesAutoresizingMaskIntoConstraints = NO;
    [container addSubview:iconView];

    UILabel *titleLabel = [[UILabel alloc] qmui_initWithFont:UIFontMake(17) textColor:UIColor.qd_titleTextColor];
    titleLabel.text = title;
    titleLabel.numberOfLines = numberOfLines;
    titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [container addSubview:titleLabel];

    UILabel *badgeLabel = [[UILabel alloc] qmui_initWithFont:UIFontBoldMake(13) textColor:UIColor.whiteColor];
    badgeLabel.text = badgeText;
    badgeLabel.textAlignment = NSTextAlignmentCenter;
    badgeLabel.backgroundColor = UIColor.systemRedColor;
    badgeLabel.layer.cornerRadius = 9;
    badgeLabel.clipsToBounds = YES;
    badgeLabel.translatesAutoresizingMaskIntoConstraints = NO;
    badgeLabel.hidden = badgeText.length == 0;
    [container addSubview:badgeLabel];

    // 标题允许被压缩（从而换行或截断），胶囊不允许，这样胶囊的宽度才是优先保证的
    [titleLabel setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    [badgeLabel setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

    NSMutableArray<NSLayoutConstraint *> *constraints = [NSMutableArray arrayWithArray:@[
        [iconView.leadingAnchor constraintEqualToAnchor:container.leadingAnchor constant:16],
        [iconView.widthAnchor constraintEqualToConstant:22],
        [iconView.heightAnchor constraintEqualToConstant:22],

        [titleLabel.leadingAnchor constraintEqualToAnchor:iconView.trailingAnchor constant:12],
        [badgeLabel.trailingAnchor constraintEqualToAnchor:container.trailingAnchor constant:-16],
        [badgeLabel.heightAnchor constraintEqualToConstant:18],
        [badgeLabel.widthAnchor constraintGreaterThanOrEqualToConstant:badgeText.length > 1 ? 26 : 18],
    ]];

    if (wraps) {
        // 换行模式：标题的 top/bottom 都用 == 固定到容器，容器高度才会被标题的内容高度撑开。
        // 多行 label 在 AutoLayout 下由系统自动维护 preferredMaxLayoutWidth，不需要手动回填。
        // 图标与胶囊改为贴顶，避免行变高后它们跑到中间。
        [constraints addObjectsFromArray:@[
            [iconView.topAnchor constraintEqualToAnchor:container.topAnchor constant:11],
            [titleLabel.topAnchor constraintEqualToAnchor:container.topAnchor constant:11],
            [titleLabel.bottomAnchor constraintEqualToAnchor:container.bottomAnchor constant:-11],
            [badgeLabel.topAnchor constraintEqualToAnchor:container.topAnchor constant:12],
            [badgeLabel.leadingAnchor constraintEqualToAnchor:titleLabel.trailingAnchor constant:12],
        ]];
    } else {
        // 单行模式：整体垂直居中，top/bottom 用 >= 保证最小内边距；
        // 胶囊与标题之间是 >= 的间距约束，所以胶囊会占位，标题宽度不够时自动截断
        [constraints addObjectsFromArray:@[
            [iconView.centerYAnchor constraintEqualToAnchor:container.centerYAnchor],
            [titleLabel.centerYAnchor constraintEqualToAnchor:container.centerYAnchor],
            [titleLabel.topAnchor constraintGreaterThanOrEqualToAnchor:container.topAnchor constant:11],
            [titleLabel.bottomAnchor constraintLessThanOrEqualToAnchor:container.bottomAnchor constant:-11],
            [badgeLabel.centerYAnchor constraintEqualToAnchor:container.centerYAnchor],
            [badgeLabel.leadingAnchor constraintGreaterThanOrEqualToAnchor:titleLabel.trailingAnchor constant:12],
        ]];
    }
    [NSLayoutConstraint activateConstraints:constraints];
    return container;
}

- (QDMenuSectionView *)generateCustomRowSection {
    QDMenuSectionView *sectionView = [[QDMenuSectionView alloc] initWithTitle:@"13. 在菜单行里放自定义 view（私有 API）" detail:@"公开 API 下菜单行的排版完全由系统决定，业务只能用图标位（区块 10）。但 UIKit 里存在私有类 UICustomViewMenuElement，它继承自 UIMenuElement，用 viewProvider 返回的 view 整行替换系统排版：\n① 自定义行用 AutoLayout 画「图标 + 标题 + 未读胶囊」，胶囊与标题之间是间距约束，所以胶囊会占位，不会被标题盖住。行高完全由 view 自身的约束决定，三个按钮分别演示：\n   · 单行截断：标题 numberOfLines = 1，放不下就用省略号，行高是系统默认的 44；\n   · 自动换行：标题 numberOfLines = 0，且 top/bottom 都用 == 固定到容器，行高就会被内容撑开（实测长标题撑到 4 行、103pt，而同样文案的系统行最多 3 行就截断了）。多行 label 在 AutoLayout 下由系统自动维护 preferredMaxLayoutWidth，不用手动回填；\n   · 固定行高 88。\n注意菜单宽度（iPhone 上固定 250）不受自定义 view 影响，给再宽的约束也不会撑开，换行就是按这个宽度算的；\n② 对照：往系统普通行的 contentView 里直接 addSubview 塞一个红点。红点能显示，但系统的 titleLabel 布局完全不变，标题长了就会被盖住——所以这条路不可行；\n③ 兜底：设置 menuElementRepresentation，在不支持自定义 view 的环境（如 UIEditMenuInteraction）会自动退回这个普通元素；\n④ 点击与点击背景，要同时满足两个条件才会出现：\n   · 必须给元素设置 primaryActionHandler。-[UIMenuElement _canBeHighlighted] 对自定义元素的实现就是判断这个 block 是否非 nil，为 nil 时菜单根本不会把这一行标记为高亮，于是既点不动、按下去也毫无反应；\n   · 系统画高亮时会向 cell 的 actionView 要 contentShape，而自定义行的 cell 的 actionView 恒为 nil，形状会退化成通栏直角灰底，与相邻的系统行对不上。这里 hook 了该方法返回自绘的行 view，并由它从同一菜单里的系统行上抄一份 contentShape——形状不能写死，实测 iOS 18.3 是通栏直角、iOS 27.2 是左右缩进 10、圆角 22 的胶囊。\n实测 iOS 18.3 与 27.2 模拟器可用。注意自定义行不会自动跟随系统版本的排版习惯：iOS 18 系统行的图标在行尾，iOS 26 起在行首，而自定义行始终是你写死的那套布局。\n⚠️ 这是私有 API，上架有风险，类名与方法名已用 qmui_stringByConcat: 拆开。"];

    __weak __typeof(sectionView)weakSectionView = sectionView;

    QDMenuSetupCustomViewCellHookIfNeeded();

    // numberOfLines：1 单行截断，0 自动换行；height：大于 0 时给行一个固定高度
    UIMenuElement *(^customRow)(NSString *, NSString *, NSString *, NSInteger, CGFloat) = ^UIMenuElement *(NSString *title, NSString *systemImageName, NSString *badgeText, NSInteger numberOfLines, CGFloat height) {
        UIAction *fallback = [self logActionWithTitle:[NSString stringWithFormat:@"%@（兜底的普通项）", title] imageName:systemImageName sectionView:sectionView];
        return QDMenuCustomViewElement(^UIView *(id element) {
            [weakSectionView log:[NSString stringWithFormat:@"viewProvider 被调用：%@", title]];
            UIView *rowView = QDMenuGenerateCustomRowView(title, systemImageName, badgeText, numberOfLines);
            if (height > 0) {
                [rowView.heightAnchor constraintEqualToConstant:height].active = YES;
            }
            return rowView;
        }, ^(id sender) {
            [weakSectionView log:[NSString stringWithFormat:@"点击了自定义行「%@」", title]];
        }, fallback);
    };

    BOOL available = QDMenuCustomViewMenuElementClass() != nil;
    if (!available) {
        [sectionView log:@"当前系统上 UICustomViewMenuElement 不存在，下面只会显示兜底的普通项"];
    }

    NSString *longTitle = @"这一行标题很长，用来观察自定义行的高度能不能包裹内容";

    UIMenu *mixedMenu = [UIMenu menuWithChildren:@[
        [self logActionWithTitle:@"普通项：全部标为已读" imageName:@"checkmark.circle" sectionView:sectionView],
        customRow(@"消息", @"bubble.left", @"99+", 1, 0),
        customRow(longTitle, @"doc.text", @"3", 1, 0),
        [self logActionWithTitle:@"普通项：设置" imageName:@"gearshape" sectionView:sectionView],
    ]];

    UIMenu *wrapMenu = [UIMenu menuWithChildren:@[
        [self logActionWithTitle:[NSString stringWithFormat:@"普通项（对照）：%@", longTitle] imageName:@"doc" sectionView:sectionView],
        customRow(longTitle, @"doc.text", @"99+", 0, 0),
        customRow(@"短标题也不会变高", @"bell", @"1", 0, 0),
    ]];

    UIMenu *tallMenu = [UIMenu menuWithChildren:@[
        [self logActionWithTitle:@"普通项（对照）" imageName:@"doc" sectionView:sectionView],
        customRow(@"行高 88 的自定义行", @"bell", @"5", 1, 88),
    ]];

    // ② 往系统普通行里注入 subview，用于对比
    QDMenuAttachedControl *injectControl = [[QDMenuAttachedControl alloc] init];
    injectControl.label.text = @"② 对照：往系统普通行的 contentView 里塞红点（单击打开菜单）";
    injectControl.logBlock = ^(NSString *log) {
        [weakSectionView log:[NSString stringWithFormat:@"② %@", log]];
    };
    injectControl.menuProvider = ^UIMenu *(QDMenuAttachedControl *control) {
        return [UIMenu menuWithChildren:@[
            [self logActionWithTitle:@"短标题" imageName:@"doc" sectionView:sectionView],
            [self logActionWithTitle:@"这一行标题很长，注入红点后会被盖住" imageName:@"doc.text" sectionView:sectionView],
        ]];
    };
    injectControl.didDisplayMenuBlock = ^(QDMenuAttachedControl *control) {
        [self injectBadgeIntoVisibleMenuCellsWithSectionView:weakSectionView];
    };

    sectionView.demoViews = @[[self generateMenuButtonWithTitle:@"① 自定义行与普通行混排（单行截断）" menu:mixedMenu],
                              [self generateMenuButtonWithTitle:@"① 自动换行，行高包裹内容" menu:wrapMenu],
                              [self generateMenuButtonWithTitle:@"① 固定行高 88" menu:tallMenu],
                              injectControl];
    return sectionView;
}

/// 找到当前显示中的菜单，往每个系统普通行的 contentView 里塞一个红点，用于验证「系统不会为它让位」
- (void)injectBadgeIntoVisibleMenuCellsWithSectionView:(QDMenuSectionView *)sectionView {
    NSString *contentViewClassName = [NSString qmui_stringByConcat:@"_", @"UIContextMenu", @"Cell", @"ContentView", nil];
    NSMutableArray<UIView *> *contentViews = [NSMutableArray array];
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (window.hidden) continue;
            [self enumerateSubviewsOfView:window usingBlock:^(UIView *subview) {
                if ([NSStringFromClass(subview.class) isEqualToString:contentViewClassName]) {
                    [contentViews addObject:subview];
                }
            }];
        }
    }
    [sectionView log:[NSString stringWithFormat:@"② 找到 %@ 个系统菜单行", @(contentViews.count)]];

    [contentViews enumerateObjectsUsingBlock:^(UIView *contentView, NSUInteger idx, BOOL *stop) {
        __block UILabel *titleLabel = nil;
        [self enumerateSubviewsOfView:contentView usingBlock:^(UIView *subview) {
            if (!titleLabel && [subview isKindOfClass:UILabel.class]) titleLabel = (UILabel *)subview;
        }];
        CGRect beforeRect = titleLabel ? [titleLabel convertRect:titleLabel.bounds toView:nil] : CGRectZero;

        UIView *badgeView = [[UIView alloc] init];
        badgeView.backgroundColor = UIColor.systemRedColor;
        badgeView.layer.cornerRadius = 9;
        badgeView.translatesAutoresizingMaskIntoConstraints = NO;
        [contentView addSubview:badgeView];
        [NSLayoutConstraint activateConstraints:@[
            [badgeView.trailingAnchor constraintEqualToAnchor:contentView.trailingAnchor constant:-12],
            [badgeView.centerYAnchor constraintEqualToAnchor:contentView.centerYAnchor],
            [badgeView.widthAnchor constraintEqualToConstant:30],
            [badgeView.heightAnchor constraintEqualToConstant:18],
        ]];
        [contentView setNeedsLayout];
        [contentView layoutIfNeeded];

        CGRect afterRect = titleLabel ? [titleLabel convertRect:titleLabel.bounds toView:nil] : CGRectZero;
        [sectionView log:[NSString stringWithFormat:@"② 第 %@ 行 titleLabel %@", @(idx + 1), CGRectEqualToRect(beforeRect, afterRect) ? @"位置未变 → 红点不占位，标题长了会被盖住" : @"位置变了 → 居然占位了"]];
    }];
}

- (void)enumerateSubviewsOfView:(UIView *)view usingBlock:(void (^)(UIView *subview))block {
    block(view);
    for (UIView *subview in view.subviews) {
        [self enumerateSubviewsOfView:subview usingBlock:block];
    }
}

#pragma mark - 14. 用系统菜单的壳装整块自定义面板

- (QDMenuSectionView *)generateCustomPanelSection {
    QDMenuSectionView *sectionView = [[QDMenuSectionView alloc] initWithTitle:@"14. 用系统菜单的壳装整块面板（私有 API）" detail:@"把区块 13 的手法用到极致：整个菜单只放一个 UICustomViewMenuElement，系统菜单就退化成一个「壳」——打开 / 关闭动画、从按钮形变展开、点击外部关闭、旋转时自动收起全部由系统负责，内容完全由业务控制，一行动画代码都不用写。\n① 纯展示面板：设了 primaryActionHandler，整块可点，按下去有高亮背景（此时菜单里没有系统行，contentShape 抄不到，高亮会是通栏直角），点击后菜单收起；\n② 交互面板：不设 primaryActionHandler，面板不可点也没有高亮。面板里放了 UISwitch、UIButton 和一个横向 UIScrollView，**请逐个试一遍**，验证菜单那几层手势（_UIContinuousSelectionGestureRecognizer、_UIContextMenuSelectionDelayGestureRecognizer、ActionScrubbingHandoff 等）会不会抢走触摸。控件响应了就会在下方日志里打印；\n③ 菜单宽度可以按菜单维度控制：单 hook -[_UIContextMenuPlatformMetrics defaultMenuWidth] 只能全局改，因为 metrics 是按 idiom 缓存的单例；再配合 hook -[_UIContextMenuView _newListViewWithMenu:position:]（第一个参数就是真正的 UIMenu），就能在构建每个菜单列表之前按 menu.identifier 查表决定宽度。UIMenu 被拷贝后 identifier 不变，所以用它当 key 是可靠的。上面四个菜单分别是 320 / 300 / 360 / 系统默认 250，后两个的菜单项完全相同，差异只来自 identifier。\n注意子菜单会用自己的 identifier 再走一次该方法，需要单独注册，否则回到系统默认。\n⚠️ 同样是私有 API，注意事项见区块 13。"];

    __weak __typeof(sectionView)weakSectionView = sectionView;
    QDMenuSetupCustomViewCellHookIfNeeded();

    // 各自注册宽度，互不影响，也不影响本页其他区块的菜单
    QDMenuRegisterWidth(320, QDMenuPanelMenuIdentifier);
    QDMenuRegisterWidth(300, QDMenuInteractivePanelMenuIdentifier);

    UIMenu *(^generatePanelMenu)(BOOL) = ^UIMenu *(BOOL interactive) {
        UIAction *fallback = [self logActionWithTitle:interactive ? @"交互面板（兜底的普通项）" : @"纯展示面板（兜底的普通项）" imageName:@"rectangle.on.rectangle" sectionView:sectionView];
        UIMenuElement *panel = QDMenuCustomViewElement(^UIView *(id element) {
            QDMenuCustomPanelView *panelView = [[QDMenuCustomPanelView alloc] initWithInteractive:interactive];
            panelView.logBlock = ^(NSString *text) {
                [weakSectionView log:text];
            };
            return panelView;
        }, interactive ? nil : ^(id sender) {
            // 交互面板不设 handler，避免整行被标记为可高亮，影响内部控件取触摸
            [weakSectionView log:@"点击了整块纯展示面板"];
        }, fallback);
        return [UIMenu menuWithTitle:@"" image:nil identifier:interactive ? QDMenuInteractivePanelMenuIdentifier : QDMenuPanelMenuIdentifier options:0 children:@[panel]];
    };

    QMUIButton *displayButton = [self generateMenuButtonWithTitle:@"① 纯展示面板（整块可点，宽 320）" menu:generatePanelMenu(NO)];
    QMUIButton *interactiveButton = [self generateMenuButtonWithTitle:@"② 交互面板（试试里面的控件，宽 300）" menu:generatePanelMenu(YES)];

    // ③ 同一批菜单项，只因 identifier 不同而宽度不同，用来验证宽度确实是按菜单维度生效的
    QDMenuRegisterWidth(360, QDMenuWideMenuIdentifier);
    NSArray<UIMenuElement *> *children = @[[self logActionWithTitle:@"菜单项 一" imageName:@"doc" sectionView:sectionView],
                                           [self logActionWithTitle:@"菜单项 二" imageName:@"star" sectionView:sectionView]];
    QMUIButton *wideButton = [self generateMenuButtonWithTitle:@"③ 对照：注册了 360 的普通菜单" menu:[UIMenu menuWithTitle:@"" image:nil identifier:QDMenuWideMenuIdentifier options:0 children:children]];
    QMUIButton *defaultButton = [self generateMenuButtonWithTitle:@"③ 对照：未注册，保持系统默认 250" menu:[UIMenu menuWithChildren:children]];

    sectionView.demoViews = @[displayButton, interactiveButton, wideButton, defaultButton];
    return sectionView;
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
    minY = CGRectGetMaxY(self.tipsLabel.frame) + 32;

    for (QDMenuSectionView *sectionView in self.sectionViews) {
        CGFloat height = [sectionView layoutForWidth:contentWidth];
        sectionView.frame = CGRectMake(contentMinX, minY, contentWidth, height);
        minY = CGRectGetMaxY(sectionView.frame) + 40;
    }

    self.scrollView.contentSize = CGSizeMake(contentWidth, minY + safeAreaInsets.bottom);
}

@end
