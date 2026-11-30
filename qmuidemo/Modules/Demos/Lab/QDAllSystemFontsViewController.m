//
//  QDAllSystemFontsViewController.m
//  qmuidemo
//
//  Created by QMUI Team on 16/9/20.
//  Copyright © 2016年 QMUI Team. All rights reserved.
//

#import "QDAllSystemFontsViewController.h"

@interface QDAllSystemFontsCell : UITableViewCell
@property(nonatomic, strong) UILabel *asciiLabel;
@property(nonatomic, strong) UILabel *zhcnLabel;
@property(nonatomic, strong) UILabel *detailLabel;
@property(nonatomic, assign) UIEdgeInsets padding;
@property(nonatomic, assign) CGFloat spacing;
@end

@interface QDAllSystemFontsViewController ()

@property(nonatomic, strong) NSMutableArray<UIFont *> *allFonts;
@property(nonatomic, strong) NSMutableArray<UIFont *> *searchResultFonts;
@end

@implementation QDAllSystemFontsViewController

- (instancetype)initWithStyle:(UITableViewStyle)style {
    if (self = [super initWithStyle:style]) {
        self.shouldShowSearchBar = YES;
        self.allFonts = [[NSMutableArray alloc] init];
        self.searchResultFonts = [[NSMutableArray alloc] init];
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            for (NSString *familyName in [UIFont familyNames]) {// 注意，familyNames 获取到的字体大全里不包含系统默认字体（iOS 13 是 .SFUI，iOS 12 及以前是 .SFUIText）
                for (NSString *fontName in [UIFont fontNamesForFamilyName:familyName]) {
                    [self.allFonts addObject:[UIFont fontWithName:fontName size:16]];
                }
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                if ([self isViewLoaded]) {
                    [self.tableView reloadData];
                }
            });
        });
    }
    return self;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    NSArray<UIFont *> *fonts = tableView == self.tableView ? self.allFonts : self.searchResultFonts;
    return fonts.count;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    return UITableViewAutomaticDimension;
}

- (CGFloat)tableView:(UITableView *)tableView estimatedHeightForRowAtIndexPath:(NSIndexPath *)indexPath {
    return 50;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSArray<UIFont *> *fonts = tableView == self.tableView ? self.allFonts : self.searchResultFonts;
    static NSString *identifier = @"cell";
    QDAllSystemFontsCell *cell = [tableView dequeueReusableCellWithIdentifier:identifier];
    if (!cell) {
        cell = [[QDAllSystemFontsCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:identifier];
    }
    UIFont *font = fonts[indexPath.row];
    cell.asciiLabel.font = font;
    cell.zhcnLabel.font = font;
    cell.asciiLabel.text = [NSString stringWithFormat:@"%@ %@", @(indexPath.row + 1), @"xplXPL"];
    cell.zhcnLabel.text = [NSString stringWithFormat:@"%@ %@", @(indexPath.row + 1), @"国"];
    cell.detailLabel.text = [NSString stringWithFormat:@"familyName: %@\nfontName: %@", font.familyName, font.fontName];
    [cell setNeedsLayout];
    return cell;
}

- (void)searchController:(QMUISearchController *)searchController updateResultsForSearchString:(NSString *)searchString {
    [self.searchResultFonts removeAllObjects];
    for (UIFont *font in self.allFonts) {
        if ([font.familyName.lowercaseString containsString:searchString.lowercaseString] || [font.fontName.lowercaseString containsString:searchString.lowercaseString]) {
            [self.searchResultFonts addObject:font];
        }
    }
    [searchController.tableView reloadData];
}

@end

@implementation QDAllSystemFontsCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    if (self = [super initWithStyle:style reuseIdentifier:reuseIdentifier]) {
        self.asciiLabel = [[UILabel alloc] init];
        self.asciiLabel.textColor = UIColor.qd_mainTextColor;
        self.asciiLabel.backgroundColor = [UIColor.qd_tintColor colorWithAlphaComponent:.1];
        [self.contentView addSubview:self.asciiLabel];
        
        self.zhcnLabel = [[UILabel alloc] init];
        self.zhcnLabel.textColor = UIColor.qd_mainTextColor;
        self.zhcnLabel.backgroundColor = [UIColor.qd_tintColor colorWithAlphaComponent:.1];
        [self.contentView addSubview:self.zhcnLabel];
        
        self.detailLabel = [[UILabel alloc] init];
        self.detailLabel.textColor = UIColor.qd_descriptionTextColor;
        self.detailLabel.numberOfLines = 0;
        self.detailLabel.font = UIFontMake(16);
        [self.contentView addSubview:self.detailLabel];
        
        self.padding = UIEdgeInsetsMake(16, 16, 16, 16);
        self.spacing = 2;
        self.selectionStyle = UITableViewCellSelectionStyleNone;
    }
    return self;
}

- (CGSize)sizeThatFits:(CGSize)size {
    CGFloat width = size.width - UIEdgeInsetsGetHorizontalValue(self.padding);
    CGFloat height = UIEdgeInsetsGetVerticalValue(self.padding) + [self.asciiLabel sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)].height + [self.zhcnLabel sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)].height + [self.detailLabel sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)].height + self.spacing * 2;
    return CGSizeMake(size.width, height);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = CGRectGetWidth(self.contentView.bounds) - UIEdgeInsetsGetHorizontalValue(self.padding);
    self.asciiLabel.frame = CGRectMake(self.padding.left, self.padding.top, width, QMUIViewSelfSizingHeight);
    self.zhcnLabel.frame = CGRectMake(self.padding.left, CGRectGetMaxY(self.asciiLabel.frame) + self.spacing, width, QMUIViewSelfSizingHeight);
    CGFloat detailLabelMinY = CGRectGetMaxY(self.zhcnLabel.frame) + self.spacing;
    self.detailLabel.frame = CGRectMake(self.padding.left, detailLabelMinY, width, CGRectGetHeight(self.contentView.bounds) - self.padding.bottom - detailLabelMinY);
}

@end
