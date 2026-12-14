//
//  ESPOverlayView.m
//  Own implementation - no Axiom code.
//

#import "ESPOverlayView.h"

@implementation AXPlayerDrawInfo
@end

@interface AXESPOverlayView ()
@property (nonatomic, copy) NSArray<AXPlayerDrawInfo *> *players;
@end

@implementation AXESPOverlayView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = UIColor.clearColor;
        self.userInteractionEnabled = NO;
        self.opaque = NO;
        self.boxColor = [UIColor colorWithRed:0.30 green:0.85 blue:1.0 alpha:1.0];
        self.nameColor = UIColor.whiteColor;
        self.healthColor = [UIColor colorWithRed:0.35 green:0.95 blue:0.45 alpha:1.0];
        self.players = @[];
    }
    return self;
}

- (void)updatePlayers:(NSArray<AXPlayerDrawInfo *> *)players {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self updatePlayers:players];
        });
        return;
    }
    self.players = players ?: @[];
    [self setNeedsDisplay];
}

- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) {
        return;
    }
    CGContextSetLineWidth(ctx, 1.5);
    CGContextSetShouldAntialias(ctx, YES);

    for (AXPlayerDrawInfo *p in self.players) {
        if (!p.visible || CGRectIsEmpty(p.box)) {
            continue;
        }
        CGRect b = p.box;

        // box
        CGContextSetStrokeColorWithColor(ctx, self.boxColor.CGColor);
        CGContextStrokeRect(ctx, b);

        // corner brackets
        CGFloat c = MIN(b.size.width, b.size.height) * 0.25;
        CGContextSetLineWidth(ctx, 2.5);
        CGContextBeginPath(ctx);
        // top-left
        CGContextMoveToPoint(ctx, CGRectGetMinX(b), CGRectGetMinY(b) + c);
        CGContextAddLineToPoint(ctx, CGRectGetMinX(b), CGRectGetMinY(b));
        CGContextAddLineToPoint(ctx, CGRectGetMinX(b) + c, CGRectGetMinY(b));
        // top-right
        CGContextMoveToPoint(ctx, CGRectGetMaxX(b) - c, CGRectGetMinY(b));
        CGContextAddLineToPoint(ctx, CGRectGetMaxX(b), CGRectGetMinY(b));
        CGContextAddLineToPoint(ctx, CGRectGetMaxX(b), CGRectGetMinY(b) + c);
        // bottom-left
        CGContextMoveToPoint(ctx, CGRectGetMinX(b), CGRectGetMaxY(b) - c);
        CGContextAddLineToPoint(ctx, CGRectGetMinX(b), CGRectGetMaxY(b));
        CGContextAddLineToPoint(ctx, CGRectGetMinX(b) + c, CGRectGetMaxY(b));
        // bottom-right
        CGContextMoveToPoint(ctx, CGRectGetMaxX(b) - c, CGRectGetMaxY(b));
        CGContextAddLineToPoint(ctx, CGRectGetMaxX(b), CGRectGetMaxY(b));
        CGContextAddLineToPoint(ctx, CGRectGetMaxX(b), CGRectGetMaxY(b) - c);
        CGContextStrokePath(ctx);
        CGContextSetLineWidth(ctx, 1.5);

        // health bar (left side)
        if (p.health > 0) {
            CGFloat h = b.size.height * MIN(MAX(p.health, 0.f), 1.f);
            CGRect bar = CGRectMake(CGRectGetMinX(b) - 5, CGRectGetMaxY(b) - h, 3, h);
            CGContextSetFillColorWithColor(ctx, self.healthColor.CGColor);
            CGContextFillRect(ctx, bar);
        }

        // name
        UIFont *font = [UIFont systemFontOfSize:10 weight:UIFontWeightSemibold];
        [p.name drawAtPoint:CGPointMake(CGRectGetMinX(b), CGRectGetMinY(b) - 13)
             withAttributes:@{NSFontAttributeName: font, NSForegroundColorAttributeName: self.nameColor}];

        // distance
        NSString *dist = [NSString stringWithFormat:@"%.0f m", p.distance];
        UIFont *dfont = [UIFont systemFontOfSize:9 weight:UIFontWeightRegular];
        [dist drawAtPoint:CGPointMake(CGRectGetMinX(b), CGRectGetMaxY(b) + 2)
           withAttributes:@{NSFontAttributeName: dfont, NSForegroundColorAttributeName: self.nameColor}];
    }
}

@end
