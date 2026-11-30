//
//  QDAttributedStringViewController.m
//  qmuidemo
//
//  Created by molice on 2025/11/13.
//  Copyright © 2025 QMUI Team. All rights reserved.
//

#import "QDAttributedStringViewController.h"

@interface QDAttributedStringViewController ()
@property(nonatomic, strong) UILabel *label;
@property(nonatomic, strong) UITextView *textView;
@end

@implementation QDAttributedStringViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.label = [[UILabel alloc] init];
    self.label.backgroundColor = [UIColor.qd_tintColor colorWithAlphaComponent:.3];
    self.label.qmui_showPrincipalLines = YES;
    [self.view addSubview:self.label];
    
    self.textView = [[UITextView alloc] init];
    self.textView.backgroundColor = self.label.backgroundColor;
    self.textView.textContainerInset = UIEdgeInsetsZero;
    self.textView.contentInset = UIEdgeInsetsZero;
    [self.view addSubview:self.textView];
    
    UIFont *font = UIFontMake(17);
    CGFloat lineHeight = round(font.pointSize * 1.3);
    NSDictionary<NSAttributedStringKey, id> *attrs = @{
        NSFontAttributeName: font,
        NSParagraphStyleAttributeName: [NSParagraphStyle qmui_paragraphStyleWithLineHeight:lineHeight],
        NSForegroundColorAttributeName: UIColor.qd_mainTextColor,
        NSBaselineOffsetAttributeName: @([QMUIHelper baselineOffsetWhenVerticalAlignCenterInHeight:lineHeight withFont:font]),
    };
    NSDictionary<NSAttributedStringKey, id> *attrs2 = ({
        NSMutableDictionary<NSAttributedStringKey, id> *temp = attrs.mutableCopy;
//        [temp removeObjectForKey:NSBaselineOffsetAttributeName];
        temp[NSForegroundColorAttributeName] = UIColor.qd_tintColor;
        temp.copy;
    });
    
    NSString *testString = @"Expel 国";
    NSMutableAttributedString *string = [[NSMutableAttributedString alloc] initWithString:testString attributes:attrs];
    
    NSAttributedString *imageString = [[NSAttributedString alloc] initWithString:testString attributes:attrs2];
    UIImage *image = [UIImage qmui_imageWithAttributedString:imageString];
    NSAttributedString *textAttachmentString = [NSAttributedString qmui_attributedStringWithImage:image];
    [string appendAttributedString:textAttachmentString];
    
    UIImage *rectImage = [UIImage qmui_imageWithColor:UIColorTestRed size:CGSizeMake(12, 12) cornerRadius:0];
    NSAttributedString *rectImageString = [NSAttributedString qmui_attributedStringWithImage:rectImage alignByAttributes:attrs];
    [string appendAttributedString:rectImageString];
    
    // 最后把文本属性应用到整个文本上，包括 NSTextAttachment 所在的地方，确保文本和图片的属性是一致的才能垂直居中
    [string addAttributes:attrs range:NSMakeRange(0, string.length)];
    
    self.label.attributedText = string.copy;
    
    self.textView.typingAttributes = attrs;
    self.textView.attributedText = self.label.attributedText;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self.label sizeToFit];
    self.label.qmui_left = 32;
    self.label.qmui_top = self.qmui_navigationBarMaxYInViewCoordinator + 32;
    
    CGSize textViewSize = [self.textView sizeThatFits:CGSizeMax];
    CGFloat textViewHeight = self.label.qmui_lineHeight * 2;// 模拟比较高的高度
    self.textView.frame = CGRectMake(CGRectGetMaxX(self.label.frame) + 8, CGRectGetMinY(self.label.frame), textViewSize.width, textViewHeight);
}

@end
