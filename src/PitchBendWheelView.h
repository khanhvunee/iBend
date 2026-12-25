#import <UIKit/UIKit.h>

@class PitchBendWheelView;

@protocol PitchBendWheelViewDelegate <NSObject>
- (void)pitchBendWheel:(PitchBendWheelView *)wheel didChangeValue:(double)value isFinal:(BOOL)isFinal;
@end

@interface PitchBendWheelView : UIView

@property (nonatomic, weak) id<PitchBendWheelViewDelegate> delegate;
/// Normalized value in [-1.0, +1.0], 0.0 is center.
@property (nonatomic, assign, readonly) double value;
/// If YES (default), wheel springs smoothly back to 0.0 on release.
@property (nonatomic, assign) BOOL springBackEnabled;
/// If YES (default), touch tracks relative delta from touch-down (prevents sudden jumps).
@property (nonatomic, assign) BOOL relativeTouchEnabled;
/// If YES, subtle haptic feedback fires when crossing center 0 or hitting ±100%.
@property (nonatomic, assign) BOOL hapticsEnabled;

- (void)resetToCenterAnimated:(BOOL)animated;

@end
