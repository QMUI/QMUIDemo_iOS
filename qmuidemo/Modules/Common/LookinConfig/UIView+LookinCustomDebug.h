//
//  UIView+LookinCustomDebug.h
//  qmuidemo
//
//  Created by QMUI Team on 2026/10/14.
//

#import <UIKit/UIKit.h>

/**
 通过实现 LookinServer 约定的 -lookin_customDebugInfos 方法，让 Lookin 右侧面板展示 UIView 的以下信息：
 1. Tint：tintColor。
 2. Corner：iOS 26 新增的 cornerConfiguration，以及它与 layer.cornerRadius 共同作用后最终渲染出来的圆角。
 
 https://github.com/QMUI/LookinServer/blob/master/Src/Main/Server/Others/LKS_CustomAttrGroupsMaker.m
 */
@interface UIView (LookinCustomDebug)

@end
