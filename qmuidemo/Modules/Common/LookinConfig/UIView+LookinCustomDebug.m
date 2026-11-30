//
//  UIView+LookinCustomDebug.m
//  qmuidemo
//
//  Created by QMUI Team on 2026/10/14.
//

#import "UIView+LookinCustomDebug.h"

@implementation UIView (LookinCustomDebug)

- (NSDictionary *)lookin_customDebugInfos {
    NSMutableArray<NSDictionary *> *properties = [[NSMutableArray alloc] init];
    [properties addObject:[self qd_lookinTintColorProperty]];
    [properties addObjectsFromArray:[self qd_lookinCornerProperties]];
    
    // 注意：字典顶层不要传 "title" 键，它会覆盖 Lookin 层级树里节点的显示名（resolvedCustomDisplayTitle）
    return @{
        @"properties": properties,
    };
}

#pragma mark - Tint

- (NSDictionary *)qd_lookinTintColorProperty {
    if (self.tintColor) {
        return @{
            @"section": @"Tint",
            @"title": @"tintColor",
            @"valueType": @"color",
            @"value": self.tintColor,
        };
    }
    // color 类型的 value 传 nil 时客户端不会渲染该行，NSNull 又会被 LookinServer 的类型检查丢弃，所以 nil 时降级为 string 类型展示
    return @{
        @"section": @"Tint",
        @"title": @"tintColor",
        @"valueType": @"string",
        @"value": @"nil",
    };
}

#pragma mark - Corner

/**
 展示 iOS 26 新增的 UIView.cornerConfiguration，以及它与 layer.cornerRadius 共同作用后最终渲染出来的圆角。
 
 这两者是相互独立的两个字段，互不写入：cornerConfiguration 最终写到 layer 的私有属性 cornerRadii（四角独立），而 layer.cornerRadius 是另一个标量字段。
 因此当某个 view 使用了 cornerConfiguration 时，Lookin 自带的 layer.cornerRadius 一栏显示的值并不是肉眼看到的圆角，容易误判，这里补充展示真实生效的值。
 
 实测得出的合并规则（iOS 26.2）：
 1. cornerConfiguration 解析出来的四角半径若全部为 0（含从未设置过的 unspecified），则整体忽略，圆角取 layer.cornerRadius；
 2. 只要其中任意一角不为 0，则四角都以 cornerConfiguration 为准，此时某个角即便是 0 也会渲染为直角，不会回退到 layer.cornerRadius。
 */
- (NSArray<NSDictionary *> *)qd_lookinCornerProperties {
    CGFloat layerCornerRadius = self.layer.cornerRadius;
    
    if (@available(iOS 26.0, *)) {
        UIRectCorner corners[4] = {UIRectCornerTopLeft, UIRectCornerTopRight, UIRectCornerBottomLeft, UIRectCornerBottomRight};
        NSArray<NSString *> *cornerNames = @[@"topLeftRadius", @"topRightRadius", @"bottomLeftRadius", @"bottomRightRadius"];
        
        CGFloat configuredRadius[4] = {0};
        BOOL anyConfiguredRadius = NO;
        for (NSInteger i = 0; i < 4; i++) {
            configuredRadius[i] = [self effectiveRadiusForCorner:corners[i]];
            if (configuredRadius[i] > 0) {
                anyConfiguredRadius = YES;
            }
        }
        
        // 没有任何圆角信息的 view 占绝大多数，为它们都展示一组全 0 的值只会增加干扰，所以直接不展示
        if (!anyConfiguredRadius && layerCornerRadius <= 0) return @[];
        
        NSDictionary<NSString *, NSString *> *configurationValues = [self qd_lookinParsedCornerConfiguration];
        NSMutableArray<NSString *> *configurationDescriptions = [[NSMutableArray alloc] init];
        for (NSString *cornerName in cornerNames) {
            [configurationDescriptions addObject:configurationValues[cornerName] ?: @"unknown"];
        }
        
        CGFloat renderedRadius[4] = {0};
        for (NSInteger i = 0; i < 4; i++) {
            renderedRadius[i] = anyConfiguredRadius ? configuredRadius[i] : layerCornerRadius;
        }
        NSString *renderedSource = anyConfiguredRadius ? @"cornerConfiguration" : @"layer.cornerRadius";
        
        return @[
            @{
                @"section": @"Corner",
                @"title": @"cornerConfiguration",
                @"valueType": @"string",
                @"value": [self qd_lookinJoinedCornerValues:configurationDescriptions],
            },
            @{
                @"section": @"Corner",
                @"title": @"renderedRadius",
                @"valueType": @"string",
                @"value": [NSString stringWithFormat:@"%@ (from %@)", [self qd_lookinJoinedCornerRadius:renderedRadius], renderedSource],
            },
        ];
    }
    
    if (layerCornerRadius <= 0) return @[];
    
    return @[
        @{
            @"section": @"Corner",
            @"title": @"renderedRadius",
            @"valueType": @"string",
            @"value": [NSString stringWithFormat:@"%@ (from layer.cornerRadius)", [self qd_lookinStringFromCornerRadius:layerCornerRadius]],
        },
    ];
}

/**
 UICornerConfiguration 没有公开任何可读取四角配置的属性，只能从它的 description 里解析，形如：
 <UICornerConfiguration: 0x600002121130; topLeftRadius = fixed(radius: 20.0); topRightRadius = unspecified; ...>
 */
- (NSDictionary<NSString *, NSString *> *)qd_lookinParsedCornerConfiguration API_AVAILABLE(ios(26.0)) {
    NSString *description = self.cornerConfiguration.description;
    if (!description.length) return @{};
    
    if ([description hasPrefix:@"<"]) {
        description = [description substringFromIndex:1];
    }
    if ([description hasSuffix:@">"]) {
        description = [description substringToIndex:description.length - 1];
    }
    
    NSMutableDictionary<NSString *, NSString *> *result = [[NSMutableDictionary alloc] init];
    for (NSString *segment in [description componentsSeparatedByString:@"; "]) {
        NSRange separatorRange = [segment rangeOfString:@" = "];
        if (separatorRange.location == NSNotFound) continue;
        NSString *key = [segment substringToIndex:separatorRange.location];
        NSString *value = [segment substringFromIndex:NSMaxRange(separatorRange)];
        result[key] = value;
    }
    return result;
}

/// 四角值相同时只展示一个值，否则按 "TL / TR / BL / BR" 的顺序展示
- (NSString *)qd_lookinJoinedCornerValues:(NSArray<NSString *> *)values {
    NSSet *uniqueValues = [NSSet setWithArray:values];
    if (uniqueValues.count == 1) return values.firstObject;
    return [NSString stringWithFormat:@"TL %@ / TR %@ / BL %@ / BR %@", values[0], values[1], values[2], values[3]];
}

- (NSString *)qd_lookinJoinedCornerRadius:(CGFloat *)radius {
    NSMutableArray<NSString *> *values = [[NSMutableArray alloc] init];
    for (NSInteger i = 0; i < 4; i++) {
        [values addObject:[self qd_lookinStringFromCornerRadius:radius[i]]];
    }
    return [self qd_lookinJoinedCornerValues:values];
}

- (NSString *)qd_lookinStringFromCornerRadius:(CGFloat)radius {
    if (radius == floor(radius)) return [NSString stringWithFormat:@"%.0f", radius];
    return [NSString stringWithFormat:@"%.2f", radius];
}

@end
