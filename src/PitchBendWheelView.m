#import "PitchBendWheelView.h"
#import <QuartzCore/QuartzCore.h>
#include <math.h>

@interface PitchBendWheelView () {
    double _value;
    double _touchAnchorY;
    double _touchStartValue;
    BOOL _isTracking;
    int _lastZone; // -1, 0, +1 for zero-crossing haptic
    CADisplayLink *_springLink;
    UIImpactFeedbackGenerator *_hapticLight;
    UIImpactFeedbackGenerator *_hapticMedium;
}
@end

@implementation PitchBendWheelView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        _value = 0.0;
        _springBackEnabled = YES;
        _relativeTouchEnabled = YES;
        _hapticsEnabled = YES;
        _lastZone = 0;

        self.backgroundColor = [UIColor clearColor];
        self.multipleTouchEnabled = NO;
        self.exclusiveTouch = YES;
        self.contentMode = UIViewContentModeRedraw;

        _hapticLight = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
        _hapticMedium = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
    }
    return self;
}

- (void)dealloc {
    [self stopSpringAnimation];
}

- (double)value {
    return _value;
}

- (void)stopSpringAnimation {
    if (_springLink) {
        [_springLink invalidate];
        _springLink = nil;
    }
}

- (void)resetToCenterAnimated:(BOOL)animated {
    [self stopSpringAnimation];
    if (!animated || fabs(_value) < 0.002) {
        [self updateValue:0.0 isFinal:YES];
        return;
    }
    _springLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(stepSpring:)];
    if (@available(iOS 15.0, *)) {
        _springLink.preferredFrameRateRange = CAFrameRateRangeMake(60, 120, 120);
    }
    [_springLink addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
}

- (void)stepSpring:(CADisplayLink *)link {
    // Fast, crisp hardware-wheel return (~45-60ms)
    double decay = pow(0.0005, link.duration * 14.0);
    double nextVal = _value * decay;
    if (fabs(nextVal) < 0.004) {
        [self stopSpringAnimation];
        [self updateValue:0.0 isFinal:YES];
    } else {
        [self updateValue:nextVal isFinal:NO];
    }
}

- (void)updateValue:(double)newVal isFinal:(BOOL)isFinal {
    if (newVal > 1.0) newVal = 1.0;
    if (newVal < -1.0) newVal = -1.0;

    // Small center snap deadzone when close to 0
    if (fabs(newVal) < 0.008 && isFinal) {
        newVal = 0.0;
    }

    int zone = (newVal > 0.015) ? 1 : ((newVal < -0.015) ? -1 : 0);
    if (_hapticsEnabled && _isTracking && zone != _lastZone) {
        if (zone == 0) {
            [_hapticLight impactOccurred];
        }
    }
    if (_hapticsEnabled && _isTracking && fabs(newVal) >= 0.999 && fabs(_value) < 0.999) {
        [_hapticMedium impactOccurred];
    }
    _lastZone = zone;

    _value = newVal;
    [self.delegate pitchBendWheel:self didChangeValue:_value isFinal:isFinal];
    [self setNeedsDisplay];
}

#pragma mark - Touch Handling (Zero-Latency Direct Tracking)

- (double)travelHalfHeight {
    CGFloat h = CGRectGetHeight(self.bounds) - 64.0;
    if (h < 120.0) h = 120.0;
    // Use 42% of wheel height as full +100% or -100% throw for comfortable 1-thumb play
    return (double)(h * 0.42);
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [self stopSpringAnimation];
    UITouch *touch = [touches anyObject];
    if (!touch) return;

    _isTracking = YES;
    [_hapticLight prepare];
    [_hapticMedium prepare];

    CGPoint pt = [touch locationInView:self];
    if (_relativeTouchEnabled) {
        _touchAnchorY = pt.y;
        _touchStartValue = _springBackEnabled ? 0.0 : _value;
        if (_springBackEnabled && fabs(_value) > 0.001) {
            [self updateValue:0.0 isFinal:NO];
        }
    } else {
        [self applyAbsoluteY:pt.y isFinal:NO];
    }
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    UITouch *touch = [touches anyObject];
    if (!touch) return;

    CGPoint pt = [touch locationInView:self];
    if (_relativeTouchEnabled) {
        double deltaY = _touchAnchorY - pt.y; // Up is positive
        double nextVal = _touchStartValue + (deltaY / [self travelHalfHeight]);
        [self updateValue:nextVal isFinal:NO];
    } else {
        [self applyAbsoluteY:pt.y isFinal:NO];
    }
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    _isTracking = NO;
    if (_springBackEnabled) {
        [self resetToCenterAnimated:YES];
    } else {
        [self updateValue:_value isFinal:YES];
    }
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    _isTracking = NO;
    if (_springBackEnabled) {
        [self resetToCenterAnimated:YES];
    } else {
        [self updateValue:_value isFinal:YES];
    }
}

- (void)applyAbsoluteY:(CGFloat)y isFinal:(BOOL)isFinal {
    CGFloat midY = CGRectGetMidY(self.bounds);
    double halfH = [self travelHalfHeight];
    double val = (midY - y) / halfH;
    [self updateValue:val isFinal:isFinal];
}

#pragma mark - Drawing

- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) return;

    CGRect trackRect = CGRectInset(self.bounds, 18.0, 12.0);
    CGFloat corner = 28.0;

    // 1. Housing background
    UIBezierPath *housingPath = [UIBezierPath bezierPathWithRoundedRect:trackRect cornerRadius:corner];
    [[UIColor colorWithRed:0.078 green:0.090 blue:0.122 alpha:1.0] setFill];
    [housingPath fill];

    // Subtle border
    [[UIColor colorWithRed:0.18 green:0.21 blue:0.28 alpha:0.9] setStroke];
    housingPath.lineWidth = 1.5;
    [housingPath stroke];

    CGFloat midY = CGRectGetMidY(trackRect);
    CGFloat minX = CGRectGetMinX(trackRect);
    CGFloat maxX = CGRectGetMaxX(trackRect);
    CGFloat halfTravel = (CGFloat)[self travelHalfHeight];

    // 2. Graduation tick marks
    for (int i = -10; i <= 10; i++) {
        CGFloat y = midY - ((CGFloat)i / 10.0f) * halfTravel;
        BOOL isMajor = (i == 0 || i == 5 || i == -5 || i == 10 || i == -10);
        CGFloat tickLen = (i == 0) ? 34.0 : (isMajor ? 22.0 : 12.0);

        UIColor *tickColor;
        if (i == 0) {
            tickColor = [UIColor colorWithRed:0.0 green:0.90 blue:1.0 alpha:0.85];
        } else if (i > 0) {
            tickColor = [UIColor colorWithRed:0.0 green:0.75 blue:0.95 alpha:isMajor ? 0.50 : 0.22];
        } else {
            tickColor = [UIColor colorWithRed:1.0 green:0.55 blue:0.0 alpha:isMajor ? 0.50 : 0.22];
        }

        [tickColor setStroke];
        CGContextSetLineWidth(ctx, (i == 0) ? 2.5 : (isMajor ? 1.5 : 1.0));
        CGContextMoveToPoint(ctx, minX + 14.0, y);
        CGContextAddLineToPoint(ctx, minX + 14.0 + tickLen, y);
        CGContextMoveToPoint(ctx, maxX - 14.0 - tickLen, y);
        CGContextAddLineToPoint(ctx, maxX - 14.0, y);
        CGContextStrokePath(ctx);
    }

    // 3. Center zero line across track
    [[UIColor colorWithWhite:1.0 alpha:0.08] setStroke];
    CGContextSetLineWidth(ctx, 1.0);
    CGContextMoveToPoint(ctx, minX + 54.0, midY);
    CGContextAddLineToPoint(ctx, maxX - 54.0, midY);
    CGContextStrokePath(ctx);

    // 4. Active bidirectional bend bar from center -> current thumb Y
    CGFloat thumbY = midY - (CGFloat)_value * halfTravel;
    UIColor *accentColor = (_value >= 0.0)
        ? [UIColor colorWithRed:0.0 green:0.88 blue:1.0 alpha:1.0]
        : [UIColor colorWithRed:1.0 green:0.54 blue:0.05 alpha:1.0];

    if (fabs(_value) > 0.005) {
        CGFloat barTop = fmin(midY, thumbY);
        CGFloat barHeight = fabs(thumbY - midY);
        CGRect barRect = CGRectMake(CGRectGetMidX(trackRect) - 24.0, barTop, 48.0, barHeight);
        UIBezierPath *barPath = [UIBezierPath bezierPathWithRoundedRect:barRect cornerRadius:12.0];
        [[accentColor colorWithAlphaComponent:0.28] setFill];
        [barPath fill];

        // Core bright spine
        CGRect spineRect = CGRectMake(CGRectGetMidX(trackRect) - 4.0, barTop, 8.0, barHeight);
        UIBezierPath *spinePath = [UIBezierPath bezierPathWithRoundedRect:spineRect cornerRadius:4.0];
        [[accentColor colorWithAlphaComponent:0.9] setFill];
        [spinePath fill];
    }

    // 5. Tactile Hardware Wheel Thumb Capsule
    CGFloat thumbW = CGRectGetWidth(trackRect) - 96.0;
    if (thumbW < 110.0) thumbW = 110.0;
    CGFloat thumbH = 54.0;
    CGRect thumbRect = CGRectMake(CGRectGetMidX(trackRect) - thumbW * 0.5, thumbY - thumbH * 0.5, thumbW, thumbH);
    UIBezierPath *thumbPath = [UIBezierPath bezierPathWithRoundedRect:thumbRect cornerRadius:16.0];

    // Thumb glow when touched or bent
    if (_isTracking || fabs(_value) > 0.01) {
        CGContextSaveGState(ctx);
        CGContextSetShadowWithColor(ctx, CGSizeZero, 18.0, [accentColor colorWithAlphaComponent:0.45].CGColor);
        [[UIColor colorWithRed:0.15 green:0.18 blue:0.24 alpha:1.0] setFill];
        [thumbPath fill];
        CGContextRestoreGState(ctx);
    } else {
        [[UIColor colorWithRed:0.14 green:0.17 blue:0.22 alpha:1.0] setFill];
        [thumbPath fill];
    }

    // Thumb border
    [[accentColor colorWithAlphaComponent:(fabs(_value) > 0.01 || _isTracking) ? 0.95 : 0.40] setStroke];
    thumbPath.lineWidth = 2.0;
    [thumbPath stroke];

    // Center physical notch groove on the thumb wheel
    CGRect notchRect = CGRectMake(CGRectGetMidX(thumbRect) - 32.0, CGRectGetMidY(thumbRect) - 2.5, 64.0, 5.0);
    UIBezierPath *notchPath = [UIBezierPath bezierPathWithRoundedRect:notchRect cornerRadius:2.5];
    [accentColor setFill];
    [notchPath fill];
}

@end
